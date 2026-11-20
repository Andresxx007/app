import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../shared/widgets/money_text.dart';
import 'data/finance_repository.dart';
import 'providers.dart';

class MovimientosListScreen extends ConsumerWidget {
  const MovimientosListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txs = ref.watch(recentTransactionsProvider);
    final accounts = ref.watch(accountsProvider);
    final accMap = {
      for (final b in accounts.asData?.value ?? []) b.account.id: b.account,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Movimientos')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/movimientos/nuevo?kind=expense'),
        child: const Icon(Icons.add),
      ),
      body: txs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(child: Text('Sin movimientos'));
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            itemCount: list.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final t = list[i];
              final acc = accMap[t.accountId];
              final income = isIncomeKind(t.kind);
              return ListTile(
                title: Text(
                  t.note?.isNotEmpty == true ? t.note! : _label(t.kind),
                ),
                subtitle: Text(
                  '${acc?.name ?? 'Cuenta'} · ${DateFormat('d MMM y', 'es_BO').format(t.date.toLocal())}',
                ),
                trailing: MoneyText(
                  t.amount,
                  currency: acc?.currency ?? 'BOB',
                  signed: true,
                  income: income,
                ),
              );
            },
          );
        },
      ),
    );
  }

  String _label(String kind) => switch (kind) {
        'income' => 'Ingreso',
        'expense' => 'Gasto',
        'transfer_in' => 'Transferencia entrante',
        'transfer_out' => 'Transferencia saliente',
        _ => kind,
      };
}
