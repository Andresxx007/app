import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/hoy/cierre_screen.dart';
import 'package:bitacora/features/hoy/close_day_settings.dart';
import 'package:bitacora/features/hoy/hoy_banners.dart';
import 'package:bitacora/features/hoy/hoy_providers.dart';
import 'package:bitacora/features/hoy/hoy_repository.dart';
import 'package:bitacora/features/hoy/money_reminder_service.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  group('ajustes del cierre', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('apagado de fábrica; se pregunta recién al tercer día de uso', () async {
      expect((await CloseDaySettings.load()).enabled, isFalse);
      await CloseDaySettings.recordUsage(DateTime(2026, 11, 20, 8));
      await CloseDaySettings.recordUsage(DateTime(2026, 11, 20, 22));
      await CloseDaySettings.recordUsage(DateTime(2026, 11, 21, 9));
      var s = await CloseDaySettings.load();
      expect(s.usageDays, 2);
      expect(s.shouldAsk, isFalse);
      await CloseDaySettings.recordUsage(DateTime(2026, 11, 23, 9));
      s = await CloseDaySettings.load();
      expect(s.shouldAsk, isTrue);
      expect(s.hour, 20);
      expect(s.minute, 30);
    });

    test('«No, gracias» no vuelve a preguntar; se puede activar luego', () async {
      SharedPreferences.setMockInitialValues({'usage_days_count': 5});
      await CloseDaySettings.decline();
      var s = await CloseDaySettings.load();
      expect(s.shouldAsk, isFalse);
      expect(s.enabled, isFalse);
      await CloseDaySettings.enable(hour: 21, minute: 15);
      s = await CloseDaySettings.load();
      expect(s.enabled, isTrue);
      expect(s.hour, 21);
      await CloseDaySettings.disable();
      s = await CloseDaySettings.load();
      expect(s.enabled, isFalse);
      expect(s.shouldAsk, isFalse);
    });
  });

  test('texto de movimientos', () {
    expect(closeDayMovementsLabel(0), 'Hoy no anotaste movimientos.');
    expect(closeDayMovementsLabel(1), 'Anotaste 1 movimiento.');
    expect(closeDayMovementsLabel(4), 'Anotaste 4 movimientos.');
  });

  group('pantallas', () {
    late AppDatabase db;
    late int cash;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      cash = await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              name: 'Efectivo',
              currency: 'BOB',
              type: 'cash',
              initialBalance: const Value(500000),
            ),
          );
    });

    tearDown(() => db.close());

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await tester.pump();
      }
    }

    /// Desmonta y deja correr los temporizadores de drift antes de terminar.
    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    }

    Future<void> pump(
      WidgetTester tester,
      Widget screen, {
      List<Override> overrides = const [],
    }) async {
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => screen),
          GoRoute(
            path: '/movimientos/nuevo',
            builder: (_, _) => const Scaffold(body: Text('NUEVO')),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db), ...overrides],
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

    test('totales del día: gastado, cobrado y una transferencia cuenta una vez',
        () async {
      final now = DateTime(2026, 11, 25, 19);
      Future<void> tx(String kind, int cents, DateTime at) => db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              accountId: cash,
              kind: kind,
              amount: cents,
              date: at.toUtc(),
            ),
          );
      await tx('expense', 5000, DateTime(2026, 11, 25, 9));
      await tx('expense', 2500, DateTime(2026, 11, 25, 13));
      await tx('income', 20000, DateTime(2026, 11, 25, 15));
      await tx('transfer_out', 1000, DateTime(2026, 11, 25, 16));
      await tx('transfer_in', 1000, DateTime(2026, 11, 25, 16));
      await tx('expense', 9900, DateTime(2026, 11, 24, 23));
      final t = await HoyRepository(db).dayTotals(now);
      expect(t.spent, {'BOB': 7500});
      expect(t.collected, {'BOB': 20000});
      expect(t.movements, 4);
    });

    testWidgets('cierre: lo de hoy, lo que vence mañana y botón si no hay nada',
        (tester) async {
      final now = DateTime.now();
      await tester.runAsync(() async {
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                accountId: cash,
                kind: 'expense',
                amount: 5000,
                date: DateTime(now.year, now.month, now.day, 0, 1).toUtc(),
              ),
            );
        await db.into(db.loans).insert(
              LoansCompanion.insert(
                person: 'Carlos',
                direction: 'lent',
                currency: 'BOB',
                principal: 30000,
                startDate: DateTime(now.year, now.month, now.day - 10).toUtc(),
                dueDate: Value(DateTime(now.year, now.month, now.day + 1, 12).toUtc()),
              ),
            );
      });
      await pump(tester, const CierreScreen());
      expect(find.text('Lo de hoy'), findsOneWidget);
      expect(find.textContaining('50,00'), findsOneWidget);
      expect(find.text('Anotaste 1 movimiento.'), findsOneWidget);
      expect(find.text('Para mañana'), findsOneWidget);
      expect(find.textContaining('Carlos te debe'), findsOneWidget);
      expect(find.text('Vence mañana'), findsOneWidget);
      expect(find.text('Anotar un movimiento'), findsNothing);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('cierre sin movimientos ofrece anotar uno', (tester) async {
      await pump(tester, const CierreScreen());
      expect(find.text('Hoy no anotaste movimientos.'), findsOneWidget);
      expect(find.text('Mañana no vence nada.'), findsOneWidget);
      expect(find.text('Anotar un movimiento'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('«Hoy» pregunta una vez; «No, gracias» la quita para siempre',
        (tester) async {
      SharedPreferences.setMockInitialValues({'usage_days_count': 3});
      await pump(
        tester,
        const Scaffold(body: Column(children: [CloseDayAskCard()])),
      );
      expect(find.text('¿Quieres un aviso para cerrar el día?'), findsOneWidget);
      expect(find.text('A las 20:30'), findsOneWidget);
      await tester.tap(find.text('No, gracias'));
      await settle(tester);
      expect(find.text('¿Quieres un aviso para cerrar el día?'), findsNothing);
      final s = await tester.runAsync(CloseDaySettings.load);
      expect(s!.asked, isTrue);
      expect(s.enabled, isFalse);
      await unmount(tester);
    });

    testWidgets('«Activar» enciende el aviso a las 20:30 y replanifica',
        (tester) async {
      SharedPreferences.setMockInitialValues({'usage_days_count': 4});
      final sync = _CountingSync(db);
      await pump(
        tester,
        const Scaffold(body: Column(children: [CloseDayAskCard()])),
        overrides: [moneyReminderSyncProvider.overrideWithValue(sync)],
      );
      await tester.tap(find.text('Activar'));
      await settle(tester);
      expect(find.text('¿Quieres un aviso para cerrar el día?'), findsNothing);
      final s = await tester.runAsync(CloseDaySettings.load);
      expect(s!.enabled, isTrue);
      expect(s.hour, 20);
      expect(s.minute, 30);
      expect(sync.runs, 1);
      await unmount(tester);
    });
  });
}

class _CountingSync extends MoneyReminderSync {
  _CountingSync(AppDatabase db) : super(db, MoneyReminderService(db, null));

  int runs = 0;

  @override
  Future<void> run() async => runs++;
}
