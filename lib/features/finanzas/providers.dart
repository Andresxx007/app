import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/money/fx_service.dart';
import '../../core/providers.dart';
import 'data/finance_repository.dart';

final financeRepositoryProvider = Provider<FinanceRepository>((ref) {
  return FinanceRepository(ref.watch(databaseProvider));
});

final fxServiceProvider = Provider<FxService>((ref) {
  return FxService(ref.watch(databaseProvider));
});

enum TotalDisplay { bob, usd, separate }

enum FxPreference { official, parallel }

class FinancePrefs {
  const FinancePrefs({
    this.totalDisplay = TotalDisplay.bob,
    this.fxPreference = FxPreference.parallel,
  });

  final TotalDisplay totalDisplay;
  final FxPreference fxPreference;

  FinancePrefs copyWith({
    TotalDisplay? totalDisplay,
    FxPreference? fxPreference,
  }) {
    return FinancePrefs(
      totalDisplay: totalDisplay ?? this.totalDisplay,
      fxPreference: fxPreference ?? this.fxPreference,
    );
  }

  String get fxKind =>
      fxPreference == FxPreference.parallel ? 'parallel' : 'official';

  String get fxLabel =>
      fxPreference == FxPreference.parallel ? 'paralelo' : 'oficial';
}

class FinancePrefsNotifier extends Notifier<FinancePrefs> {
  @override
  FinancePrefs build() => const FinancePrefs();

  void setTotalDisplay(TotalDisplay v) =>
      state = state.copyWith(totalDisplay: v);

  void setFxPreference(FxPreference v) =>
      state = state.copyWith(fxPreference: v);
}

final financePrefsProvider =
    NotifierProvider<FinancePrefsNotifier, FinancePrefs>(
  FinancePrefsNotifier.new,
);

final fxRatesProvider = StreamProvider<FxRates>((ref) {
  return ref.watch(fxServiceProvider).watchRates();
});

final accountsProvider = StreamProvider<List<AccountBalance>>((ref) {
  return ref.watch(financeRepositoryProvider).watchAccountBalances();
});

final recentTransactionsProvider =
    StreamProvider<List<Transaction>>((ref) {
  return ref.watch(financeRepositoryProvider).watchRecentTransactions();
});

final categoriesProvider =
    StreamProvider.family<List<Category>, String>((ref, kind) {
  return ref.watch(financeRepositoryProvider).watchCategories(kind);
});

final allCategoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(financeRepositoryProvider).watchAllCategories();
});

final accountDetailProvider =
    StreamProvider.family<AccountBalance?, int>((ref, id) {
  return ref.watch(financeRepositoryProvider).watchAccountBalances().map((list) {
    for (final b in list) {
      if (b.account.id == id) return b;
    }
    return null;
  });
});

final accountTransactionsProvider =
    StreamProvider.family<List<Transaction>, int>((ref, accountId) {
  return ref
      .watch(financeRepositoryProvider)
      .watchAccountTransactions(accountId);
});

final monthSummaryProvider = FutureProvider<MonthSummary>((ref) async {
  // Dependencias para invalidar al cambiar movimientos / FX / preferencias.
  await ref.watch(recentTransactionsProvider.future);
  final rates = await ref.watch(fxRatesProvider.future);
  final prefs = ref.watch(financePrefsProvider);
  final rateE4 = prefs.fxPreference == FxPreference.parallel
      ? rates.parallelE4
      : rates.officialE4;
  return ref
      .read(financeRepositoryProvider)
      .monthSummary(DateTime.now(), rateE4);
});
