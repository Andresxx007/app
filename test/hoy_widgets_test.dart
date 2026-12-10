import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/recurrence.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/finanzas/data/budget_purchase_repository.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/recurring_repository.dart';
import 'package:bitacora/features/finanzas/recurrentes/recurrente_form_screen.dart';
import 'package:bitacora/features/finanzas/recurrentes/recurrentes_screen.dart';
import 'package:bitacora/features/cuenta/module_settings.dart';
import 'package:bitacora/features/hoy/hoy_card.dart';
import 'package:bitacora/features/hoy/hoy_screen.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abre las pantallas nuevas de la 1.5a de verdad (base en memoria) y comprueba
/// que se dibujan, con letra grande y sin desbordes.
void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  late AppDatabase db;
  late int cash;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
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

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget screen, {
    double textScale = 1.0,
    Brightness brightness = Brightness.light,
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => screen),
        GoRoute(path: '/hoy', builder: (_, _) => const Scaffold(body: Text('HOY'))),
        GoRoute(
          path: '/recurrentes/nuevo',
          builder: (_, _) => const Scaffold(body: Text('NUEVO')),
        ),
        GoRoute(
          path: '/recurrentes/:id',
          builder: (_, _) => const Scaffold(body: Text('EDITAR')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          libretaModuleEnabledProvider.overrideWith((ref) async => true),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildTheme(brightness),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    // Los streams de drift necesitan correr fuera del reloj falso.
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Desmonta y deja correr los temporizadores de drift antes de terminar.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> scrollToSave(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('Guardar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Guardar'));
    await tester.pumpAndSettle();
  }

  Future<int> dueToday({String title = 'Internet', String kind = 'expense'}) {
    final repo = RecurringRepository(db, FinanceRepository(db));
    final today = DateTime.now();
    return repo.create(
      title: title,
      kind: kind,
      accountId: cash,
      categoryId: null,
      amount: 18000,
      frequency: RecurrenceFrequency.monthly,
      dayOfMonth: today.day,
      weekday: null,
      today: DateTime(today.year, today.month, today.day - 3),
      endDate: null,
      remind: true,
    );
  }

  testWidgets('Recurrentes vacío: explica y ofrece agregar el primero', (tester) async {
    await pumpScreen(tester, const RecurrentesScreen());
    expect(find.text('Aún no tienes pagos recurrentes'), findsOneWidget);
    expect(find.text('Agregar el primero'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Recurrentes con uno pendiente: lo muestra y deja responder', (tester) async {
    await tester.runAsync(() => dueToday());
    await pumpScreen(tester, const RecurrentesScreen(), textScale: 1.3);
    expect(find.text('Esperan tu respuesta'), findsOneWidget);
    expect(find.text('Internet'), findsOneWidget);
    expect(find.text('Ya pagué'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('«Ya pagué» → «Sí, registrar»: crea el movimiento y adelanta la regla',
      (tester) async {
    final id = (await tester.runAsync(() => dueToday()))!;
    await pumpScreen(tester, const RecurrentesScreen());
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    expect(find.text('Sí, registrar'), findsOneWidget);
    await tester.tap(find.text('Sí, registrar'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    final txs = (await tester.runAsync(() => db.select(db.transactions).get()))!;
    expect(txs, hasLength(1));
    expect(txs.single.amount, 18000);
    expect(txs.single.kind, 'expense');
    expect(txs.single.accountId, cash);
    final rule = (await tester.runAsync(
      () => (db.select(db.recurringRules)..where((r) => r.id.equals(id))).getSingle(),
    ))!;
    expect(
      rule.nextDue.toLocal().isAfter(DateTime.now()),
      isTrue,
      reason: 'la regla debe quedar con un vencimiento futuro',
    );
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('La hoja muestra la fecha del movimiento (hoy) y deja cambiarla',
      (tester) async {
    await tester.runAsync(() => dueToday());
    await pumpScreen(tester, const RecurrentesScreen());
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    expect(find.text('Fecha del movimiento: hoy'), findsOneWidget);
    expect(find.text('Cambiar fecha'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Sí, registrar'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    await unmount(tester);
  });

  testWidgets('Elegir otro día guarda el movimiento con esa fecha', (tester) async {
    final now = DateTime.now();
    // Hace falta un día del mes actual que no sea hoy. Si es día 1, no hay.
    if (now.day == 1) return;
    // Día 1: si hoy es el 2, la etiqueta es «ayer», no «1 de…».
    const targetDay = 1;
    final isYesterday = now.day - targetDay == 1;
    await tester.runAsync(() => dueToday());
    await pumpScreen(tester, const RecurrentesScreen());
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cambiar fecha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('$targetDay').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp(r'^aceptar$', caseSensitive: false)));
    await tester.pumpAndSettle();
    if (isYesterday) {
      expect(find.textContaining('Fecha del movimiento: ayer'), findsOneWidget);
    } else {
      expect(
        find.textContaining('Fecha del movimiento: $targetDay de'),
        findsOneWidget,
      );
    }

    await tester.tap(find.text('Sí, registrar'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    final txs = (await tester.runAsync(() => db.select(db.transactions).get()))!;
    expect(txs, hasLength(1));
    final d = txs.single.date.toLocal();
    expect(
      [d.year, d.month, d.day, d.hour],
      [now.year, now.month, targetDay, 12],
    );
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Presupuesto en «Hoy» aclara qué no incluye', (tester) async {
    await tester.runAsync(() async {
      final cat = await db
          .into(db.categories)
          .insert(CategoriesCompanion.insert(name: 'Comida', kind: 'expense'));
      await db.into(db.budgets).insert(
            BudgetsCompanion.insert(
              categoryId: cat,
              month: BudgetPurchaseRepository.monthKey(DateTime.now()),
              currency: 'BOB',
              limitAmount: 100000,
            ),
          );
    });
    await pumpScreen(tester, const HoyScreen());
    expect(find.textContaining('Presupuesto de'), findsOneWidget);
    expect(
      find.text('No incluye gastos de categorías sin presupuesto.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Formulario: «Dos veces al mes» se guarda sin pedir día', (tester) async {
    await pumpScreen(tester, const RecurrenteFormScreen(), textScale: 1.3);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Sueldo');
    await tester.enterText(fields.at(1), '3000');
    final chip = find.text('Dos veces al mes (día 15 y último)');
    await tester.scrollUntilVisible(
      chip,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('Día del mes'), findsNothing);
    expect(find.text('Día de la semana'), findsNothing);
    await scrollToSave(tester);
    await tester.tap(find.text('Guardar'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    final rules = (await tester.runAsync(() => db.select(db.recurringRules).get()))!;
    expect(rules, hasLength(1));
    expect(rules.single.frequency, 'semimonthly');
    expect(rules.single.dayOfMonth, isNull);
    expect(rules.single.weekday, isNull);
    expect(rules.single.amount, 300000);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('«Omitir» no registra ningún movimiento', (tester) async {
    await tester.runAsync(() => dueToday());
    await pumpScreen(tester, const RecurrentesScreen());
    await tester.tap(find.text('Ya pagué'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Omitir este mes'));
    await tester.tap(find.text('Omitir este mes'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    final txs = (await tester.runAsync(() => db.select(db.transactions).get()))!;
    expect(txs, isEmpty);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Hoy vacío: solo el mensaje, sin secciones', (tester) async {
    await pumpScreen(tester, const HoyScreen());
    expect(find.text('Día tranquilo'), findsOneWidget);
    expect(
      find.textContaining('No tienes nada pendiente para hoy'),
      findsOneWidget,
    );
    expect(find.text('Agenda'), findsNothing);
    expect(find.text('Dinero que vence'), findsNothing);
    expect(find.text('Presupuesto de noviembre'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Hoy con un pago vencido: sección «Dinero que vence» y botón', (tester) async {
    await tester.runAsync(() => dueToday(title: 'Alquiler'));
    await pumpScreen(tester, const HoyScreen(), textScale: 1.3);
    expect(find.text('Dinero que vence'), findsOneWidget);
    expect(find.textContaining('Alquiler'), findsOneWidget);
    expect(find.text('Ya pagué'), findsOneWidget);
    expect(find.text('Agenda'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Hoy en modo oscuro y letra grande no desborda', (tester) async {
    await tester.runAsync(() => dueToday(title: 'Sueldo', kind: 'income'));
    await pumpScreen(
      tester,
      const HoyScreen(),
      textScale: 1.6,
      brightness: Brightness.dark,
    );
    expect(find.text('Ya cobré'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Tarjeta Hoy: vacía y con un pago esperando', (tester) async {
    await pumpScreen(tester, const Scaffold(body: HoyCard()));
    expect(find.text('Día tranquilo. Nada pendiente.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Tarjeta Hoy cuenta los pagos que esperan respuesta', (tester) async {
    await tester.runAsync(() => dueToday());
    await pumpScreen(tester, const Scaffold(body: HoyCard()), textScale: 1.3);
    expect(find.text('1 pago espera tu respuesta'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Formulario: pide nombre y monto antes de guardar', (tester) async {
    await pumpScreen(tester, const RecurrenteFormScreen());
    await scrollToSave(tester);
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(find.text('Escribe un nombre. Por ejemplo: Internet.'), findsOneWidget);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Internet');
    await scrollToSave(tester);
    await tester.tap(find.text('Guardar'));
    await tester.pump();
    expect(find.text('El monto debe ser mayor a cero.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Formulario: guarda una regla mensual y queda en la base', (tester) async {
    await pumpScreen(tester, const RecurrenteFormScreen(), textScale: 1.3);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Internet');
    await tester.enterText(fields.at(1), '180');
    await scrollToSave(tester);
    await tester.tap(find.text('Guardar'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    final rules = await tester.runAsync(() => db.select(db.recurringRules).get());
    expect(rules, hasLength(1));
    expect(rules!.single.title, 'Internet');
    expect(rules.single.amount, 18000);
    expect(rules.single.frequency, 'monthly');
    expect(rules.single.accountId, cash);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  tearDown(() async {
    await db.close();
  });
}

