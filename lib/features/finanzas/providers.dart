import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/db/database.dart';
import '../../core/money/fx_service.dart';
import '../../core/providers.dart';
import 'data/bank_yield_service.dart';
import '../espacios/space_providers.dart';
import 'data/finance_repository.dart';
import 'data/movement_query.dart';

final financeRepositoryProvider = Provider<FinanceRepository>((ref) {
  return FinanceRepository(ref.watch(databaseProvider));
});

final bankYieldServiceProvider = FutureProvider<BankYieldService>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return BankYieldService(ref.watch(financeRepositoryProvider), prefs);
});

/// Interés de un mes cerrado que el usuario aún no registró ni ignoró.
/// Nada se inserta solo: la tarjeta de la cuenta pide confirmación.
final yieldProposalProvider = FutureProvider.family<YieldProposal?, int>((
  ref,
  accountId,
) async {
  final detail = await ref.watch(accountDetailProvider(accountId).future);
  if (detail == null) return null;
  final service = await ref.watch(bankYieldServiceProvider.future);
  return service.pendingFor(detail.account, DateTime.now());
});

final fxServiceProvider = Provider<FxService>((ref) {
  return FxService(ref.watch(databaseProvider));
});

enum TotalDisplay { bob, usd, separate }

enum FxPreference { official, parallel }

class FinancePrefs {
  const FinancePrefs({
    this.totalDisplay = TotalDisplay.bob,
    this.fxPreference = FxPreference.official,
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
  static const _kDisplay = 'finance_total_display';
  static const _kFx = 'finance_fx_preference';

  @override
  FinancePrefs build() {
    // Lectura síncrona no disponible; arrancamos default y hidratamos.
    Future.microtask(_hydrate);
    return const FinancePrefs();
  }

  Future<void> _hydrate() async {
    final prefs = await SharedPreferences.getInstance();
    final display = prefs.getString(_kDisplay);
    final fx = prefs.getString(_kFx);
    state = FinancePrefs(
      totalDisplay: switch (display) {
        'usd' => TotalDisplay.usd,
        'separate' => TotalDisplay.separate,
        _ => TotalDisplay.bob,
      },
      fxPreference: fx == 'parallel'
          ? FxPreference.parallel
          : FxPreference.official,
    );
  }

  Future<void> setTotalDisplay(TotalDisplay v) async {
    state = state.copyWith(totalDisplay: v);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDisplay, switch (v) {
      TotalDisplay.bob => 'bob',
      TotalDisplay.usd => 'usd',
      TotalDisplay.separate => 'separate',
    });
  }

  Future<void> setFxPreference(FxPreference v) async {
    state = state.copyWith(fxPreference: v);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kFx,
      v == FxPreference.official ? 'official' : 'parallel',
    );
  }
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

final recentTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  return ref
      .watch(financeRepositoryProvider)
      .watchRecentTransactions(spaceId: ref.watch(activeSpaceProvider));
});

/// Historial completo (T6). Resumen sigue usando [recentTransactionsProvider]
/// solo como “últimos” en la home.
final allTransactionsProvider = StreamProvider<List<Transaction>>((ref) {
  return ref
      .watch(financeRepositoryProvider)
      .watchAllTransactions(spaceId: ref.watch(activeSpaceProvider));
});

final categoriesProvider = StreamProvider.family<List<Category>, String>((
  ref,
  kind,
) {
  return ref.watch(financeRepositoryProvider).watchCategories(kind);
});

final allCategoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(financeRepositoryProvider).watchAllCategories();
});

final accountDetailProvider = StreamProvider.family<AccountBalance?, int>((
  ref,
  id,
) {
  return ref.watch(financeRepositoryProvider).watchAccountBalances().map((
    list,
  ) {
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

/// Avisa cada vez que se escribe en `transactions`, sin leer ninguna fila.
/// Sirve de disparador barato: antes el resumen del mes observaba el historial
/// completo y con 20.000 movimientos lo cargaba entero solo para enterarse.
final transactionsTickProvider = StreamProvider<int>((ref) {
  final db = ref.watch(databaseProvider);
  var n = 0;
  return db
      .tableUpdates(TableUpdateQuery.onTable(db.transactions))
      .map((_) => ++n);
});

/// Qué página de movimientos se pide: el filtro y cuántos como máximo.
typedef MovementPageKey = ({MovementQuery query, int limit});

/// Los [MovementPageKey.limit] movimientos más recientes que cumplen el filtro,
/// leídos con SQL (nunca se trae el historial completo a la memoria). Se
/// vuelve a leer sola cuando se escribe en `transactions`.
final movementPageProvider = FutureProvider.autoDispose
    .family<MovementPage, MovementPageKey>((ref, key) async {
  ref.watch(transactionsTickProvider);
  final db = ref.watch(databaseProvider);
  return MovementSearch(db).page(key.query, limit: key.limit);
});

/// ¿Existe al menos un movimiento (en cualquier espacio)? Una consulta de una fila.
final hasAnyTransactionProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.transactions)..limit(1)).watch().map((r) => r.isNotEmpty);
});

final monthSummaryProvider = FutureProvider<MonthSummary>((ref) async {
  // Refresca con cualquier cambio de cuentas o historial (no solo los últimos 20).
  ref.watch(accountsProvider);
  ref.watch(transactionsTickProvider);
  final rates = await ref.watch(fxRatesProvider.future);
  final prefs = ref.watch(financePrefsProvider);
  final rateE4 = rates.activeE4(prefs.fxKind);
  // Resumen del mes: todas las cuentas y todos los espacios. No usa el
  // filtro de espacio (eso es solo para listas). Ingresos = income;
  // gastos = expense + tab_charge (el pago de fiado no se vuelve a sumar).
  return ref
      .read(financeRepositoryProvider)
      .monthSummary(
        DateTime.now(),
        rateE4,
        spaceId: null,
      );
});
