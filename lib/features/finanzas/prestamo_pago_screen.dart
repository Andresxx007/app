import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'data/finance_repository.dart';
import 'loan_providers.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class PrestamoPagoScreen extends ConsumerStatefulWidget {
  const PrestamoPagoScreen({super.key, required this.loanId});

  final int loanId;

  @override
  ConsumerState<PrestamoPagoScreen> createState() => _PrestamoPagoScreenState();
}

class _PrestamoPagoScreenState extends ConsumerState<PrestamoPagoScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  int? _accountId;
  DateTime _date = DateTime.now();
  bool _saving = false;
  bool _filled = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save(
    int remaining,
    String currency, {
    required bool debitAccount,
  }) async {
    int cents;
    try {
      cents = Money.parse(_amount.text);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Monto inválido')),
      );
      return;
    }
    if (_accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige una cuenta')),
      );
      return;
    }
    if (cents <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El monto debe ser mayor a 0')),
      );
      return;
    }
    if (cents > remaining) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No puedes superar lo que falta (${Money.format(remaining, currency)})',
          ),
        ),
      );
      return;
    }

    if (debitAccount) {
      final balances = ref.read(accountsProvider).value ?? [];
      AccountBalance? picked;
      for (final b in balances) {
        if (b.account.id == _accountId) {
          picked = b;
          break;
        }
      }
      if (picked != null && cents > picked.balance) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Saldo insuficiente en ${picked.account.name} '
              '(${Money.format(picked.balance, currency)})',
            ),
          ),
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      await ref.read(loanRepositoryProvider).registerPayment(
            loanId: widget.loanId,
            accountId: _accountId!,
            amount: cents,
            date: _date,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      ref.invalidate(loansProvider);
      ref.invalidate(loanDetailProvider(widget.loanId));
      ref.invalidate(accountsProvider);
      if (!mounted) return;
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
    final detail = ref.watch(loanDetailProvider(widget.loanId));
    final accounts = ref.watch(accountsProvider);

    return detail.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text(loadErrorText))),
      data: (view) {
        if (view == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Préstamo no encontrado')),
          );
        }
        final loan = view.loan;
        final isLent = view.isLent;

        if (!_filled) {
          _amount.text = (view.remaining / 100)
              .toStringAsFixed(2)
              .replaceAll('.', ',');
          _filled = true;
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(isLent ? 'Registrar cobro' : 'Registrar pago'),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context)),
            children: [
              Text(
                isLent
                    ? 'Cobro de ${loan.person}'
                    : 'Pago a ${loan.person}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Falta ${Money.format(view.remaining, loan.currency)}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.tokens.expense,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 16),
              AmountField(
                controller: _amount,
                label: 'Monto',
                currencyHint: loan.currency == 'USD' ? 'USD' : 'Bs',
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    setState(() {
                      _amount.text = (view.remaining / 100)
                          .toStringAsFixed(2)
                          .replaceAll('.', ',');
                    });
                  },
                  child: const Text('Usar monto restante'),
                ),
              ),
              accounts.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text(loadErrorText),
                data: (list) {
                  final filtered = list
                      .where((b) => b.account.currency == loan.currency)
                      .toList();
                  if (filtered.isEmpty) {
                    return Text(
                      'Necesitas una cuenta en ${loan.currency == 'USD' ? 'USD' : 'Bs'}.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    );
                  }
                  final needsFunds = !isLent;
                  final usable = needsFunds
                      ? filtered.where((b) => b.balance > 0).toList()
                      : filtered;
                  if (needsFunds && usable.isEmpty) {
                    return Text(
                      'Ninguna cuenta en ${loan.currency == 'USD' ? 'USD' : 'Bs'} '
                      'tiene saldo para pagar. Agrega dinero o elige otra moneda.',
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
                          labelText:
                              isLent ? 'Cuenta que recibe' : 'Cuenta que paga',
                          helperText: needsFunds
                              ? 'Solo cuentas con saldo aparecen aquí'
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
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Fecha'),
                subtitle: Text(
                  DateFormat('d MMM y · HH:mm', 'es_BO').format(_date),
                ),
                trailing: const Icon(Icons.calendar_month_outlined),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (d == null || !context.mounted) return;
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay.fromDateTime(_date),
                  );
                  if (!context.mounted) return;
                  setState(() {
                    _date = DateTime(
                      d.year,
                      d.month,
                      d.day,
                      t?.hour ?? _date.hour,
                      t?.minute ?? _date.minute,
                    );
                  });
                },
              ),
              TextField(
                controller: _note,
                decoration: const InputDecoration(labelText: 'Nota (opcional)'),
              ),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      isLent ? context.tokens.income : context.tokens.accent,
                ),
                onPressed: _saving
                    ? null
                    : () => _save(
                          view.remaining,
                          loan.currency,
                          debitAccount: !isLent,
                        ),
                child: Text(
                  _saving
                      ? 'Guardando…'
                      : (isLent ? 'Confirmar cobro' : 'Confirmar pago'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
