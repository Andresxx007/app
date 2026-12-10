import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/visible_text_field.dart';
import '../finanzas/providers.dart';
import 'garaje_providers.dart';
import 'garaje_repository.dart';

class FuelFillScreen extends ConsumerStatefulWidget {
  const FuelFillScreen({
    super.key,
    required this.vehicleId,
    this.prefillCents,
  });

  final int vehicleId;
  final int? prefillCents;

  @override
  ConsumerState<FuelFillScreen> createState() => _FuelFillScreenState();
}

class _FuelFillScreenState extends ConsumerState<FuelFillScreen> {
  final _amount = TextEditingController();
  final _volume = TextEditingController();
  final _odometer = TextEditingController();
  final _station = TextEditingController();
  var _fullTank = true;
  var _saving = false;
  String _fuelType = 'gasolina';
  /// Grado de gasolina en Bolivia (solo etiqueta; no cambia el tipo).
  String? _grade;
  int? _accountId;

  static const _grades = <(String id, String label)>[
    ('especial+', 'Especial+'),
    ('super', 'Súper'),
    ('premium', 'Premium'),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.prefillCents != null && widget.prefillCents! > 0) {
      final c = widget.prefillCents!;
      final whole = c ~/ 100;
      final frac = c % 100;
      _amount.text =
          frac == 0 ? '$whole' : '$whole,${frac.toString().padLeft(2, '0')}';
    }
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(garajeRepositoryProvider);
    final v = await repo.getVehicle(widget.vehicleId);
    if (!mounted || v == null) return;
    setState(() {
      _fuelType = v.fuelType;
      if (v.fuelType == 'gasolina') _grade ??= 'especial+';
    });
    final odo = await repo.currentOdometerKm(widget.vehicleId);
    if (mounted && odo > 0 && _odometer.text.isEmpty) {
      _odometer.text = '$odo';
    }
    final accounts = await ref.read(accountsProvider.future);
    if (!mounted) return;
    final usable = accounts
        .where((a) => a.account.currency == 'BOB' && a.balance > 0)
        .toList();
    if (usable.isNotEmpty && _accountId == null) {
      setState(() => _accountId = usable.first.account.id);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _volume.dispose();
    _odometer.dispose();
    _station.dispose();
    super.dispose();
  }

  String? _stationNote() {
    final station = _station.text.trim();
    final gradeLabel = _fuelType == 'gasolina' && _grade != null
        ? _grades.where((g) => g.$1 == _grade).map((g) => g.$2).firstOrNull
        : null;
    if (gradeLabel == null && station.isEmpty) return null;
    if (gradeLabel == null) return station;
    if (station.isEmpty) return gradeLabel;
    return '$gradeLabel · $station';
  }

