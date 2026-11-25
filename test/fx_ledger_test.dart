import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/dolares/fx_ledger_repository.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/hoy/hoy_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late FxLedgerRepository ledger;
  late FinanceRepository finance;
  late int bs;
  late int usd;

  final now = DateTime(2026, 11, 25, 10);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    ledger = FxLedgerRepository(db);
    finance = FinanceRepository(db);
    bs = await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: 'Banco',
            currency: 'BOB',
            type: 'bank',
            initialBalance: const Value(5000000),
          ),
        );
    usd = await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: 'Dólares',
            currency: 'USD',
            type: 'cash',
          ),
        );
  });

  tearDown(() => db.close());

  Future<void> book() async {
    await ledger.addLot(
      asset: 'USD',
      date: DateTime(2026, 9, 1),
      qtyCents: 10000,
      rateE4: 95000,
    );
    await ledger.addLot(
      asset: 'USD',
      date: DateTime(2026, 10, 1),
      qtyCents: 22000,
      rateE4: 100000,
    );
  }

  test('el resumen del libro coincide con el cálculo a mano', () async {
    await book();
    final s = await ledger.summary('USD', 117500);
    expect(s.bookCents, 32000);
    expect(s.costBobCents, 315000);
    expect(s.valueBobCents, 376000);
    expect(s.gainBobCents, 61000);
    expect(s.averageRateE4, 98438);
    expect(s.unknownCents, 0);
  });

  test('sin tipo de cambio no hay valor ni ganancia', () async {
    await book();
    final s = await ledger.summary('USD', null);
    expect(s.valueBobCents, isNull);
    expect(s.gainBobCents, isNull);
    expect(s.costBobCents, 315000);
  });

  test('USD y USDT llevan libros separados', () async {
    await book();
    await ledger.addLot(
      asset: 'USDT',
      date: DateTime(2026, 11, 1),
      qtyCents: 5000,
      rateE4: 118000,
    );
    expect((await ledger.summary('USD', null)).bookCents, 32000);
    expect((await ledger.summary('USDT', null)).bookCents, 5000);
    await ledger.sell(
      asset: 'USDT',
      qtyCents: 5000,
      sellRateE4: 119000,
      date: now,
    );
    expect((await ledger.summary('USD', null)).bookCents, 32000);
    expect((await ledger.summary('USDT', null)).bookCents, 0);
  });

  test('una venta consume dos lotes y queda en el historial', () async {
    await book();
    final d = await ledger.sell(
      asset: 'USD',
      qtyCents: 15000,
      sellRateE4: 110000,
      date: now,
    );
    expect(d.gainBobCents, 20000);
    final lots = await ledger.watchLots('USD').first;
    expect(lots.map((l) => l.remainingCents).toList()..sort(), [0, 17000]);
    final hist = await ledger.watchDisposals('USD').first;
    expect(hist.length, 2);
    expect(
      hist.fold<int>(0, (s, h) => s + h.disposal.proceedsBobCents),
      165000,
    );
    // Lo comprado = lo que queda + lo consumido.
    final bought = lots.fold<int>(0, (s, l) => s + l.qtyCents);
    final left = lots.fold<int>(0, (s, l) => s + l.remainingCents);
    final used = hist.fold<int>(0, (s, h) => s + h.disposal.qtyCents);
    expect(left + used, bought);
  });

  test('vender más de lo que hay avisa y no cambia nada', () async {
    await book();
    await expectLater(
      ledger.sell(asset: 'USD', qtyCents: 40000, sellRateE4: 110000, date: now),
      throwsA(isA<FxLedgerException>()),
    );
    expect((await ledger.summary('USD', null)).bookCents, 32000);
    expect(await db.select(db.fxDisposals).get(), isEmpty);
  });

  test('un lote con ventas no se puede eliminar; sin ventas sí', () async {
    await book();
    await ledger.sell(
      asset: 'USD',
      qtyCents: 5000,
      sellRateE4: 110000,
      date: now,
    );
    final lots = await ledger.watchLots('USD').first;
    final first = lots.firstWhere((l) => l.rateE4 == 95000);
    final second = lots.firstWhere((l) => l.rateE4 == 100000);
    await expectLater(
      ledger.deleteLot(first.id),
      throwsA(isA<FxLedgerException>()),
    );
    await ledger.deleteLot(second.id);
    expect((await ledger.watchLots('USD').first).length, 1);
  });

  test('un saldo inicial sin costo conocido se muestra aparte', () async {
    await ledger.addLot(
      asset: 'USD',
      date: DateTime(2026, 1, 1),
      qtyCents: 20000,
      note: 'Saldo inicial',
    );
    await ledger.addLot(
      asset: 'USD',
      date: DateTime(2026, 2, 1),
      qtyCents: 10000,
      rateE4: 100000,
    );
    final s = await ledger.summary('USD', 117500);
    expect(s.bookCents, 30000);
    expect(s.unknownCents, 20000);
    expect(s.costBobCents, 100000);
    expect(s.gainBobCents, 17500);
  });

  test(
    'la diferencia entre libro y cuentas es explícita y no se corrige',
    () async {
      await book();
      expect(
        fxLedgerDifferenceCents(accountsCents: 40000, bookCents: 32000),
        8000,
      );
      expect(
        fxLedgerDifferenceCents(accountsCents: 32000, bookCents: 32000),
        0,
      );
      expect(
        fxLedgerDifferenceCents(accountsCents: 1000, bookCents: 32000),
        -31000,
      );
    },
  );

  test('datos inválidos se rechazan con mensaje', () async {
    await expectLater(
      ledger.addLot(asset: 'USD', date: now, qtyCents: 0),
      throwsA(isA<FxLedgerException>()),
    );
    await expectLater(
      ledger.addLot(asset: 'USD', date: now, qtyCents: 100, rateE4: 0),
      throwsA(isA<FxLedgerException>()),
    );
    await expectLater(
      ledger.addLot(asset: 'EUR', date: now, qtyCents: 100),
      throwsA(isA<FxLedgerException>()),
    );
  });

  group('ligado a transferencias', () {
    Future<int> buy() async {
      final g = await finance.transfer(
        fromId: bs,
        toId: usd,
        amountFrom: 69600,
        amountTo: 10000,
        date: now,
      );
      await ledger.addLot(
        asset: 'USD',
        date: now,
        qtyCents: 10000,
        rateE4: 69600,
        accountId: usd,
        transferGroup: g,
      );
      return g;
    }

    test(
      'borrar la compra sin ventas quita el lote y se puede deshacer',
      () async {
        final g = await buy();
        final bundle = await finance.deleteTransactionSmart(g);
        expect(bundle, isNotNull);
        expect(await db.select(db.fxLots).get(), isEmpty);

        await finance.restoreDeleted(bundle!);
        final lots = await db.select(db.fxLots).get();
        expect(lots.single.qtyCents, 10000);
        expect(lots.single.transferGroup, g);
      },
    );

    test('borrar una compra cuyo lote ya tiene ventas se bloquea', () async {
      final g = await buy();
      await ledger.sell(
        asset: 'USD',
        qtyCents: 2000,
        sellRateE4: 70000,
        date: now,
      );
      await expectLater(
        finance.deleteTransactionSmart(g),
        throwsA(isA<FxLedgerException>()),
      );
      // No se borró nada: las dos patas siguen y el lote también.
      expect(
        (await db.select(db.transactions).get())
            .where((t) => t.transferGroup == g)
            .length,
        2,
      );
      expect(await db.select(db.fxLots).get(), hasLength(1));
    });

    test(
      'borrar una venta devuelve los dólares al lote; deshacer la repite',
      () async {
        await buy();
        final sale = await finance.transfer(
          fromId: usd,
          toId: bs,
          amountFrom: 4000,
          amountTo: 28400,
          date: now,
        );
        await ledger.sell(
          asset: 'USD',
          qtyCents: 4000,
          sellRateE4: 71000,
          date: now,
          transferGroup: sale,
        );
        expect((await ledger.summary('USD', null)).bookCents, 6000);

        final bundle = await finance.deleteTransactionSmart(sale);
        expect((await ledger.summary('USD', null)).bookCents, 10000);
        expect(await db.select(db.fxDisposals).get(), isEmpty);

        await finance.restoreDeleted(bundle!);
        expect((await ledger.summary('USD', null)).bookCents, 6000);
        expect(await db.select(db.fxDisposals).get(), hasLength(1));
      },
    );
  });

  test(
    '«Hoy» agrega la frase de ganancia cambiaria solo con lotes y cambio',
    () async {
      final noRate = await HoyRepository(db).load(now);
      expect(noRate.phrases, isEmpty);

      await book();
      final withLotsNoRate = await HoyRepository(db).load(now);
      expect(withLotsNoRate.phrases, isEmpty);

      final hoy = await HoyRepository(db, fxRateE4: 117500).load(now);
      expect(hoy.phrases.length, 1);
      expect(
        hoy.phrases.single,
        'Tus 320,00 USD te costaron 3.150,00 Bs. '
        'Hoy valen 3.760,00 Bs: +610,00 Bs por el cambio.',
      );
    },
  );
}
