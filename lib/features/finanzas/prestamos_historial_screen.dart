import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money/money.dart';
import '../../core/providers.dart';
import 'data/loan_repository.dart';
import 'loan_providers.dart';
import '../../shared/friendly_error.dart';

final closedLoansProvider = StreamProvider<List<LoanView>>((ref) {
  return ref
      .watch(loanRepositoryProvider)
      .watchLoans(includeClosed: true)
      .map((list) => list.where((v) => v.loan.status == 'closed').toList());
});

class PrestamosHistorialScreen extends ConsumerWidget {
  const PrestamosHistorialScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Touch database provider so repo is warm
    ref.watch(databaseProvider);
    final closed = ref.watch(closedLoansProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Préstamos cerrados')),
      body: closed.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          if (list.isEmpty) {
            return const Center(child: Text('No hay préstamos cerrados'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final v = list[i];
              return ListTile(
                title: Text(v.loan.person),
                subtitle: Text(
                  '${v.isLent ? 'Te debían' : 'Debías'} · '
                  '${Money.format(v.loan.principal, v.loan.currency)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/prestamos/${v.loan.id}'),
              );
            },
          );
        },
      ),
    );
  }
}
