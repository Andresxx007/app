// 1.10 B2: «Movimientos» pagina en la base. Compara el SQL con la regla de
// texto de siempre (`movementMatches`) y mide con 20.000 movimientos.
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/finanzas/data/movement_query.dart';
import 'package:bitacora/features/finanzas/movement_filters.dart';
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late MovementSearch search;
  late int bob;
  late int usd;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    search = MovementSearch(db);
    bob = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Banco', type: 'bank', currency: 'BOB'),
        );
    usd = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Dólares', type: 'cash', currency: 'USD'),
        );
  });

  tearDown(() async => db.close());

  Future<void> addTx(
    int account,
    String kind,
    int amount,
    DateTime date, {
    String? note,
    int space = 1,
  }) async {
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: account,
            kind: kind,
            amount: amount,
            date: date,
            note: Value(note),
            spaceId: Value(space),
          ),
        );
  }

  group('texto en SQL = regla de siempre', () {
    final notes = <String?>[
      'Supermercado',
      'SUPERMERCADO',
      'Ñandú',
      'ÑANDÚ',
      'Pan de Ñandú',
      'Café Ñandú',
      'Alquiler',
      'Taxi 50',
      'Bs 1.500',
      null,
      '',
    ];
    const kinds = [
      'expense',
      'income',
      'transfer_in',
      'transfer_out',
      'loan_in',
      'loan_out',
      'invest_in',
      'invest_out',
    ];
    const amounts = [1, 50, 5000, 5050, 15000, 123456, 150050, 150000, 100000000, 5];

    Future<void> seed() async {
      var i = 0;
      for (final kind in kinds) {
        for (final amount in amounts) {
          await addTx(
            i.isEven ? bob : usd,
            kind,
            amount,
            DateTime(2026, 11, 1 + (i % 25), 10 + (i % 8)),
            note: notes[i % notes.length],
            space: i % 3 == 0 ? 2 : 1,
          );
          i++;
        }
      }
    }

    const queries = [
      '',
      'super',
      'SUPER',
      'Super',
      'ñandú',
      'Ñandú',
      'ÑANDÚ',
      'ñand',
      'café ñandú',
      'pan de ñ',
      'gasto',
      'ingreso',
      'transferencia',
      'préstamo',
      'inversión',
      'venta',
      '50',
      '5',
      '150',
      '1500',
      '1.500',
      '1.500,5',
      '1.234,56',
      '1234',
      '50,00',
      '50,5',
      'bs 50',
      '\$ 50',
      'usd 1500',
      '1.000.000',
      'xyz',
      'bs',
      'usd',
      '1 500',
      '.',
      ',',
    ];

    test('mismas filas, mismo orden, para cada búsqueda y filtro', () async {
      await seed();
      final everything = await (db.select(db.transactions)
            ..orderBy([
              (t) => OrderingTerm.desc(t.date),
              (t) => OrderingTerm.desc(t.id),
            ]))
          .get();
      final accounts = {
        for (final a in await db.select(db.accounts).get()) a.id: a,
      };

      final combos = <MovementQuery Function(String)>[
        (q) => MovementQuery(text: q),
        (q) => MovementQuery(text: q, kindFilter: 'expense'),
        (q) => MovementQuery(text: q, kindFilter: 'transfer'),
        (q) => MovementQuery(text: q, kindFilter: 'loan'),
        (q) => MovementQuery(text: q, accountId: usd),
        (q) => MovementQuery(text: q, accountId: bob, kindFilter: 'income'),
        (q) => MovementQuery(
              text: q,
              from: DateTime(2026, 11, 5),
              to: DateTime(2026, 11, 12),
            ),
        (q) => MovementQuery(text: q, from: DateTime(2026, 11, 20)),
        (q) => MovementQuery(text: q, to: DateTime(2026, 11, 3)),
        (q) => MovementQuery(text: q, spaceId: 2),
        (q) => MovementQuery(text: q, categoryId: 1),
      ];

      var checked = 0;
      for (final text in queries) {
        for (final make in combos) {
          final mq = make(text);
          final expected = [
            for (final t in everything)
              if ((mq.spaceId == null || t.spaceId == mq.spaceId) &&
                  movementMatches(
                    tx: t,
                    query: mq.text,
                    currency: accounts[t.accountId]!.currency,
                    from: mq.from,
                    to: mq.to,
                    kindFilter: mq.kindFilter,
                    accountId: mq.accountId,
                    categoryId: mq.categoryId,
                  ))
                t.id,
          ];
          final got = [for (final t in await search.all(mq)) t.id];
          expect(got, expected, reason: 'consulta «$text» / ${mq.kindFilter} '
              '${mq.accountId} ${mq.from} ${mq.to} ${mq.spaceId}');
          final totals = await search.totals(mq);
          expect(totals.count, expected.length, reason: 'conteo de «$text»');
          checked++;
        }
      }
      expect(checked, queries.length * combos.length);
    });
  });

  group('páginas', () {
    test('100 por página, orden estable y «hay más»', () async {
      for (var i = 0; i < 250; i++) {
        await addTx(bob, 'expense', 100 + i, DateTime(2026, 11, 1).add(Duration(hours: i)));
      }
      const q = MovementQuery();
      final p1 = await search.page(q, limit: 100);
      expect(p1.rows.length, 100);
      expect(p1.hasMore, isTrue);
      final p3 = await search.page(q, limit: 300);
      expect(p3.rows.length, 250);
      expect(p3.hasMore, isFalse);
      // La primera página es el comienzo exacto de la lista completa.
      expect(
        p1.rows.map((t) => t.id).toList(),
        p3.rows.take(100).map((t) => t.id).toList(),
      );
      // Más reciente primero.
      expect(p1.rows.first.amount, 100 + 249);
      expect(p1.rows.last.amount, 100 + 150);
    });

    test('mismo instante: desempata por id, sin repetir ni saltar filas', () async {
      final d = DateTime(2026, 11, 10, 9);
      for (var i = 0; i < 30; i++) {
        await addTx(bob, 'expense', 100 + i, d);
      }
      final a = await search.page(const MovementQuery(), limit: 10);
      final b = await search.page(const MovementQuery(), limit: 20);
      expect(b.rows.take(10).map((t) => t.id), a.rows.map((t) => t.id));
      expect(b.rows.map((t) => t.id).toSet().length, 20);
    });
  });

  group('totales del encabezado', () {
    test('suman en la base por moneda, solo ingresos y gastos', () async {
      final d = DateTime(2026, 11, 10, 9);
      await addTx(bob, 'income', 100000, d);
      await addTx(bob, 'income', 25050, d);
      await addTx(bob, 'expense', 4000, d);
      await addTx(bob, 'expense', 1050, d);
      await addTx(bob, 'transfer_out', 99999, d); // no cuenta como gasto
      await addTx(usd, 'income', 20000, d);
      await addTx(usd, 'expense', 7500, d);
      final t = await search.totals(const MovementQuery());
      expect(t.count, 7);
      expect(t.byCurrency['BOB'], (income: 125050, expense: 5050));
      expect(t.byCurrency['USD'], (income: 20000, expense: 7500));

      final onlyUsd = await search.totals(MovementQuery(accountId: usd));
      expect(onlyUsd.count, 2);
      expect(onlyUsd.byCurrency.containsKey('BOB'), isFalse);

      final onlyExpenses =
          await search.totals(const MovementQuery(kindFilter: 'expense'));
      expect(onlyExpenses.byCurrency['BOB'], (income: 0, expense: 5050));
    });

    test('sin movimientos: cero y sin monedas', () async {
      final t = await search.totals(const MovementQuery(text: 'nada'));
      expect(t.count, 0);
      expect(t.byCurrency, isEmpty);
    });
  });

  group('20.000 movimientos', () {
    test('la primera página sale en menos de 300 ms', () async {
      final now = DateTime(2026, 11, 20);
      final rows = <TransactionsCompanion>[];
      for (var i = 0; i < 20000; i++) {
        rows.add(
          TransactionsCompanion.insert(
            accountId: i % 7 == 0 ? usd : bob,
            kind: i % 5 == 0 ? 'income' : 'expense',
            amount: 500 + (i * 37) % 90000,
            date: now.subtract(Duration(hours: i)),
            note: Value(i % 3 == 0 ? 'Compra $i' : null),
          ),
        );
      }
      await db.batch((b) => b.insertAll(db.transactions, rows));

      Future<T> timed<T>(String name, Future<T> Function() f, int maxMs) async {
        final sw = Stopwatch()..start();
        final r = await f();
        sw.stop();
        // ignore: avoid_print
        print('PERF Movimientos $name: ${sw.elapsedMilliseconds} ms');
        expect(sw.elapsedMilliseconds, lessThan(maxMs), reason: name);
        return r;
      }

      final first = await timed(
        'primera página',
        () => search.page(const MovementQuery(), limit: 100),
        300,
      );
      expect(first.rows.length, 100);
      expect(first.hasMore, isTrue);
      await timed(
        'totales del encabezado',
        () => search.totals(const MovementQuery()),
        300,
      );
      final byAccount = await timed(
        'filtro por cuenta',
        () => search.page(MovementQuery(accountId: usd), limit: 100),
        300,
      );
      expect(byAccount.rows.every((t) => t.accountId == usd), isTrue);
      final byDate = await timed(
        'filtro por fechas',
        () => search.page(
          MovementQuery(from: DateTime(2026, 10, 1), to: DateTime(2026, 10, 31)),
          limit: 100,
        ),
        300,
      );
      expect(
        byDate.rows.every(
          (t) => t.date.month == 10 && t.date.year == 2026,
        ),
        isTrue,
      );
      final text = await timed(
        'búsqueda por texto',
        () => search.page(const MovementQuery(text: 'compra 19'), limit: 100),
        1000,
      );
      expect(text.rows, isNotEmpty);
    });
  });
}
