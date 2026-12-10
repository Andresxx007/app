import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../finanzas/providers.dart';
import 'data/month_plan_repository.dart';

final monthPlanRepositoryProvider = Provider<MonthPlanRepository>((ref) {
  return MonthPlanRepository(
    ref.watch(databaseProvider),
    ref.watch(financeRepositoryProvider),
  );
});

/// Plan del mes actual; lo crea (y siembra) la primera vez que se pide.
final monthPlanProvider =
    FutureProvider.autoDispose<MonthPlanView>((ref) async {
  return ref.watch(monthPlanRepositoryProvider).loadOrCreate();
});

final termDepositsProvider =
    StreamProvider.autoDispose<List<TermDeposit>>((ref) {
  return ref.watch(monthPlanRepositoryProvider).watchTermDeposits();
});

final cushionProvider = FutureProvider.autoDispose<
    ({int savingsCents, int avgSpendCents, double months})>((ref) {
  return ref.watch(monthPlanRepositoryProvider).cushionMonths();
});
