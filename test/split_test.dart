import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/split.dart';
import 'package:bitacora/core/notifications/reminder_scheduler.dart';
import 'package:bitacora/features/dividir/split_repository.dart';
import 'package:bitacora/features/dividir/split_sheet.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/loan_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class _NoReminders implements ReminderScheduler {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Los préstamos divididos no llevan fecha ni alarma.');
}

SplitPlan plan(int total, List<int> parts, {List<String>? names}) {
  final who = names ?? ['Ana', 'Luis', 'Eva', 'Raúl', 'Sara', 'Tito', 'Lía'];
  return SplitPlan(
    totalCents: total,
    currency: 'BOB',
    shares: [
      SplitShare(name: 'Yo', cents: parts.first, isMe: true),
      for (var i = 1; i < parts.length; i++)
        SplitShare(name: who[i - 1], cents: parts[i]),
    ],
  );
}

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  group('reparto igual', () {
    test('100 entre 3 → 33,34 / 33,33 / 33,33 (el centavo sobrante es mío)', () {
      expect(splitEqual(10000, 3), [3334, 3333, 3333]);
    });

    test('0,01 entre 3 → 1 / 0 / 0 (el centavo no se pierde)', () {
      expect(splitEqual(1, 3), [1, 0, 0]);
    });

    test('1.000 entre 7 → los 5 centavos sobrantes van a los primeros', () {
      final parts = splitEqual(100000, 7);
      expect(parts, [14286, 14286, 14286, 14286, 14286, 14285, 14285]);
      expect(parts.reduce((a, b) => a + b), 100000);
    });

    test('la suma siempre es el total y nadie difiere en más de 1 centavo', () {
      for (var total = 1; total <= 400; total++) {
        for (var people = 1; people <= 12; people++) {
          final parts = splitEqual(total, people);
          expect(parts.fold<int>(0, (s, p) => s + p), total,
              reason: '$total entre $people');
          final max = parts.reduce((a, b) => a > b ? a : b);
          final min = parts.reduce((a, b) => a < b ? a : b);
          expect(max - min <= 1, isTrue, reason: '$total entre $people');
          expect(parts.first, max, reason: 'el primero se queda el sobrante');
        }
      }
    });

    test('una sola persona se queda con todo', () {
      expect(splitEqual(12345, 1), [12345]);
    });
  });

  group('validación por montos', () {
    test('suma exacta: válido', () {
      expect(validateSplit(totalCents: 10000, parts: [5000, 3000, 2000]), isNull);
    });

    test('no suma: se rechaza y dice cuánto falta o sobra', () {
      expect(
        validateSplit(totalCents: 10000, parts: [5000, 3000, 1999]),
        'Faltan 0,01 para llegar al total.',
      );
      expect(
        validateSplit(totalCents: 10000, parts: [5000, 3000, 2500]),
        'Te pasas por 5,00 del total.',
      );
    });

    test('mi parte en cero, montos negativos o nadie más: se rechaza', () {
      expect(validateSplit(totalCents: 100, parts: [0, 100]), isNotNull);
      expect(validateSplit(totalCents: 100, parts: [150, -50]), isNotNull);
      expect(validateSplit(totalCents: 100, parts: [100]), isNotNull);
    });

    test('SplitPlan no se puede crear con un reparto que no suma', () {
      expect(() => plan(10000, [5000, 3000, 1000]), throwsArgumentError);
    });

    test('quien queda en cero no genera deuda', () {
      final p = plan(1, [1, 0, 0]);
      expect(p.owing, isEmpty);
      expect(p.mine.cents, 1);
    });
  });

  group('mensaje', () {
    test('lista a cada uno y pide la transferencia a quienes deben', () {
      final p = plan(10000, [3334, 3333, 3333], names: ['Ana', 'Luis']);
      expect(
        splitMessage(concept: 'Cena', plan: p),
        'Dividimos «Cena» (Bs 100,00) entre 3:\n'
        '• Yo: Bs 33,34\n'
        '• Ana: Bs 33,33\n'
        '• Luis: Bs 33,33\n'
        'Ana y Luis, ¿me pueden transferir lo suyo? Gracias.',
      );
    });

    test('sin concepto y con una sola persona', () {
      final p = plan(5000, [2500, 2500], names: ['Ana']);
      expect(
        splitMessage(concept: '  ', plan: p),
        'Dividimos la cuenta (Bs 50,00) entre 2:\n'
        '• Yo: Bs 25,00\n'
        '• Ana: Bs 25,00\n'
        'Ana, ¿me pueden transferir lo suyo? Gracias.',
      );
    });
  });

  group('guardar el gasto dividido', () {
    late AppDatabase db;
    late FinanceRepository finance;
    late LoanRepository loans;
    late SplitRepository repo;
    late int accountId;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      finance = FinanceRepository(db);
      loans = LoanRepository(db, _NoReminders());
      repo = SplitRepository(db, finance, loans);
      accountId = await db
          .into(db.accounts)
          .insert(
            AccountsCompanion.insert(name: 'Caja', currency: 'BOB', type: 'cash'),
          );
      await finance.addTransaction(
        accountId: accountId,
        kind: 'income',
        amount: 100000,
        date: DateTime(2026, 11, 1),
      );
    });

    tearDown(() => db.close());

    test('100 entre 3: mi parte es el gasto, 2 préstamos ligados, la cuenta baja el total',
        () async {
      final txId = await repo.saveSplitExpense(
        accountId: accountId,
        plan: plan(10000, splitEqual(10000, 3), names: ['Ana', 'Luis']),
        date: DateTime(2026, 11, 20),
        note: 'Cena',
      );

      final expense = await (db.select(db.transactions)
            ..where((t) => t.id.equals(txId)))
          .getSingle();
      expect(expense.kind, 'expense');
      expect(expense.amount, 3334);

      final linked = await loans.loansForSource(txId);
      expect(linked.map((l) => l.person), ['Ana', 'Luis']);
      expect(linked.map((l) => l.principal), [3333, 3333]);
      expect(linked.every((l) => l.direction == 'lent'), isTrue);
      expect(linked.every((l) => l.status == 'open'), isTrue);
      expect(linked.first.note, 'Parte de «Cena»');

      // De la cuenta sale el total pagado: 100 (1.000 − 100 = 900).
      final balances = await finance.watchAccountBalances().first;
      expect(balances.single.balance, 90000);

      // Y el dinero que sale como préstamo no cuenta como gasto.
      final all = await db.select(db.transactions).get();
      final expenses = all.where((t) => t.kind == 'expense');
      expect(expenses.fold<int>(0, (s, t) => s + t.amount), 3334);
      expect(all.where((t) => t.kind == 'loan_out'), hasLength(2));
    });

    test('lo que te deben se ve en Préstamos y se cierra al cobrarlo', () async {
      final txId = await repo.saveSplitExpense(
        accountId: accountId,
        plan: plan(10000, [5000, 5000], names: ['Ana']),
        date: DateTime(2026, 11, 20),
      );
      final views = await loans.watchLoans().first;
      expect(views, hasLength(1));
      expect(views.single.remaining, 5000);

      await loans.registerPayment(
        loanId: views.single.loan.id,
        accountId: accountId,
        amount: 5000,
        date: DateTime(2026, 11, 22),
      );
      expect(await loans.watchLoans().first, isEmpty);
      final closed = await loans.watchLoans(includeClosed: true).first;
      expect(closed.single.loan.status, 'closed');
      expect(closed.single.loan.sourceTransactionId, txId);
      final balances = await finance.watchAccountBalances().first;
      expect(balances.single.balance, 95000);
    });

    test('si falla un préstamo no queda nada a medias', () async {
      final bad = SplitPlan(
        totalCents: 10000,
        currency: 'BOB',
        shares: const [
          SplitShare(name: 'Yo', cents: 5000, isMe: true),
          SplitShare(name: 'Ana', cents: 5000),
        ],
      );
      await expectLater(
        repo.saveSplitExpense(
          accountId: 9999, // cuenta inexistente
          plan: bad,
          date: DateTime(2026, 11, 20),
        ),
        throwsA(anything),
      );
      expect(await db.select(db.loans).get(), isEmpty);
      expect(
        (await db.select(db.transactions).get()).where((t) => t.kind == 'expense'),
        isEmpty,
      );
    });

    test('borrar el gasto no borra los préstamos y al deshacer vuelve el vínculo',
        () async {
      final txId = await repo.saveSplitExpense(
        accountId: accountId,
        plan: plan(10000, [5000, 5000], names: ['Ana']),
        date: DateTime(2026, 11, 20),
      );
      final bundle = await finance.deleteTransactionSmart(txId);
      expect(await db.select(db.loans).get(), hasLength(1));
      expect(await loans.loansForSource(txId), hasLength(1));

      await finance.restoreDeleted(bundle!);
      final back = await (db.select(db.transactions)
            ..where((t) => t.id.equals(txId)))
          .getSingle();
      expect(back.amount, 5000);
      expect(await loans.loansForSource(txId), hasLength(1));
    });
  });

  group('hoja «Dividir con…»', () {
    SplitPlan? result;

    Future<void> open(WidgetTester tester, {double scale = 1}) async {
      result = null;
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          theme: buildTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
            ),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const ValueKey('abrir'),
                  onPressed: () async {
                    result = await showSplitSheet(
                      context,
                      totalCents: 10000,
                      currency: 'BOB',
                    );
                  },
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('abrir')));
      await tester.pumpAndSettle();
    }

    Future<void> addName(WidgetTester tester, String name) async {
      await tester.enterText(find.byKey(const ValueKey('dividir-nombre')), name);
      await tester.tap(find.byKey(const ValueKey('dividir-agregar')));
      await tester.pumpAndSettle();
    }

    FilledButton done(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byKey(const ValueKey('dividir-listo')));

    testWidgets('sin nadie más no deja guardar', (tester) async {
      await open(tester);
      expect(done(tester).onPressed, isNull);
    });

    testWidgets('en partes iguales: 100 entre 3 muestra 33,34 / 33,33 / 33,33',
        (tester) async {
      await open(tester);
      await addName(tester, 'Ana');
      await addName(tester, 'Luis');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('dividir-parte-0'))).data,
        'Bs 33,34',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('dividir-parte-1'))).data,
        'Bs 33,33',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('dividir-parte-2'))).data,
        'Bs 33,33',
      );
      await tester.tap(find.byKey(const ValueKey('dividir-listo')));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect([for (final s in result!.shares) s.cents], [3334, 3333, 3333]);
      expect(result!.shares.first.isMe, isTrue);
    });

    testWidgets('no repite nombres', (tester) async {
      await open(tester);
      await addName(tester, 'Ana');
      await addName(tester, 'ana');
      expect(find.text('Ya agregaste a ana.'), findsOneWidget);
    });

    testWidgets('por montos que no suman: avisa y no deja guardar',
        (tester) async {
      await open(tester);
      await addName(tester, 'Ana');
      await tester.tap(find.text('Por montos'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('dividir-monto-0')), '60');
      await tester.enterText(find.byKey(const ValueKey('dividir-monto-1')), '30');
      await tester.pumpAndSettle();
      expect(find.text('Faltan 10,00 para llegar al total.'), findsOneWidget);
      expect(done(tester).onPressed, isNull);

      await tester.enterText(find.byKey(const ValueKey('dividir-monto-1')), '40');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dividir-error')), findsNothing);
      expect(done(tester).onPressed, isNotNull);
      await tester.ensureVisible(find.byKey(const ValueKey('dividir-listo')));
      await tester.tap(find.byKey(const ValueKey('dividir-listo')));
      await tester.pumpAndSettle();
      expect([for (final s in result!.shares) s.cents], [6000, 4000]);
    });

    testWidgets('quitar a alguien rehace el reparto', (tester) async {
      await open(tester);
      await addName(tester, 'Ana');
      await addName(tester, 'Luis');
      await tester.tap(find.byKey(const ValueKey('dividir-quitar-1')));
      await tester.pumpAndSettle();
      expect(find.text('Luis'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('dividir-parte-0'))).data,
        'Bs 50,00',
      );
    });

    testWidgets('letra al 160 % sin desbordes, también por montos',
        (tester) async {
      await open(tester, scale: 1.6);
      await addName(tester, 'Ana María de los Ángeles');
      await addName(tester, 'Luis');
      await tester.tap(find.text('Por montos'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
