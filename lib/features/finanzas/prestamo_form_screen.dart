import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'data/finance_repository.dart';
import 'dictado/dictation_logic.dart';
import 'loan_providers.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class PrestamoFormScreen extends ConsumerStatefulWidget {
  const PrestamoFormScreen({super.key, this.prefill});

  /// Lo dictado por voz; el préstamo se guarda solo al tocar «Guardar».
  final LoanPrefill? prefill;

  @override
  ConsumerState<PrestamoFormScreen> createState() => _PrestamoFormScreenState();
}

class _PrestamoFormScreenState extends ConsumerState<PrestamoFormScreen> {
  final _person = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _interest = TextEditingController(text: '0');
  String _direction = 'lent';
  String _currency = 'BOB';
  int? _accountId;
  bool _touchAccount = true;
  DateTime _start = DateTime.now();
  DateTime? _due;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.prefill;
    if (p != null) {
      _direction = p.direction;
      _currency = p.currency;
      _person.text = p.person ?? '';
      if (p.amountCents != null) _amount.text = centsToField(p.amountCents!);
    }
  }

  @override
  void dispose() {
    _person.dispose();
    _amount.dispose();
    _note.dispose();
    _interest.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final person = _person.text.trim();
    if (person.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Indica el nombre de la persona')),
      );
      return;
    }
    int principal;
    try {
      principal = Money.parse(_amount.text);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Monto inválido')),
      );
      return;
    }
    if (principal <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El monto debe ser mayor a 0')),
      );
      return;
    }

    var interestBps = 0;
    final interestText = _interest.text.trim();
    if (interestText.isNotEmpty && interestText != '0') {
      try {
        // 2% → 200 bps
        final pct = double.parse(interestText.replaceAll(',', '.'));
        interestBps = (pct * 100).round();
      } catch (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Interés inválido (ej. 2 o 2,5)')),
        );
        return;
      }
    }

    if (_touchAccount && _accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige la cuenta o desactiva el movimiento')),
      );
      return;
    }

    if (_touchAccount && _direction == 'lent' && _accountId != null) {
      final balances = ref.read(accountsProvider).value ?? [];
      AccountBalance? picked;
      for (final b in balances) {
        if (b.account.id == _accountId) {
          picked = b;
          break;
        }
      }
      if (picked != null && principal > picked.balance) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Saldo insuficiente en ${picked.account.name} '
              '(${Money.format(picked.balance, _currency)})',
            ),
          ),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      await ref.read(loanRepositoryProvider).createLoan(
            person: person,
            direction: _direction,
            currency: _currency,
            principal: principal,
            startDate: _start,
            dueDate: _due,
            interestBps: interestBps,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            accountId: _accountId,
            touchAccount: _touchAccount,
          );
      ref.invalidate(loansProvider);
      ref.invalidate(accountsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _direction == 'lent'
                ? 'Préstamo a $person registrado'
                : 'Deuda con $person registrada',
          ),
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo préstamo')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context)),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'lent',
                label: Text('Me deben'),
                icon: Icon(Icons.call_received_rounded),
              ),
              ButtonSegment(
                value: 'borrowed',
                label: Text('Yo debo'),
                icon: Icon(Icons.call_made_rounded),
              ),
            ],
            selected: {_direction},
            onSelectionChanged: (s) => setState(() => _direction = s.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _person,
            decoration: InputDecoration(
              labelText: _direction == 'lent' ? '¿A quién prestaste?' : '¿Quién te prestó?',
              hintText: 'Nombre',
            ),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 14),
          Text('Moneda', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'BOB', label: Text('Bs')),
              ButtonSegment(value: 'USD', label: Text('USD')),
            ],
            selected: {_currency},
            onSelectionChanged: (s) => setState(() => _currency = s.first),
          ),
          const SizedBox(height: 14),
          AmountField(
            controller: _amount,
            label: 'Monto',
            currencyHint: _currency == 'USD' ? 'USD' : 'Bs',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _interest,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Interés mensual % (opcional)',
              hintText: '0',
              helperText:
                  'Simple: cada 30 días desde el inicio. No es compuesto.',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _touchAccount,
            onChanged: (v) => setState(() => _touchAccount = v),
            title: Text(
              _direction == 'lent'
                  ? 'Descontar de una cuenta'
                  : 'Sumar a una cuenta',
              style: TextStyle(
                color: dark ? Colors.white : AppColors.navy,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              'Desactívalo si el préstamo ya existía y solo quieres llevar el control',
            ),
          ),
          if (_touchAccount)
            accounts.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(loadErrorText),
              data: (list) {
                final filtered =
                    list.where((b) => b.account.currency == _currency).toList();
                if (filtered.isEmpty) {
                  return Text(
                    'No hay cuentas en ${_currency == 'USD' ? 'USD' : 'Bs'}. Crea una o cambia la moneda.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  );
                }
                _accountId ??= filtered.first.account.id;
                if (!filtered.any((b) => b.account.id == _accountId)) {
                  _accountId = filtered.first.account.id;
                }
                final needsFunds = _direction == 'lent';
                final usable = needsFunds
                    ? filtered.where((b) => b.balance > 0).toList()
                    : filtered;
                if (needsFunds && usable.isEmpty) {
                  return Text(
                    'Ninguna cuenta en ${_currency == 'USD' ? 'USD' : 'Bs'} '
                    'tiene saldo para prestar. Agrega dinero primero o desactiva '
                    '“Descontar de una cuenta”.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.tokens.expense,
                          fontWeight: FontWeight.w600,
                        ),
                  );
                }
                _accountId ??= usable.first.account.id;
                if (!usable.any((b) => b.account.id == _accountId)) {
                  _accountId = usable.first.account.id;
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<int>(
                      // ignore: deprecated_member_use
                      value: _accountId,
                      decoration: InputDecoration(
                        labelText: _direction == 'lent'
                            ? 'Cuenta de donde sale el dinero'
                            : 'Cuenta donde entra el dinero',
                        helperText: needsFunds
                            ? 'Solo cuentas con saldo'
                            : null,
                      ),
                      items: [
                        for (final b in usable)
                          DropdownMenuItem(
                            value: b.account.id,
                            child: Text(
                              '${b.account.name} · ${Money.format(b.balance, b.account.currency)}',
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _accountId = v),
                    ),
                  ],
                );
              },
            ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fecha de inicio'),
            subtitle: Text(DateFormat('d MMM y', 'es_BO').format(_start)),
            trailing: const Icon(Icons.event_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _start,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 1)),
              );
              if (d != null && context.mounted) setState(() => _start = d);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fecha límite'),
            subtitle: Text(
              _due == null
                  ? 'Sin fecha (opcional)'
                  : DateFormat('d MMM y', 'es_BO').format(_due!),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_due != null)
                  IconButton(
                    onPressed: () => setState(() => _due = null),
                    icon: const Icon(Icons.clear),
                  ),
                const Icon(Icons.alarm_outlined),
              ],
            ),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _due ?? DateTime.now().add(const Duration(days: 30)),
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
              );
              if (d != null && context.mounted) setState(() => _due = d);
            },
          ),
          if (_due != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Se creará una tarea en la agenda con aviso 3 días antes.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Nota (opcional)'),
            maxLines: 2,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar préstamo'),
          ),
        ],
      ),
    );
  }
}
