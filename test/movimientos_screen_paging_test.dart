// 1.10 B2 en pantalla: 100 por página, «Ver más», totales del encabezado y
// filtros de cuenta, tipo, texto y fechas funcionando contra la base.
import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/finanzas/movimientos_list_screen.dart';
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
  late int bob;
  late int usd;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    bob = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Efectivo', type: 'cash', currency: 'BOB'),
        );
    usd = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Dólares', type: 'cash', currency: 'USD'),
        );
  });

  Future<void> add(
    int account,
    String kind,
    int amount,
    DateTime date, {
    String? note,
  }) =>
      db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              accountId: account,
              kind: kind,
              amount: amount,
              date: date,
              note: Value(note),
            ),
          );

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 250)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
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
          home: const MovimientosListScreen(),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
  }

  Future<void> seedMany(int n) async {
    final base = DateTime.now().subtract(const Duration(days: 1));
    final rows = <TransactionsCompanion>[
      for (var i = 0; i < n; i++)
        TransactionsCompanion.insert(
          accountId: i.isEven ? bob : usd,
          kind: i % 5 == 0 ? 'income' : 'expense',
          amount: 1000 + i,
          date: base.subtract(Duration(minutes: i)),
          note: Value('Mov $i'),
        ),
    ];
    await db.batch((b) => b.insertAll(db.transactions, rows));
  }

  testWidgets('250 movimientos: 100 por página y «Ver más» trae el resto',
      (tester) async {
    await tester.runAsync(() => seedMany(250));
    await pumpScreen(tester);

    expect(find.text('250 movimientos'), findsOneWidget);
    expect(find.text('Mov 0'), findsOneWidget);
    final more = find.text('Ver más (150)');
    await tester.scrollUntilVisible(more, 400,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(more);
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Ver más (50)'), 400,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Ver más (50)'));
    await settle(tester);
    expect(find.textContaining('Ver más'), findsNothing);
    await unmount(tester);
  });

  testWidgets('los totales del encabezado son de todo el filtro, no de la página',
      (tester) async {
    await tester.runAsync(() async {
      final d = DateTime.now().subtract(const Duration(hours: 2));
      for (var i = 0; i < 130; i++) {
        await add(bob, 'expense', 1000, d.subtract(Duration(minutes: i))); // 10,00 c/u
      }
      await add(bob, 'income', 500000, d.subtract(const Duration(days: 3)));
    });
    await pumpScreen(tester);
    expect(find.text('131 movimientos'), findsOneWidget);
    // 130 × 10,00 = 1.300,00 aunque la lista solo trae 100 filas.
    expect(find.textContaining('1.300,00'), findsOneWidget);
    expect(find.textContaining('5.000,00'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('filtro por cuenta: cambia lista y totales', (tester) async {
    await tester.runAsync(() async {
      final d = DateTime.now().subtract(const Duration(hours: 1));
      for (var i = 0; i < 6; i++) {
        await add(bob, 'expense', 100, d.subtract(Duration(minutes: i)), note: 'En Bs $i');
      }
      for (var i = 0; i < 4; i++) {
        await add(usd, 'expense', 100, d.subtract(Duration(minutes: i)), note: 'En USD $i');
      }
    });
    await pumpScreen(tester);
    expect(find.text('10 movimientos'), findsOneWidget);

    await tester.tap(find.byType(DropdownButton<int?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dólares').last);
    await settle(tester);
    expect(find.text('4 movimientos'), findsOneWidget);
    expect(find.text('En USD 0'), findsOneWidget);
    expect(find.text('En Bs 0'), findsNothing);
    await unmount(tester);
  });

  testWidgets('filtros de tipo y de texto trabajan en la base', (tester) async {
    await tester.runAsync(() async {
      final d = DateTime.now().subtract(const Duration(hours: 1));
      await add(bob, 'expense', 5000, d, note: 'Supermercado');
      await add(bob, 'expense', 3000, d.subtract(const Duration(minutes: 1)), note: 'Taxi');
      await add(bob, 'income', 90000, d.subtract(const Duration(minutes: 2)), note: 'Sueldo');
    });
    await pumpScreen(tester);
    expect(find.text('3 movimientos'), findsOneWidget);

    await tester.tap(find.text('Ingresos'));
    await settle(tester);
    expect(find.text('1 movimiento'), findsOneWidget);
    expect(find.text('Sueldo'), findsOneWidget);

    await tester.tap(find.text('Todos'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'super');
    await settle(tester);
    expect(find.text('1 movimiento'), findsOneWidget);
    expect(find.text('Supermercado'), findsOneWidget);
    expect(find.text('Taxi'), findsNothing);

    await tester.enterText(find.byType(TextField), '30');
    await settle(tester);
    expect(find.text('Taxi'), findsOneWidget);
    expect(find.text('Supermercado'), findsNothing);
    await unmount(tester);
  });

  testWidgets('filtro «Desde» deja solo lo del mes elegido', (tester) async {
    final now = DateTime.now();
    await tester.runAsync(() async {
      for (var i = 0; i < 3; i++) {
        await add(bob, 'expense', 100, DateTime(now.year, now.month - 1, 15, 12), note: 'Viejo $i');
      }
      for (var i = 0; i < 2; i++) {
        await add(bob, 'expense', 100, DateTime(now.year, now.month, 1, 12), note: 'Nuevo $i');
      }
    });
    await pumpScreen(tester);
    expect(find.text('5 movimientos'), findsOneWidget);

    await tester.tap(find.text('Desde'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp(r'^aceptar$', caseSensitive: false)));
    await tester.pump();
    await settle(tester);
    expect(find.text('2 movimientos'), findsOneWidget);
    expect(find.text('Nuevo 0'), findsOneWidget);
    expect(find.text('Viejo 0'), findsNothing);
    await unmount(tester);
  });

  testWidgets('un movimiento nuevo aparece sin recargar la pantalla',
      (tester) async {
    await tester.runAsync(() => add(bob, 'expense', 100, DateTime.now().subtract(const Duration(hours: 1)), note: 'Primero'));
    await pumpScreen(tester);
    expect(find.text('1 movimiento'), findsOneWidget);
    await tester.runAsync(() => add(bob, 'expense', 200, DateTime.now(), note: 'Segundo'));
    await settle(tester);
    expect(find.text('2 movimientos'), findsOneWidget);
    expect(find.text('Segundo'), findsOneWidget);
    await unmount(tester);
  });
}
