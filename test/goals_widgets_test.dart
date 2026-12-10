import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/finanzas/compras_screen.dart';
import 'package:bitacora/features/finanzas/data/budget_purchase_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  Future<void> run(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = BudgetPurchaseRepository(db);
    await tester.runAsync(() async {
      final id = await repo.createPurchase(
        name: 'Moto',
        currency: 'BOB',
        targetPrice: 100000,
      );
      await repo.addSavings(
        purchaseId: id,
        amount: 10000,
        date: DateTime.now().subtract(const Duration(days: 3)),
      );
      await repo.createPurchase(
        name: 'Laptop',
        currency: 'USD',
        targetPrice: 50000,
      );
      // Un chanchito no debe aparecer en Compras.
      await repo.createPiggy(name: 'Emergencia', targetCents: 500000);
    });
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
          home: const ComprasScreen(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('Moto'), findsOneWidget);
    expect(find.text('Laptop'), findsOneWidget);
    expect(find.text('Emergencia'), findsNothing);
    expect(find.byKey(const ValueKey('goal-phrase')), findsOneWidget);
    expect(find.text('Ya la compré'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('goal-reserve')), findsNothing);
    expect(find.byKey(const ValueKey('piggy-reserve')), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
    await db.close();
  }

  testWidgets('Compras claro, letra al 160 %', (tester) => run(tester));

  testWidgets(
    'Compras oscuro, letra al 160 %',
    (tester) => run(tester, brightness: Brightness.dark),
  );
}
