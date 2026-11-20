import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../agenda/agenda_providers.dart';
import 'data/loan_repository.dart';

final loanRepositoryProvider = Provider<LoanRepository>((ref) {
  return LoanRepository(
    ref.watch(databaseProvider),
    ref.watch(notificationServiceProvider),
    ref.watch(alarmServiceProvider),
  );
});

final loansProvider = StreamProvider<List<LoanView>>((ref) {
  return ref.watch(loanRepositoryProvider).watchLoans();
});

final loanDetailProvider = StreamProvider.family<LoanView?, int>((ref, id) {
  return ref.watch(loanRepositoryProvider).watchLoan(id);
});
