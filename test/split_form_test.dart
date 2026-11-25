import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/core/share/text_share.dart';
import 'package:bitacora/core/money/split.dart';
import 'package:bitacora/core/notifications/reminder_scheduler.dart';
import 'package:bitacora/features/dividir/split_repository.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/loan_repository.dart';
import 'package:bitacora/features/finanzas/movimiento_form_screen.dart';
import 'package:bitacora/features/finanzas/providers.dart';
import 'package:bitacora/shared/widgets/amount_field.dart';
import 'package:drift/drift.dart' show OrderingTerm, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

class _NoReminders implements ReminderScheduler {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('sin alarmas');
}

class _Sharer implements TextSharer {
  final shared = <String>[];

  @override
  Future<void> share(String text, {String? subject}) async => shared.add(text);
}

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));
  // Varias bases en memoria en un mismo archivo de pruebas.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late _Sharer sharer;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    sharer = _Sharer();
    final id = await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(name: 'Caja', currency: 'BOB', type: 'cash'),
        );
    await FinanceRepository(db).addTransaction(
      accountId: id,
      kind: 'income',
      amount: 100000,
      date: DateTime(2026, 11, 1),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> openForm(WidgetTester tester, {int? editId}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // La tarjeta compacta de cuenta se desborda con la fuente de prueba (Ahem),
    // que es mucho más ancha que la real; no es lo que se prueba aquí.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          // Como la lista de movimientos real, mantiene escuchados los
          // movimientos mientras el formulario está encima.
          builder: (context, _) => Consumer(
            builder: (context, ref, _) {
              ref.watch(allTransactionsProvider);
              return Scaffold(
                body: TextButton(
                  key: const ValueKey('ir'),
                  onPressed: () => context.push('/nuevo'),
                  child: const Text('ir'),
                ),
              );
            },
          ),
        ),
        GoRoute(
          path: '/nuevo',
          builder: (context, _) => MovimientoFormScreen(editId: editId),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          textSharerProvider.overrideWithValue(sharer),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('ir')));
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final f = find.byKey(ValueKey(key));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('dividir un gasto: guarda mi parte, crea los préstamos y ofrece '
      'compartir el detalle', (tester) async {
    await openForm(tester);
    await tester.enterText(find.byType(AmountField).first, '100');
    await tester.pump();

    await tapKey(tester, 'movimiento-dividir');
    await tester.enterText(find.byKey(const ValueKey('dividir-nombre')), 'Ana');
    await tapKey(tester, 'dividir-agregar');
    await tester.enterText(find.byKey(const ValueKey('dividir-nombre')), 'Luis');
    await tapKey(tester, 'dividir-agregar');
    await tapKey(tester, 'dividir-listo');

    expect(
      find.textContaining('Yo Bs 33,34 · Ana Bs 33,33 · Luis Bs 33,33'),
      findsOneWidget,
    );

    final save = find.text('Guardar gasto');
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await settle(tester);
    await tester.pumpAndSettle();

    // Se ofrece el detalle; no sale nada hasta tocar «Compartir».
    expect(find.text('Detalle para compartir'), findsOneWidget);
    expect(sharer.shared, isEmpty);
    await tapKey(tester, 'cobro-compartir');
    expect(sharer.shared, hasLength(1));
    expect(
      sharer.shared.single,
      contains('Ana y Luis, ¿me pueden transferir lo suyo? Gracias.'),
    );

    final loans = await (db.select(db.loans)
          ..orderBy([(l) => OrderingTerm.asc(l.id)]))
        .get();
    expect(loans.map((l) => l.person), ['Ana', 'Luis']);
    expect(loans.map((l) => l.principal), [3333, 3333]);
    final expense = (await db.select(db.transactions).get())
        .singleWhere((t) => t.kind == 'expense');
    expect(expense.amount, 3334);
    expect(loans.every((l) => l.sourceTransactionId == expense.id), isTrue);
    await unmount(tester);
  });

  testWidgets('si cambias el monto después de dividir, no guarda y avisa',
      (tester) async {
    await openForm(tester);
    await tester.enterText(find.byType(AmountField).first, '100');
    await tester.pump();
    await tapKey(tester, 'movimiento-dividir');
    await tester.enterText(find.byKey(const ValueKey('dividir-nombre')), 'Ana');
    await tapKey(tester, 'dividir-agregar');
    await tapKey(tester, 'dividir-listo');

    await tester.enterText(find.byType(AmountField).first, '120');
    await tester.pump();
    expect(
      find.text('Cambiaste el monto. Toca para dividir otra vez.'),
      findsOneWidget,
    );
    final save = find.text('Guardar gasto');
    await tester.ensureVisible(save);
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Cambiaste el monto después de dividir'),
      findsOneWidget,
    );
    expect(await db.select(db.loans).get(), isEmpty);
    expect(
      (await db.select(db.transactions).get()).where((t) => t.kind == 'expense'),
      isEmpty,
    );
    await unmount(tester);
  });

  testWidgets('sin monto no abre la hoja y lo pide', (tester) async {
    await openForm(tester);
    await tapKey(tester, 'movimiento-dividir');
    expect(find.text('Escribe primero el monto del gasto.'), findsOneWidget);
    expect(find.byKey(const ValueKey('dividir-nombre')), findsNothing);
    await unmount(tester);
  });

  testWidgets('en un ingreso no se ofrece dividir', (tester) async {
    await openForm(tester);
    await tester.tap(find.text('Ingreso'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('movimiento-dividir')), findsNothing);
    await unmount(tester);
  });

  testWidgets('al editar el gasto dividido avisa de los préstamos ligados', (
    tester,
  ) async {
    final account = (await db.select(db.accounts).get()).single.id;
    final txId = await SplitRepository(
      db,
      FinanceRepository(db),
      LoanRepository(db, _NoReminders()),
    ).saveSplitExpense(
      accountId: account,
      plan: SplitPlan(
        totalCents: 10000,
        currency: 'BOB',
        shares: const [
          SplitShare(name: 'Yo', cents: 5000, isMe: true),
          SplitShare(name: 'Ana', cents: 5000),
        ],
      ),
      date: DateTime(2026, 11, 20),
    );
    await openForm(tester, editId: txId);
    expect(find.byKey(const ValueKey('movimiento-ligados')), findsOneWidget);
    expect(find.textContaining('(Ana) está en Préstamos'), findsOneWidget);
    // Editar no ofrece dividir otra vez.
    expect(find.byKey(const ValueKey('movimiento-dividir')), findsNothing);
    await unmount(tester);
  });
}