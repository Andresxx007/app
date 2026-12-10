import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../agenda/agenda_providers.dart';
import 'data/budget_purchase_repository.dart';

final budgetPurchaseRepositoryProvider =
    Provider<BudgetPurchaseRepository>((ref) {
  return BudgetPurchaseRepository(
    ref.watch(databaseProvider),
    ref.watch(notificationServiceProvider),
  );
});

final budgetsMonthProvider =
    StreamProvider.family<List<BudgetProgress>, String>((ref, month) {
  return ref
      .watch(budgetPurchaseRepositoryProvider)
      .watchBudgetsForMonth(month);
});

final currentMonthBudgetsProvider = StreamProvider<List<BudgetProgress>>((ref) {
  final month = BudgetPurchaseRepository.monthKey();
  return ref
      .watch(budgetPurchaseRepositoryProvider)
      .watchBudgetsForMonth(month);
});

final plannedPurchasesProvider = StreamProvider<List<PurchaseView>>((ref) {
  return ref.watch(budgetPurchaseRepositoryProvider).watchPurchases();
});

/// Chanchitos / alcancías (no son compras planificadas).
final piggyPocketsProvider = StreamProvider<List<PurchaseView>>((ref) {
  return ref.watch(budgetPurchaseRepositoryProvider).watchPiggies();
});
