import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/dolares/dolares_screen.dart';
import 'package:bitacora/features/dolares/fx_ledger_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_BO');
    SharedPreferences.setMockInitialValues({});
  });

  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));

  Future<void> pump(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: buildTheme(brightness),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: const DolaresScreen(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
    await db.close();
  }

  testWidgets('libro vacío: explica y ofrece agregar una compra', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Tu libro de dólares está vacío'), findsOneWidget);
    expect(find.text('Agregar una compra'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('con lotes y cambio: frase, ganancia y diferencia con cuentas', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final acc = await db
          .into(db.accounts)
          .insert(
            AccountsCompanion.insert(
              name: 'Dólares',
              currency: 'USD',
              type: 'cash',
              initialBalance: const Value(40000),
            ),
          );
      expect(acc, greaterThan(0));
      final ledger = FxLedgerRepository(db);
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
      await db
          .into(db.exchangeRates)
          .insert(
            ExchangeRatesCompanion.insert(
              bobPerUsdE4: 117500,
              date: DateTime(2026, 11, 23).toUtc(),
            ),
          );
    });
    await pump(tester, brightness: Brightness.dark);

    expect(find.byKey(const ValueKey('fx-book')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('fx-book'))).data,
      contains('320,00'),
    );
    String plain(String? s) => (s ?? '').replaceAll('\u00a0', ' ');
    expect(
      plain(tester.widget<Text>(find.byKey(const ValueKey('fx-phrase'))).data),
      'Tus 320,00 USD te costaron 3.150,00 Bs. '
      'Hoy valen 3.760,00 Bs: +610,00 Bs por el cambio.',
    );
    expect(
      plain(tester.widget<Text>(find.byKey(const ValueKey('fx-gain'))).data),
      'Ganancia por el cambio: +610,00 Bs',
    );
    // Cuentas: 400 USD; libro: 320 USD → diferencia visible de 80 USD.
    final diff = tester.widget<Text>(find.byKey(const ValueKey('fx-diff')));
    expect((diff.data ?? '').replaceAll('\u00a0', ' '), contains('80,00 USD'));
    expect(find.text('Saldo inicial sin costo conocido'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });
}
