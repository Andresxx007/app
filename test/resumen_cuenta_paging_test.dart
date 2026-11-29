// Pendiente de 1.10: la búsqueda de «Resumen» y el detalle de una cuenta ya no
// cargan el historial completo; piden a la base solo lo que coincide.
import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/finanzas/cuenta_detail_screen.dart';
import 'package:bitacora/features/finanzas/data/movement_query.dart';
import 'package:bitacora/features/finanzas/providers.dart';
import 'package:bitacora/features/finanzas/resumen_screen.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
  late int bank;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    bob = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Efectivo', type: 'cash', currency: 'BOB'),
        );
    bank = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Banco Uno', type: 'bank', currency: 'BOB'),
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
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => screen)],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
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

  Future<void> seedMany(int account, int n, {String prefix = 'Mov'}) async {
    final base = DateTime.now().subtract(const Duration(days: 1));
    await db.batch(
      (b) => b.insertAll(db.transactions, [
        for (var i = 0; i < n; i++)
          TransactionsCompanion.insert(
            accountId: account,
            kind: 'expense',
            amount: 1000 + i,
            date: base.subtract(Duration(minutes: i)),
            note: Value('$prefix $i'),
          ),
      ]),
    );
  }

  group('movementPageProvider', () {
    test('devuelve solo lo que coincide, con «hay más» y sin traer todo', () async {
      await seedMany(bob, 120);
      await add(bob, 'expense', 777, DateTime.now(), note: 'Zapatos');
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final all = await container.read(
        movementPageProvider((query: const MovementQuery(), limit: 50)).future,
      );
      expect(all.rows, hasLength(50));
      expect(all.hasMore, isTrue);

      final one = await container.read(
        movementPageProvider(
          (query: const MovementQuery(text: 'zapat'), limit: 50),
        ).future,
      );
      expect(one.rows.map((t) => t.note), ['Zapatos']);
      expect(one.hasMore, isFalse);
    });
  });

  group('Resumen: búsqueda con fechas', () {
    testWidgets('busca en toda la historia, no solo en lo cargado', (tester) async {
      await tester.runAsync(() async {
        await seedMany(bob, 300);
        await add(
          bob,
          'expense',
          4200,
          DateTime.now().subtract(const Duration(days: 400)),
          note: 'Lavadora vieja',
        );
      });
      await pump(tester, const ResumenScreen());
      expect(find.text('Lavadora vieja'), findsNothing);

      await tester.enterText(find.byType(TextField).last, 'lavadora');
      await settle(tester);
      expect(find.text('Lavadora vieja'), findsOneWidget);
      expect(find.text('Mov 0'), findsNothing);
      await unmount(tester);
    });

    testWidgets('sin coincidencias dice que no hay, no «sin movimientos»',
        (tester) async {
      await tester.runAsync(() => seedMany(bob, 5));
      await pump(tester, const ResumenScreen());
      await tester.enterText(find.byType(TextField).last, 'nada de esto');
      await settle(tester);
      expect(find.text('Ningún movimiento con ese filtro.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('con más de 50 resultados ofrece «Ver más»', (tester) async {
      await tester.runAsync(() => seedMany(bob, 120));
      await pump(tester, const ResumenScreen());
      await tester.enterText(find.byType(TextField).last, 'mov');
      await settle(tester);
      final more = find.byKey(const Key('resumen-ver-mas'));
      await tester.ensureVisible(more);
      await tester.pump();
      await tester.tap(more);
      await settle(tester);
      await tester.ensureVisible(more);
      await tester.pump();
      await tester.tap(more);
      await settle(tester);
      expect(more, findsNothing);
      await unmount(tester);
    });

    testWidgets('un movimiento nuevo aparece en el filtro sin recargar',
        (tester) async {
      await tester.runAsync(() => add(bob, 'expense', 100, DateTime.now().subtract(const Duration(hours: 1)), note: 'Pan uno'));
      await pump(tester, const ResumenScreen());
      await tester.enterText(find.byType(TextField).last, 'pan');
      await settle(tester);
      expect(find.text('Pan uno'), findsOneWidget);
      await tester.runAsync(() => add(bob, 'expense', 200, DateTime.now(), note: 'Pan dos'));
      await settle(tester);
      expect(find.text('Pan dos'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('Detalle de cuenta', () {
    testWidgets('muestra 100 y «Ver más» trae el resto; no mezcla otras cuentas',
        (tester) async {
      await tester.runAsync(() async {
        await seedMany(bank, 130, prefix: 'Banco');
        await seedMany(bob, 20, prefix: 'Caja');
      });
      await pump(tester, CuentaDetailScreen(accountId: bank));
      expect(find.text('Banco 0'), findsOneWidget);
      expect(find.text('Caja 0'), findsNothing);
      final more = find.byKey(const Key('cuenta-ver-mas'));
      await tester.ensureVisible(more);
      await tester.pump();
      await tester.tap(more);
      await settle(tester);
      expect(find.byKey(const Key('cuenta-ver-mas')), findsNothing);
      await tester.ensureVisible(find.text('Banco 129'));
      expect(find.text('Banco 129'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('la búsqueda trabaja en la base y solo de esa cuenta',
        (tester) async {
      await tester.runAsync(() async {
        await add(bank, 'expense', 5000, DateTime.now().subtract(const Duration(days: 300)), note: 'Seguro del auto');
        await add(bob, 'expense', 5000, DateTime.now().subtract(const Duration(days: 2)), note: 'Seguro de casa');
        await seedMany(bank, 150, prefix: 'Otro');
      });
      await pump(tester, CuentaDetailScreen(accountId: bank));
      await tester.enterText(find.byType(TextField).first, 'seguro');
      await settle(tester);
      expect(find.text('Seguro del auto'), findsOneWidget);
      expect(find.text('Seguro de casa'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'inexistente');
      await settle(tester);
      expect(find.text('Ningún movimiento con ese filtro.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('cuenta sin movimientos', (tester) async {
      await pump(tester, CuentaDetailScreen(accountId: bank));
      expect(find.text('Sin movimientos aún.'), findsOneWidget);
      await unmount(tester);
    });
  });
}
