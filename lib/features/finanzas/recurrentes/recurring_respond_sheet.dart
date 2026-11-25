import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/db/database.dart';
import '../../../core/money/money.dart';
import '../../../core/money/recurrence.dart';
import '../../../shared/widgets/amount_field.dart';
import '../../../shared/widgets/safe_bottom.dart';
import '../data/recurring_repository.dart';
import '../providers.dart';
import 'recurring_providers.dart';

/// «¿Ya pagaste el internet?» con «Sí, registrar», «Cambiar monto» y
/// «Omitir este mes». Nada se registra solo: aquí responde el usuario.
Future<void> showRecurringRespondSheet(
  BuildContext context,
  WidgetRef ref, {
  required int ruleId,
}) async {
  final repo = ref.read(recurringRepositoryProvider);
  final rule = await repo.get(ruleId);
  if (rule == null || !context.mounted) return;
  final accounts = await ref.read(accountsProvider.future);
  var currency = 'BOB';
  for (final b in accounts) {
    if (b.account.id == rule.accountId) currency = b.account.currency;
  }
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final action = await showModalBottomSheet<_Action>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _RespondBody(rule: rule, currency: currency),
  );
  if (action == null) return;

  final now = DateTime.now();
  try {
    switch (action) {
      case _Register(:final day):
        final id = await repo.register(
          ruleId,
          date: recurringMovementDate(day, now),
          now: now,
        );
        messenger.showSnackBar(
          SnackBar(
            content: Text(id == null
                ? 'Ya estaba respondido.'
                : (rule.kind == 'income'
                    ? 'Ingreso registrado.'
                    : 'Gasto registrado.')),
          ),
        );
      case _ChangeAmount(:final cents, :final updateRule, :final day):
        final id = await repo.register(
          ruleId,
          amountOverride: cents,
          updateRuleAmount: updateRule,
          date: recurringMovementDate(day, now),
          now: now,
        );
        messenger.showSnackBar(
          SnackBar(
            content: Text(id == null
                ? 'Ya estaba respondido.'
                : (rule.kind == 'income'
                    ? 'Ingreso registrado con el nuevo monto.'
                    : 'Gasto registrado con el nuevo monto.')),
          ),
        );
      case _Skip():
        await repo.skip(ruleId, now: now);
        messenger.showSnackBar(
          const SnackBar(content: Text('Omitido. No se registró nada.')),
        );
    }
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No se pudo guardar. Inténtalo de nuevo.')),
    );
  }
}

sealed class _Action {
  const _Action();
}

class _Register extends _Action {
  const _Register(this.day);
  final DateTime day;
}

class _ChangeAmount extends _Action {
  const _ChangeAmount(this.cents, {required this.updateRule, required this.day});
  final int cents;
  final bool updateRule;
  final DateTime day;
}

class _Skip extends _Action {
  const _Skip();
}

class _RespondBody extends StatefulWidget {
  const _RespondBody({required this.rule, required this.currency});

  final RecurringRule rule;
  final String currency;

  @override
  State<_RespondBody> createState() => _RespondBodyState();
}

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

class _RespondBodyState extends State<_RespondBody> {
  final _amount = TextEditingController();
  bool _changing = false;
  bool _updateRule = false;
  String? _error;
  DateTime _day = _today();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final today = _today();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(today.year - 1, today.month, today.day),
      lastDate: today,
      helpText: '¿Qué día lo hiciste?',
      locale: const Locale('es', 'BO'),
    );
    if (picked != null) {
      setState(() => _day = DateTime(picked.year, picked.month, picked.day));
    }
  }

  String _dayLabel() {
    final today = _today();
    final diff = today.difference(_day).inDays;
    if (diff == 0) return 'hoy';
    if (diff == 1) return 'ayer';
    return DateFormat("d 'de' MMMM 'de' y", 'es_BO').format(_day);
  }

  void _confirmChange() {
    int cents;
    try {
      cents = Money.parse(_amount.text);
    } on FormatException {
      setState(() => _error = 'Escribe un monto válido.');
      return;
    }
    if (cents <= 0) {
      setState(() => _error = 'El monto debe ser mayor a cero.');
      return;
    }
    Navigator.pop(
      context,
      _ChangeAmount(cents, updateRule: _updateRule, day: _day),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final rule = widget.rule;
    final income = rule.kind == 'income';
    final due = rule.nextDue.toLocal();
    final today = DateTime.now();
    final overdueDays = DateTime(today.year, today.month, today.day)
        .difference(DateTime(due.year, due.month, due.day))
        .inDays;
    final weekly = rule.frequency != RecurrenceFrequency.monthly.name;
    final skipLabel = weekly ? 'Omitir esta vez' : 'Omitir este mes';

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + safeBottom(context) + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              income
                  ? '¿Ya cobraste ${rule.title}?'
                  : '¿Ya pagaste ${rule.title}?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              Money.format(rule.amount, widget.currency),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 22,
                color: income ? tokens.income : tokens.expense,
              ),
            ),
            if (overdueDays > 0) ...[
              const SizedBox(height: 4),
              Text(
                overdueDays == 1
                    ? 'Venció ayer.'
                    : 'Venció hace $overdueDays días.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Fecha del movimiento: ${_dayLabel()}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: _pickDay,
                  child: const Text('Cambiar fecha'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!_changing) ...[
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.pop(context, _Register(_day)),
                child: const Text('Sí, registrar'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => setState(() => _changing = true),
                child: const Text('Cambiar monto'),
              ),
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => Navigator.pop(context, const _Skip()),
                child: Text(skipLabel),
              ),
              const SizedBox(height: 4),
              Text(
                'Omitir no registra ningún movimiento.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ] else ...[
              AmountField(
                controller: _amount,
                label: 'Monto de esta vez',
                currencyHint: widget.currency == 'USD' ? 'USD' : 'Bs',
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _error!,
                    style: TextStyle(color: tokens.expense),
                  ),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _updateRule,
                onChanged: (v) => setState(() => _updateRule = v ?? false),
                title: const Text('Usar este monto desde ahora'),
                controlAffinity: ListTileControlAffinity.leading,
              ),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: _confirmChange,
                child: const Text('Registrar con este monto'),
              ),
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => setState(() => _changing = false),
                child: const Text('Volver'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
