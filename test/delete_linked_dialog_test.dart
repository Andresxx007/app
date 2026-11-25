// 1.10 B6: al borrar en «Movimientos» un gasto dividido, el diálogo avisa de
// los préstamos ligados y borrar el gasto NO borra los préstamos.
import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/split.dart';
import 'package:bitacora/core/notifications/reminder_scheduler.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/dividir/split_repository.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/loan_repository.dart';
import 'package:bitacora/features/finanzas/movimientos_list_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoReminders implements ReminderScheduler {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('sin alarmas');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    await initializeDateFormatting('es_BO');
  });

  late AppDatabase db;
  late int accountId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    accountId = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Caja', currency: 'BOB', type: 'cash'),
        );
    await FinanceRepository(db).addTransaction(
      accountId: accountId,
      kind: 'income',
      amount: 100000,
      date: DateTime.now().subtract(const Duration(days: 5)),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 250)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<int> splitExpense(List<SplitShare> shares, int total) {
    return SplitRepository(
      db,
      FinanceRepository(db),
      LoanRepository(db, _NoReminders()),
    ).saveSplitExpense(
      accountId: accountId,
      plan: SplitPlan(totalCents: total, currency: 'BOB', shares: shares),
      date: DateTime.now().subtract(const Duration(hours: 1)),
    );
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

  /// Desliza la fila hacia la izquierda, como el usuario, y deja que la
  /// consulta de préstamos ligados termine.
  Future<void> swipe(WidgetTester tester, int txId) async {
    await tester.drag(find.byKey(ValueKey('tx-$txId')), const Offset(-700, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
  }

  Future<int> loanCount() async => (await db.select(db.loans).get()).length;

  Future<int> txCount(int id) async => (await (db.select(db.transactions)
            ..where((t) => t.id.equals(id)))
          .get())
      .length;

  testWidgets('el diálogo nombra a las personas y dice que sus préstamos NO se borran',
      (tester) async {
    late int txId;
    await tester.runAsync(() async {
      txId = await splitExpense(const [
        SplitShare(name: 'Yo', cents: 4000, isMe: true),
        SplitShare(name: 'Ana', cents: 3000),
        SplitShare(name: 'Beto', cents: 3000),
      ], 10000);
    });
    await pump(tester);
    expect(await tester.runAsync(loanCount), 2);

    await swipe(tester, txId);
    expect(find.text('Eliminar movimiento'), findsOneWidget);
    expect(find.textContaining('tu parte de una cuenta dividida'), findsOneWidget);
    expect(find.textContaining('(Ana, Beto)'), findsOneWidget);
    expect(find.textContaining('NO se borran: seguirán en Préstamos.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('«Cancelar» deja el gasto y los préstamos como estaban', (tester) async {
    late int txId;
    await tester.runAsync(() async {
      txId = await splitExpense(const [
        SplitShare(name: 'Yo', cents: 5000, isMe: true),
        SplitShare(name: 'Ana', cents: 5000),
      ], 10000);
    });
    await pump(tester);
    await swipe(tester, txId);
    await tester.tap(find.text('Cancelar'));
    await settle(tester);
    expect(await tester.runAsync(() => txCount(txId)), 1);
    expect(await tester.runAsync(loanCount), 1);
    expect(find.byKey(ValueKey('tx-$txId')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('«Eliminar» borra el gasto y el préstamo sigue ahí', (tester) async {
    late int txId;
    await tester.runAsync(() async {
      txId = await splitExpense(const [
        SplitShare(name: 'Yo', cents: 4000, isMe: true),
        SplitShare(name: 'Ana', cents: 3000),
        SplitShare(name: 'Beto', cents: 3000),
      ], 10000);
    });
    await pump(tester);
    await swipe(tester, txId);
    await tester.tap(find.text('Eliminar'));
    await settle(tester);
    await settle(tester);

    expect(await tester.runAsync(() => txCount(txId)), 0,
        reason: 'el gasto se borró');
    final loans = (await tester.runAsync(() => db.select(db.loans).get()))!;
    expect(loans.map((l) => l.person).toList()..sort(), ['Ana', 'Beto'],
        reason: 'los préstamos no se tocan');
    expect(loans.every((l) => l.status == 'open'), isTrue);
    // «Deshacer» sigue disponible.
    expect(find.text('Movimiento eliminado'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('un gasto común no menciona préstamos', (tester) async {
    late int txId;
    await tester.runAsync(() async {
      txId = await FinanceRepository(db).addTransaction(
        accountId: accountId,
        kind: 'expense',
        amount: 2500,
        date: DateTime.now().subtract(const Duration(hours: 2)),
        note: 'Taxi',
      );
    });
    await pump(tester);
    await swipe(tester, txId);
    expect(find.text('Eliminar movimiento'), findsOneWidget);
    expect(find.textContaining('préstamos'), findsNothing);
    expect(find.textContaining('NO se borran'), findsNothing);
    await tester.tap(find.text('Cancelar'));
    await settle(tester);
    await unmount(tester);
  });
}
