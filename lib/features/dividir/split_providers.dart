import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../finanzas/loan_providers.dart';
import '../finanzas/providers.dart';
import 'split_repository.dart';

final splitRepositoryProvider = Provider<SplitRepository>((ref) {
  return SplitRepository(
    ref.watch(databaseProvider),
    ref.watch(financeRepositoryProvider),
    ref.watch(loanRepositoryProvider),
  );
});

/// Préstamos ligados a un gasto dividido (los que nacieron de él).
final linkedLoansProvider = FutureProvider.autoDispose.family<List<Loan>, int>((
  ref,
  transactionId,
) {
  return ref.read(loanRepositoryProvider).loansForSource(transactionId);
});
