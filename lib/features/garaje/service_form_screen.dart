import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/visible_text_field.dart';
import '../finanzas/providers.dart';
import 'garaje_providers.dart';

class ServiceFormScreen extends ConsumerStatefulWidget {
  const ServiceFormScreen({
    super.key,
    required this.vehicleId,
    this.taskId,
  });

  final int vehicleId;
  final int? taskId;

  @override
  ConsumerState<ServiceFormScreen> createState() => _ServiceFormScreenState();
}

class _ServiceFormScreenState extends ConsumerState<ServiceFormScreen> {
  final _cost = TextEditingController();
  final _odometer = TextEditingController();
  final _shop = TextEditingController();
  final _notes = TextEditingController();
  int? _accountId;
  int? _taskId;
  var _saving = false;
  var _logCost = false;
  String? _taskName;

  @override
  void initState() {
    super.initState();
    _taskId = widget.taskId;
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(garajeRepositoryProvider);
    final odo = await repo.currentOdometerKm(widget.vehicleId);
    if (mounted && odo > 0) _odometer.text = '$odo';
    if (_taskId != null) {
      final t = await repo.getTask(_taskId!);
      if (mounted && t != null) setState(() => _taskName = t.name);
    }
    final accounts = await ref.read(accountsProvider.future);
    if (mounted && accounts.isNotEmpty && _accountId == null) {
      setState(() => _accountId = accounts.first.account.id);
    }
  }

  @override
  void dispose() {
    _cost.dispose();
    _odometer.dispose();
    _shop.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    late final int cents;
    try {
      if (!_logCost) {
        cents = 0;
      } else {
        final raw = _cost.text.trim();
        cents = raw.isEmpty ? 0 : Money.parse(raw);
      }
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Costo inválido')),
      );
      return;
    }
    final odo = int.tryParse(_odometer.text.trim());
    if (odo == null || odo < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el kilometraje')),
      );
      return;
    }
    if (cents > 0 && _accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige la cuenta con la que pagaste')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(garajeRepositoryProvider).recordService(
            vehicleId: widget.vehicleId,
            accountId: cents > 0 ? _accountId : null,
            costCents: cents,
            odometerKm: odo,
            date: DateTime.now(),
            taskId: _taskId,
            shop: _shop.text,
            notes: _notes.text,
          );
      ref.invalidate(vehicleProvider(widget.vehicleId));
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
    final accounts = ref.watch(accountsProvider);
    final tasks = ref.watch(vehicleTasksProvider(widget.vehicleId));

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(
        title: Text(
          _taskName == null ? 'Anotar mantenimiento' : 'Hecho: $_taskName',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.chipFill,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'Anota qué se hizo y el km del tablero. Así sabes cuándo toca '
              'el próximo (por km o por meses). El gasto en Bs es opcional.',
              style: TextStyle(
                color: tokens.mutedText,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (widget.taskId == null)
            tasks.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (list) => DropdownButtonFormField<int?>(
                initialValue: _taskId,
                decoration: const InputDecoration(
                  labelText: 'Qué mantenimiento',
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Otro / sin plan'),
                  ),
                  for (final t in list)
                    DropdownMenuItem(value: t.id, child: Text(t.name)),
                ],
                onChanged: (v) => setState(() {
                  _taskId = v;
                  _taskName = v == null
                      ? null
                      : list.where((t) => t.id == v).firstOrNull?.name;
                }),
              ),
            ),
          if (widget.taskId == null) const SizedBox(height: 12),
          VisibleTextField(
            controller: _odometer,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Kilometraje al hacerlo',
              hintText: 'Ej. 45200',
              helperText: 'Del tablero, el día del servicio',
            ),
          ),
          const SizedBox(height: 12),
          VisibleTextField(
            controller: _shop,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Taller o lugar (opcional)',
            ),
          ),
          const SizedBox(height: 12),
          VisibleTextField(
            controller: _notes,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Notas (opcional)',
              hintText: 'Ej. aceite 5W-30, filtro original',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Anotar cuánto pagué'),
            subtitle: Text(
              'Solo si quieres restarlo de una cuenta. No es obligatorio.',
              style: TextStyle(color: tokens.mutedText, fontSize: 13),
            ),
            value: _logCost,
            onChanged: (v) => setState(() => _logCost = v),
          ),
          if (_logCost) ...[
            const SizedBox(height: 8),
            VisibleTextField(
              controller: _cost,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Costo (Bs)',
                hintText: 'Ej. 280',
              ),
            ),
            const SizedBox(height: 12),
            accounts.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (list) => DropdownButtonFormField<int>(
                key: ValueKey('acc-$_accountId'),
                initialValue: _accountId,
                decoration: const InputDecoration(
                  labelText: 'Cuenta con la que pagaste',
                ),
                items: [
                  for (final a in list)
                    DropdownMenuItem(
                      value: a.account.id,
                      child: Text(a.account.name),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _saving ? 'Guardando…' : 'Guardar mantenimiento',
            ),
          ),
        ],
      ),
    );
  }
}
