// Cierre C4: con 20.000 movimientos las pantallas grandes deben cargar en
// menos de 1 s. Mide las consultas reales (no la interfaz).
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/dolares/fx_ledger_repository.dart';
import 'package:bitacora/features/finanzas/data/analytics_repository.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/investment_repository.dart';
import 'package:bitacora/features/finanzas/data/movement_query.dart';
import 'package:bitacora/features/hoy/hoy_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _limit = Duration(seconds: 1);
const _n = 20000;

Future<T> _timed<T>(String name, Future<T> Function() f) async {
  final sw = Stopwatch()..start();
  final r = await f();
  sw.stop();
  // ignore: avoid_print
  print('PERF $name: ${sw.elapsedMilliseconds} ms');
  expect(sw.elapsed, lessThan(_limit), reason: '$name tardó demasiado');
  return r;
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final bob = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Banco', type: 'bank', currency: 'BOB'),
        );
    final usd = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Dólares', type: 'cash', currency: 'USD'),
        );
    final cats = <int>[];
    for (var i = 0; i < 12; i++) {
      cats.add(await db.into(db.categories).insert(
            CategoriesCompanion.insert(name: 'Cat $i', kind: 'expense'),
          ));
    }
    final now = DateTime.now();
    final rows = <TransactionsCompanion>[];
    for (var i = 0; i < _n; i++) {
      final expense = i % 5 != 0;
      rows.add(
        TransactionsCompanion.insert(
          accountId: i % 7 == 0 ? usd : bob,
          kind: expense ? 'expense' : 'income',
          amount: 500 + (i * 37) % 90000,
          date: now.subtract(Duration(hours: i)), // ~2,3 años
          categoryId: Value(expense ? cats[i % cats.length] : null),
        ),
      );
    }
    await db.batch((b) => b.insertAll(db.transactions, rows));
    for (var i = 0; i < 60; i++) {
      await db.into(db.fxLots).insert(
            FxLotsCompanion.insert(
              asset: 'USD',
              date: now.subtract(Duration(days: i * 3)),
              qtyCents: 10000,
              remainingCents: 10000,
              rateE4: const Value(69600),
            ),
          );
    }
  });

  tearDown(() async => db.close());

  test('Resumen con 20.000 movimientos', () async {
    final fin = FinanceRepository(db);
    await _timed('Resumen · saldos por cuenta',
        () => fin.watchAccountBalances().first);
    await _timed('Resumen · resumen del mes',
        () => fin.monthSummary(DateTime.now(), 69600));
    await _timed('Resumen · últimos 20 movimientos',
        () => fin.watchRecentTransactions().first);
    await _timed('Editar movimiento · uno por id',
        () => fin.transactionById(12345));
    // Desde 1.10 la lista Movimientos ya no carga el historial: pide páginas.
    await _timed('Movimientos · primera página (100)',
        () => MovementSearch(db).page(const MovementQuery(), limit: 100));
  });

  test('Hoy con 20.000 movimientos', () async {
    await _timed('Hoy · cargar', () => HoyRepository(db).load(DateTime.now()));
  });

  test('Reportes con 20.000 movimientos', () async {
    final an = AnalyticsRepository(db);
    await _timed('Reportes · gasto por categoría',
        () => an.expensesByCategory(DateTime.now(), 69600));
    await _timed('Reportes · últimos 6 meses',
        () => an.lastMonths(6, 69600));
    await _timed('Reportes · historia de inversiones',
        () => InvestmentRepository(db).portfolioHistory(69600));
  });

  test('Dólares con 20.000 movimientos', () async {
    final fx = FxLedgerRepository(db);
    await _timed('Dólares · lotes', () => fx.watchLots('USD').first);
  });
}
