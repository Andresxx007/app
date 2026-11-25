import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../espacios/space_providers.dart';

import '../../core/money/fx_service.dart';
import '../../core/providers.dart';
import 'data/analytics_repository.dart';
import 'data/investment_repository.dart';
import 'loan_providers.dart';
import 'providers.dart';

final investmentRepositoryProvider = Provider<InvestmentRepository>((ref) {
  return InvestmentRepository(ref.watch(databaseProvider));
});

final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  return AnalyticsRepository(ref.watch(databaseProvider));
});

final investmentsProvider = StreamProvider<List<InvestmentView>>((ref) {
  return ref.watch(investmentRepositoryProvider).watchInvestments();
});

final investmentDetailProvider = StreamProvider.family<InvestmentView?, int>((
  ref,
  id,
) {
  return ref.watch(investmentRepositoryProvider).watchInvestment(id);
});

final netWorthProvider = FutureProvider<NetWorthSnapshot>((ref) async {
  await ref.watch(investmentsProvider.future);
  await ref.watch(accountsProvider.future);
  await ref.watch(loansProvider.future);
  final rates = await ref.watch(fxRatesProvider.future);
  final prefs = ref.watch(financePrefsProvider);
  final rateE4 = rates.activeE4(prefs.fxKind);
  return ref.read(investmentRepositoryProvider).netWorth(rateE4);
});

/// Patrimonio con el otro tipo de cambio, solo si existen ambos y difieren
/// más de 2 %. Si no, nulo (no se muestra).
final netWorthSecondProvider =
    FutureProvider<({String label, int rateE4, int totalBob})?>((ref) async {
      await ref.watch(investmentsProvider.future);
      await ref.watch(accountsProvider.future);
      await ref.watch(loansProvider.future);
      final rates = await ref.watch(fxRatesProvider.future);
      final prefs = ref.watch(financePrefsProvider);
      final second = rates.meaningfulSecond(prefs.fxKind);
      if (second == null) return null;
      final snap = await ref
          .read(investmentRepositoryProvider)
          .netWorth(second.rateE4);
      return (
        label: fxSourceDisplay(rates.sourceOf(second.kind)).toLowerCase(),
        rateE4: second.rateE4,
        totalBob: snap.totalBob,
      );
    });

final portfolioHistoryProvider = FutureProvider<List<PortfolioPoint>>((
  ref,
) async {
  await ref.watch(investmentsProvider.future);
  final rates = await ref.watch(fxRatesProvider.future);
  final prefs = ref.watch(financePrefsProvider);
  final rateE4 = rates.activeE4(prefs.fxKind);
  return ref.read(investmentRepositoryProvider).portfolioHistory(rateE4);
});

final categorySpendProvider = FutureProvider<List<CategorySpend>>((ref) async {
  await ref.watch(recentTransactionsProvider.future);
  final spaceId = ref.watch(activeSpaceProvider);
  final rates = await ref.watch(fxRatesProvider.future);
  final prefs = ref.watch(financePrefsProvider);
  final rateE4 = rates.activeE4(prefs.fxKind);
  return ref
      .read(analyticsRepositoryProvider)
      .expensesByCategory(DateTime.now(), rateE4, spaceId: spaceId);
});

final monthFlowsProvider = FutureProvider<List<MonthFlow>>((ref) async {
  await ref.watch(recentTransactionsProvider.future);
  final spaceId = ref.watch(activeSpaceProvider);
  final rates = await ref.watch(fxRatesProvider.future);
  final prefs = ref.watch(financePrefsProvider);
  final rateE4 = rates.activeE4(prefs.fxKind);
  return ref
      .read(analyticsRepositoryProvider)
      .lastMonths(6, rateE4, spaceId: spaceId);
});