  Future<void> _save() async {
    late final int cents;
    late final int volumeMilli;
    try {
      cents = Money.parse(_amount.text);
      volumeMilli = parseVolumeToMilli(_volume.text);
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      return;
    }
    if (cents <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el monto de la carga')),
      );
      return;
    }
    if (volumeMilli <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Ingresa los ${fuelUnitLabel(_fuelType)}',
          ),
        ),
      );
      return;
    }
    final odo = int.tryParse(_odometer.text.trim());
    if (odo == null || odo < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el kilometraje del tablero')),
      );
      return;
    }
    final accountId = _accountId;
    if (accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Elige una cuenta con saldo suficiente'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(garajeRepositoryProvider).addFuelFill(
            vehicleId: widget.vehicleId,
            accountId: accountId,
            totalCents: cents,
            volumeMilli: volumeMilli,
            priceCentsPerUnit: priceCentsPerUnit(cents, volumeMilli),
            odometerKm: odo,
            fullTank: _fullTank,
            date: DateTime.now(),
            station: _stationNote(),
          );
      ref.invalidate(vehicleProvider(widget.vehicleId));
      ref.invalidate(accountsProvider);
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final unit = fuelUnitLabel(_fuelType);
    final fuel = fuelTypeLabel(_fuelType);
    final accounts = ref.watch(accountsProvider);
    int? payCents;
    try {
      payCents = Money.parse(_amount.text);
    } catch (_) {
      payCents = null;
    }

    int? priceHint;
    try {
      final c = Money.parse(_amount.text);
      final vol = parseVolumeToMilli(_volume.text);
      if (c > 0 && vol > 0) priceHint = priceCentsPerUnit(c, vol);
    } catch (_) {
      priceHint = null;
    }

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(title: Text('Carga de $fuel')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.chipFill,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cómo medir el consumo',
                  style: TextStyle(
                    color: tokens.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'En Bolivia el tablero suele mostrar $unit/100 km '
                  '(como en Chery Tiggo): un número más bajo gasta menos. '
                  'Marca «tanque lleno» en dos cargas seguidas y anota el km '
                  'para calcularlo acá.',
                  style: TextStyle(
                    color: tokens.mutedText,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          VisibleTextField(
            controller: _amount,
            autofocus: widget.prefillCents == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Monto pagado (Bs)',
              hintText: 'Ej. 200',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          VisibleTextField(
            controller: _volume,
            autofocus: widget.prefillCents != null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: unit == 'm³' ? 'Metros cúbicos' : 'Litros cargados',
              hintText: unit == 'm³' ? 'Ej. 8,5' : 'Ej. 25',
              suffixText: unit,
              helperText: priceHint == null
                  ? null
                  : '≈ ${Money.format(priceHint, 'BOB')}/$unit',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          VisibleTextField(
            controller: _odometer,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Kilometraje del tablero',
              hintText: 'Ej. 45200',
              helperText: 'Igual o mayor al de la carga anterior',
            ),
          ),
          if (_fuelType == 'gasolina') ...[
            const SizedBox(height: 14),
            Text(
              'Tipo de gasolina',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: tokens.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Especial+ es la habitual. Intercalar Súper cada 3–4 tanques '
              'ayuda a limpiar inyectores.',
              style: TextStyle(color: tokens.mutedText, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final g in _grades)
                  ChoiceChip(
                    label: Text(g.$2),
                    selected: _grade == g.$1,
                    onSelected: (_) => setState(() => _grade = g.$1),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          accounts.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (list) {
              final bob = list
                  .where((a) => a.account.currency == 'BOB')
                  .toList();
              final usable = bob
                  .where(
                    (a) => payCents == null
                        ? a.balance > 0
                        : a.balance >= payCents,
                  )
                  .toList();
              if (usable.isEmpty) {
                return Text(
                  payCents == null || payCents <= 0
                      ? 'No hay cuentas en Bs con saldo para esta carga.'
                      : 'Ninguna cuenta tiene ${Money.format(payCents, 'BOB')}. '
                          'Baja el monto o recarga una cuenta.',
                  style: TextStyle(color: tokens.expense),
                );
              }
              if (_accountId != null &&
                  !usable.any((a) => a.account.id == _accountId)) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _accountId = null);
                });
              }
              return DropdownButtonFormField<int>(
                key: ValueKey('acc-$_accountId-${usable.length}'),
                initialValue: _accountId,
                decoration: const InputDecoration(
                  labelText: 'Cuenta (con saldo)',
                ),
                items: [
                  for (final a in usable)
                    DropdownMenuItem(
                      value: a.account.id,
                      child: Text(
                        '${a.account.name} · '
                        '${Money.format(a.balance, 'BOB')}',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              );
            },
          ),
          const SizedBox(height: 12),
          VisibleTextField(
            controller: _station,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Estación (opcional)',
              hintText: 'Ej. YPFB Sopocachi',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Tanque lleno'),
            subtitle: Text(
              'Actívalo cuando llenes hasta arriba. Con dos cargas así '
              'calculamos $unit/100 km. Evita circular siempre en reserva '
              '(últimos ~5 L): la bomba necesita combustible para enfriarse.',
              style: TextStyle(color: tokens.mutedText, fontSize: 13),
            ),
            value: _fullTank,
            onChanged: (v) => setState(() => _fullTank = v),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar carga'),
          ),
        ],
      ),
    );
  }
}
