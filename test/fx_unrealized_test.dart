// 1.10 B3: «Ganancia por el cambio del dólar (no realizada)» en el patrimonio.
// Tres casos hechos a mano y la pantalla.
import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/fx_service.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/dolares/fx_ledger_repository.dart';
import 'package:bitacora/features/dolares/fx_unrealized.dart';
import 'package:bitacora/features/finanzas/inversiones_screen.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    await initializeDateFormatting('es_BO');
  });

  late AppDatabase db;
  late FxLedgerRepository ledger;
  final day = DateTime(2026, 11, 1);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    ledger = FxLedgerRepository(db);
  });

  Future<FxUnrealized?> compute({int? rateE4, DateTime? at, int? accounts}) async {
    final summaries = [
      for (final a in FxLedgerRepository.assets) await ledger.summary(a, rateE4),
    ];
    final book = summaries.fold<int>(0, (s, x) => s + x.bookCents);
    return fxUnrealizedFrom(
      summaries,
      rateE4: rateE4,
      rateDate: at,
      accountsCents: accounts ?? book,
    );
  }

  group('tres casos hechos a mano', () {
    test('1. dos compras a distinto cambio, el dólar subió: +24,00 Bs', () async {
      // 100 USD a 6,96 = 696,00 Bs; 200 USD a 6,90 = 1.380,00 Bs.
      // Costo 2.076,00. Hoy a 7,00: 300 x 7 = 2.100,00. Ganancia 24,00.
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 10000, rateE4: 69600);
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 20000, rateE4: 69000);
      final u = (await compute(rateE4: 70000))!;
      expect(u.gainBobCents, 2400);
      expect(fxUnrealizedLabel(u),
          'Ganancia por el cambio del dólar (no realizada): +24,00 Bs');
    });

    test('2. el dólar bajó: -150,00 Bs', () async {
      // 50 USD a 12,00 = 600,00 Bs. Hoy a 9,00: 450,00. Pérdida de 150,00.
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 5000, rateE4: 120000);
      final u = (await compute(rateE4: 90000))!;
      expect(u.gainBobCents, -15000);
      expect(fxUnrealizedLabel(u),
          'Ganancia por el cambio del dólar (no realizada): -150,00 Bs');
    });

    test('3. después de vender 150 USD por FIFO: -5,00 Bs', () async {
      // 100 USD a 6,90 y 100 USD a 7,10. Se venden 150: sale todo el primero
      // y 50 del segundo. Quedan 50 USD a 7,10 = 355,00 Bs. Hoy a 7,00: 350,00.
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 10000, rateE4: 69000);
      await ledger.addLot(
        asset: 'USD',
        date: day.add(const Duration(days: 1)),
        qtyCents: 10000,
        rateE4: 71000,
      );
      await ledger.sell(
        asset: 'USD',
        qtyCents: 15000,
        sellRateE4: 70000,
        date: day.add(const Duration(days: 2)),
      );
      final u = (await compute(rateE4: 70000))!;
      expect(u.gainBobCents, -500);
      expect(fxUnrealizedLabel(u),
          'Ganancia por el cambio del dólar (no realizada): -5,00 Bs');
    });
  });

  group('cuándo no se muestra', () {
    test('sin tipo de cambio guardado no inventa ganancia', () async {
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 10000, rateE4: 69600);
      expect(await compute(rateE4: null), isNull);
    });

    test('sin lotes en el libro no hay ganancia', () async {
      expect(await compute(rateE4: 69600), isNull);
    });

    test('lotes sin costo conocido no entran', () async {
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 10000);
      expect(await compute(rateE4: 69600), isNull);
    });

    test('suma dólares y USDT, y los lotes sin costo no cuentan', () async {
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 10000, rateE4: 69000); // +10,00
      await ledger.addLot(asset: 'USDT', date: day, qtyCents: 10000, rateE4: 71000); // -10,00 → 0
      await ledger.addLot(asset: 'USDT', date: day, qtyCents: 5000, rateE4: 68000); // +10,00
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 99999); // sin costo
      final u = (await compute(rateE4: 70000))!;
      expect(u.gainBobCents, 1000);
    });
  });

  test('el detalle separa lo que tienes de lo que subió por el dólar', () async {
    final u = FxUnrealized(
      gainBobCents: 2400,
      rateE4: 69600,
      rateDate: DateTime(2026, 11, 23, 15),
      bookCents: 10000,
      accountsCents: 10000,
    );
    final text = fxUnrealizedDetail(u, netWorthBobCents: 1000000); // 10.000,00
    expect(text, contains('Con el cambio de Bs 6,96 del 23 nov 2026.'));
    expect(text, contains('Sin esa ganancia, tu patrimonio sería 9.976,00 Bs.'));
    final neg = fxUnrealizedDetail(
      FxUnrealized(
        gainBobCents: -15000,
        rateE4: 90000,
        bookCents: 5000,
        accountsCents: 5000,
      ),
      netWorthBobCents: 100000,
    );
    expect(neg, contains('sería 1.150,00 Bs.'));
    expect(neg, isNot(contains(' del ')));
  });

  group('cobertura del libro', () {
    test('cubre justo las cuentas: se puede hablar del patrimonio', () async {
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 30000, rateE4: 69000);
      final u = (await compute(rateE4: 70000, accounts: 30000))!;
      expect(u.coversAccounts, isTrue);
    });

    test('cubre solo una parte: dice cuánto cubre', () async {
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 30000, rateE4: 69000);
      final u = (await compute(rateE4: 70000, accounts: 50000))!;
      expect(u.coversAccounts, isFalse);
      expect(fxCoverageNote(u),
          'Tu libro de dólares cubre 300,00 USD de 500,00 USD');
    });

    test('el libro tiene más que las cuentas: también se avisa', () async {
      await ledger.addLot(asset: 'USD', date: day, qtyCents: 30000, rateE4: 69000);
      final u = (await compute(rateE4: 70000, accounts: 10000))!;
      expect(u.coversAccounts, isFalse);
      expect(fxCoverageNote(u),
          'Tu libro de dólares tiene 300,00 USD y tus cuentas 100,00 USD');
    });
  });

  group('en la tarjeta de patrimonio', () {
    Future<void> seedBase({
      bool rate = true,
      bool lots = true,
      int usdAccount = 30000,
    }) async {
      if (usdAccount > 0) {
        await db.into(db.accounts).insert(
              AccountsCompanion.insert(
                name: 'Dólares',
                type: 'cash',
                currency: 'USD',
                initialBalance: Value(usdAccount),
              ),
            );
      }
      await db.into(db.investments).insert(
            InvestmentsCompanion.insert(
              name: 'Plazo fijo',
              kind: 'simple',
              currency: 'BOB',
              amountInvested: 100000,
              currentValue: 100000,
              startDate: day,
              valueUpdatedAt: day,
            ),
          );
      if (rate) {
        await FxService(db).setRate(
          kind: 'official',
          bobPerUsdE4: 70000,
          at: DateTime(2026, 11, 23, 12),
        );
      }
      if (lots) {
        await ledger.addLot(asset: 'USD', date: day, qtyCents: 10000, rateE4: 69000);
        await ledger.addLot(asset: 'USD', date: day, qtyCents: 10000, rateE4: 71000);
        await ledger.addLot(asset: 'USD', date: day, qtyCents: 10000, rateE4: 69600);
      }
    }

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: appLocale,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: const InversionesScreen(),
          ),
        ),
      );
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 500)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    }

    testWidgets('con libro y cambio guardado muestra la ganancia y la fecha',
        (tester) async {
      await tester.runAsync(seedBase);
      await pump(tester);
      // Costo 690 + 710 + 696 = 2.096,00; hoy 300 x 7 = 2.100,00 → +4,00.
      expect(
        find.text('Ganancia por el cambio del dólar (no realizada): +4,00 Bs'),
        findsOneWidget,
      );
      expect(find.textContaining('del 23 nov 2026'), findsOneWidget);
      expect(find.textContaining('Sin esa ganancia, tu patrimonio sería'),
          findsOneWidget);
      await unmount(tester);
    });

    testWidgets('el libro cubre solo una parte: ni ganancia ni frase de patrimonio',
        (tester) async {
      await tester.runAsync(() => seedBase(usdAccount: 50000));
      await pump(tester);
      expect(
        find.text('Tu libro de dólares cubre 300,00 USD de 500,00 USD'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('nw-fx-gain')), findsNothing);
      expect(find.textContaining('Ganancia por el cambio del dólar'), findsNothing);
      expect(find.textContaining('Sin esa ganancia'), findsNothing);
      await unmount(tester);
    });

    testWidgets('dólares en el libro pero ninguna cuenta en dólares: avisa',
        (tester) async {
      await tester.runAsync(() => seedBase(usdAccount: 0));
      await pump(tester);
      expect(
        find.text('Tu libro de dólares tiene 300,00 USD y tus cuentas 0,00 USD'),
        findsOneWidget,
      );
      expect(find.textContaining('Sin esa ganancia'), findsNothing);
      await unmount(tester);
    });

    testWidgets('sin tipo de cambio no aparece', (tester) async {
      await tester.runAsync(() => seedBase(rate: false));
      await pump(tester);
      expect(find.byKey(const ValueKey('nw-fx-gain')), findsNothing);
      expect(find.text('Patrimonio neto'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('sin lotes en el libro no aparece', (tester) async {
      await tester.runAsync(() => seedBase(lots: false));
      await pump(tester);
      expect(find.byKey(const ValueKey('nw-fx-gain')), findsNothing);
      expect(find.text('Patrimonio neto'), findsOneWidget);
      await unmount(tester);
    });
  });
}
