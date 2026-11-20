import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/bank_card.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'data/finance_repository.dart';
import 'providers.dart';

class CuentaDetailScreen extends ConsumerWidget {
  const CuentaDetailScreen({super.key, required this.accountId});

  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(accountDetailProvider(accountId));
    final txs = ref.watch(accountTransactionsProvider(accountId));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? AppColors.teal : AppColors.royal;

    return detail.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (bal) {
        if (bal == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Cuenta no encontrada')),
          );
        }
        final a = bal.account;
        final diff = a.declaredBalance == null
            ? null
            : bal.balance - a.declaredBalance!;

        return Scaffold(
          appBar: AppBar(
            title: Text(a.name),
            actions: [
              IconButton(
                tooltip: 'Conciliar saldo',
                onPressed: () => _reconcile(context, ref, bal),
                icon: const Icon(Icons.fact_check_outlined),
              ),
              IconButton(
                tooltip: 'Renombrar',
                onPressed: () => _rename(context, ref, a),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Eliminar',
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Eliminar cuenta'),
                      content: Text(
                        '¿Archivar “${a.name}”? Dejará de verse en el resumen.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Archivar'),
                        ),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  await ref.read(financeRepositoryProvider).patchAccount(
                        id: a.id,
                        archived: true,
                      );
                  if (context.mounted) context.pop();
                },
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: () => context.push(
              '/movimientos/nuevo?kind=expense&accountId=${a.id}',
            ),
            child: const Icon(Icons.add),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context, extra: 88)),
            children: [
              BankCardVisual(
                template: templateForAccount(
                  type: a.type,
                  bankCode: a.bankCode,
                  accountName: a.name,
                  cardColor: a.cardColor,
                ),
                name: a.name,
                lastFour: a.lastFour,
                currency: a.currency,
                balanceLabel: Money.format(bal.balance, a.currency),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: Colors.white,
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          iconForAccount(type: a.type, bankCode: a.bankCode),
                          color: accent,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          a.currency == 'USD' ? 'USD' : 'Bolivianos',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('Saldo en Bitácora',
                        style: Theme.of(context).textTheme.bodySmall),
                    MoneyText(
                      bal.balance,
                      currency: a.currency,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    if (a.declaredBalance != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Según el banco: ${Money.format(a.declaredBalance!, a.currency)}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      if (diff != null && diff != 0)
                        Text(
                          'Diferencia: ${Money.formatSigned(diff.abs(), a.currency, income: diff > 0)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: diff > 0
                                ? AppColors.income
                                : AppColors.expense,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text('Movimientos',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              txs.when(
                loading: () => const CircularProgressIndicator(),
                error: (e, _) => Text('$e'),
                data: (list) {
                  if (list.isEmpty) {
                    return Text(
                      'Sin movimientos aún.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    );
                  }
                  return Column(
                    children: [
                      for (final t in list)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            t.note?.isNotEmpty == true
                                ? t.note!
                                : _label(t.kind),
                          ),
                          subtitle: Text(
                            DateFormat('d MMM y · HH:mm', 'es_BO')
                                .format(t.date.toLocal()),
                          ),
                          trailing: MoneyText(
                            t.amount,
                            currency: a.currency,
                            signed: true,
                            income: isIncomeKind(t.kind),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  String _label(String kind) => switch (kind) {
        'income' => 'Ingreso',
        'expense' => 'Gasto',
        'transfer_in' => 'Transferencia entrante',
        'transfer_out' => 'Transferencia saliente',
        _ => kind,
      };

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    final ctrl = TextEditingController(text: account.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;
        return AlertDialog(
          title: const Text('Nombre de la cuenta'),
          content: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: inset),
            child: TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                helperText: 'Así se verá en el resumen y en la tarjeta',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );
    if (ok != true || !context.mounted) return;
    final name = ctrl.text.trim();
    ctrl.dispose();
    if (name.isEmpty) return;
    try {
      await ref.read(financeRepositoryProvider).patchAccount(
            id: account.id,
            name: name,
          );
      ref.invalidate(accountsProvider);
      ref.invalidate(accountDetailProvider(account.id));
    } on DuplicateAccountException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _reconcile(
    BuildContext context,
    WidgetRef ref,
    AccountBalance bal,
  ) async {
    final controller = TextEditingController(
      text: bal.account.declaredBalance != null
          ? (bal.account.declaredBalance! / 100).toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Saldo según el banco'),
        content: AmountField(
          controller: controller,
          label: 'Lo que ves en la app del banco',
          currencyHint: bal.account.currency == 'USD' ? 'USD' : 'Bs',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final cents = Money.parse(controller.text);
      await ref.read(financeRepositoryProvider).patchAccount(
            id: bal.account.id,
            declaredBalance: cents,
          );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Monto inválido')),
      );
    }
  }
}
