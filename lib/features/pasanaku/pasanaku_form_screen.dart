import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../core/money/pasanaku.dart';
import '../../core/share/collection_message.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../finanzas/data/finance_repository.dart';
import '../finanzas/providers.dart';
import 'pasanaku_list_screen.dart' show PasanakuDisclaimer, shortDay;
import 'pasanaku_providers.dart';

/// Crea un pasanaku. Participantes: 5, 10, 12 u «Otro número» (2 a 30).
class PasanakuFormScreen extends ConsumerStatefulWidget {
  const PasanakuFormScreen({super.key});

  @override
  ConsumerState<PasanakuFormScreen> createState() => _PasanakuFormScreenState();
}

class _PasanakuFormScreenState extends ConsumerState<PasanakuFormScreen> {
  final _name = TextEditingController();
  final _quota = TextEditingController();
  final _other = TextEditingController();
  int _people = 10;
  bool _useOther = false;
  String _currency = 'BOB';
  PasanakuFrequency _frequency = PasanakuFrequency.monthly;
  DateTime _start = DateTime.now();
  int _myTurn = 1;
  int? _accountId;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _quota.dispose();
    _other.dispose();
    super.dispose();
  }

  int? get _quotaCents {
    try {
      final c = Money.parse(_quota.text);
      return c > 0 ? c : null;
    } catch (_) {
      return null;
    }
  }

  /// Participantes válidos o `null` si «Otro número» está vacío o fuera de rango.
  int? get _peopleValid {
    if (!_useOther) return _people;
    final n = int.tryParse(_other.text.trim());
    if (n == null || n < pasanakuMinPeople || n > pasanakuMaxPeople) return null;
    return n;
  }

  void _setPeople(int n) {
    _people = n;
    if (_myTurn > n) _myTurn = n;
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final people = _peopleValid;
    final quota = _quotaCents;
    if (_name.text.trim().isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Ponle un nombre al pasanaku.')));
      return;
    }
    if (people == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Los participantes van de $pasanakuMinPeople a $pasanakuMaxPeople.',
          ),
        ),
      );
      return;
    }
    if (quota == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Escribe la cuota (mayor que cero).')));
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await ref.read(pasanakuRepositoryProvider).createGroup(
            name: _name.text,
            currency: _currency,
            quotaCents: quota,
            frequency: _frequency,
            startDate: _start,
            participants: people,
            myTurn: _myTurn.clamp(1, people),
            accountId: _accountId,
          );
      if (!mounted) return;
      context.pushReplacement('/cuenta/pasanaku/$id');
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo guardar. Inténtalo de nuevo.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final people = _peopleValid;
    final quota = _quotaCents;
    final accounts = (ref.watch(accountsProvider).value ?? const <AccountBalance>[])
        .where((b) => b.account.currency == _currency && !b.account.archived)
        .toList();
    if (_accountId != null && !accounts.any((b) => b.account.id == _accountId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _accountId = null);
      });
    }
    final turnLimit = people ?? _people;
    final turn = _myTurn.clamp(1, turnLimit);

    String? summary;
    if (people != null && quota != null) {
      final date = pasanakuRoundDate(_start, _frequency, turn);
      summary =
          'Cobrarás ${plainMoney(pasanakuPot(quota, people), _currency)} el '
          '${longDate(date)} (ronda $turn de $people).';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo pasanaku')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context)),
        children: [
          const PasanakuDisclaimer(),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('pasanaku-nombre'),
            controller: _name,
            maxLength: 60,
            buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nombre',
              hintText: 'Ej. Pasanaku de la oficina',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 18),
          Text('¿Cuántas personas son?', style: _h(tokens)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final n in pasanakuPresets)
                ChoiceChip(
                  key: ValueKey('pasanaku-personas-$n'),
                  label: Text('$n'),
                  selected: !_useOther && _people == n,
                  onSelected: (_) => setState(() {
                    _useOther = false;
                    _setPeople(n);
                  }),
                ),
              ChoiceChip(
                key: const ValueKey('pasanaku-personas-otro'),
                label: const Text('Otro número'),
                selected: _useOther,
                onSelected: (_) => setState(() => _useOther = true),
              ),
            ],
          ),
          if (_useOther) ...[
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('pasanaku-otro'),
              controller: _other,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Número de personas',
                helperText: 'De $pasanakuMinPeople a $pasanakuMaxPeople',
                errorText: _other.text.isNotEmpty && people == null
                    ? 'Escribe un número de $pasanakuMinPeople a $pasanakuMaxPeople.'
                    : null,
              ),
              onChanged: (_) => setState(() {
                final n = _peopleValid;
                if (n != null && _myTurn > n) _myTurn = n;
              }),
            ),
          ],
          const SizedBox(height: 18),
          Text('Cuota por ronda', style: _h(tokens)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            key: const ValueKey('pasanaku-moneda'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'BOB', label: Text('Bs')),
              ButtonSegment(value: 'USD', label: Text('USD')),
            ],
            selected: {_currency},
            onSelectionChanged: (s) => setState(() => _currency = s.first),
          ),
          const SizedBox(height: 10),
          AmountField(
            key: const ValueKey('pasanaku-cuota'),
            controller: _quota,
            label: 'Cuota de cada persona',
            currencyHint: _currency == 'USD' ? 'USD' : 'Bs',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 18),
          Text('¿Cada cuánto?', style: _h(tokens)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in PasanakuFrequency.values)
                ChoiceChip(
                  key: ValueKey('pasanaku-frecuencia-${f.code}'),
                  label: Text(f.label),
                  selected: _frequency == f,
                  onSelected: (_) => setState(() => _frequency = f),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ListTile(
            key: const ValueKey('pasanaku-inicio'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.calendar_month_outlined, color: tokens.accent),
            title: const Text(
              'Primera ronda',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(longDate(_start)),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _start,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
              );
              if (d != null && mounted) setState(() => _start = d);
            },
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            key: ValueKey('pasanaku-turno-$turnLimit'),
            initialValue: turn,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Mi turno de cobro'),
            items: [
              for (var n = 1; n <= turnLimit; n++)
                DropdownMenuItem(
                  value: n,
                  child: Text(
                    'Ronda $n · ${shortDay(pasanakuRoundDate(_start, _frequency, n))}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _myTurn = v ?? 1),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<int?>(
            key: ValueKey('pasanaku-cuenta-$_currency'),
            initialValue: _accountId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Cuenta (opcional)',
              helperText:
                  'Con una cuenta puedes anotar el movimiento al confirmar un '
                  'pago o un cobro. Sin cuenta, solo se anota en el cuaderno.',
              helperMaxLines: 3,
            ),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Sin cuenta (solo anotar)'),
              ),
              for (final b in accounts)
                DropdownMenuItem<int?>(
                  value: b.account.id,
                  child: Text(b.account.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => _accountId = v),
          ),
          if (summary != null) ...[
            const SizedBox(height: 16),
            Container(
              key: const ValueKey('pasanaku-resumen'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tokens.chipFill,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: tokens.cardBorder),
              ),
              child: Text(summary, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const ValueKey('pasanaku-guardar'),
            style: FilledButton.styleFrom(minimumSize: const Size(44, 52)),
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(_saving ? 'Guardando…' : 'Crear pasanaku'),
          ),
        ],
      ),
    );
  }

  TextStyle _h(AppTokens tokens) =>
      TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: tokens.text);
}
