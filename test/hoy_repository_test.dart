import 'dart:async';

import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/recurrence.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/recurring_repository.dart';
import 'package:bitacora/features/hoy/hoy_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late HoyRepository hoy;
  late RecurringRepository recurring;
  late int cash;
  late int usd;
  late int food;

  // Martes 24 de noviembre de 2026, 10:00.
  final now = DateTime(2026, 11, 24, 10);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    hoy = HoyRepository(db);
    recurring = RecurringRepository(db, FinanceRepository(db));
    cash = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Efectivo',
            currency: 'BOB',
            type: 'cash',
            initialBalance: const Value(500000),
          ),
        );
    usd = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Dólares',
            currency: 'USD',
            type: 'cash',
          ),
        );
    food = await db
        .into(db.categories)
        .insert(CategoriesCompanion.insert(name: 'Comida', kind: 'expense'));
  });

  tearDown(() => db.close());

  Future<int> loan({
    required String person,
    required String direction,
    required int principal,
    DateTime? due,
    String status = 'open',
    String currency = 'BOB',
  }) =>
      db.into(db.loans).insert(
            LoansCompanion.insert(
              person: person,
              direction: direction,
              currency: currency,
              principal: principal,
              startDate: DateTime(2026, 11, 1).toUtc(),
              dueDate: Value(due?.toUtc()),
              status: Value(status),
            ),
          );

  Future<void> expense(int cents, {DateTime? at, int? category, int? account}) =>
      db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              accountId: account ?? cash,
              kind: 'expense',
              amount: cents,
              date: (at ?? DateTime(2026, 11, 10)).toUtc(),
              categoryId: Value(category ?? food),
            ),
          );

  test('base vacía: no hay nada pendiente para hoy', () async {
    final d = await hoy.load(now);
    expect(d.isEmpty, isTrue);
    expect(d.agenda, isEmpty);
    expect(d.dues, isEmpty);
    expect(d.budget, isNull);
    expect(d.phrases, isEmpty);
  });

  group('agenda', () {
    Future<void> event(
      String title,
      DateTime start, {
      String repeat = 'none',
      bool done = false,
      String? sourceType,
    }) =>
        db.into(db.events).insert(
              EventsCompanion.insert(
                title: title,
                type: 'event',
                start: start.toUtc(),
                done: Value(done),
                repeat: Value(repeat),
                sourceType: Value(sourceType),
              ),
            );

    test('muestra lo de hoy, ordenado por hora, y deja fuera hechos y de otro día',
        () async {
      await event('Reunión', DateTime(2026, 11, 24, 15, 30));
      await event('Dentista', DateTime(2026, 11, 24, 9));
      await event('Mañana', DateTime(2026, 11, 25, 9));
      await event('Ya hecho', DateTime(2026, 11, 24, 11), done: true);
      final d = await hoy.load(now);
      expect(d.agenda.map((e) => e.title), ['Dentista', 'Reunión']);
    });

    test('incluye repetidos y omite el vencimiento de préstamo (ya está en dinero)',
        () async {
      await event('Gimnasio', DateTime(2026, 11, 3, 7), repeat: 'weekly'); // martes
      await event('Pago préstamo', DateTime(2026, 11, 24, 8), sourceType: 'loan');
      final d = await hoy.load(now);
      expect(d.agenda.map((e) => e.title), ['Gimnasio']);
    });
  });

  group('dinero que vence', () {
    test('cobro de mañana, pago de hoy y vencido; lejano, pagado y cerrado no',
        () async {
      await loan(
        person: 'maría',
        direction: 'lent',
        principal: 50000,
        due: DateTime(2026, 11, 25),
      );
      await loan(
        person: 'Pedro',
        direction: 'borrowed',
        principal: 100000,
        due: DateTime(2026, 11, 24),
      );
      await loan(
        person: 'Carlos',
        direction: 'lent',
        principal: 30000,
        due: DateTime(2026, 11, 20),
      );
      await loan(
        person: 'Lejano',
        direction: 'lent',
        principal: 1000,
        due: DateTime(2026, 11, 28),
      );
      await loan(
        person: 'Cerrado',
        direction: 'lent',
        principal: 1000,
        due: DateTime(2026, 11, 24),
        status: 'closed',
      );
      final paidId = await loan(
        person: 'Pagado',
        direction: 'lent',
        principal: 2000,
        due: DateTime(2026, 11, 24),
      );
      await db.into(db.loanPayments).insert(
            LoanPaymentsCompanion.insert(
              loanId: paidId,
              accountId: cash,
              amount: 2000,
              date: DateTime(2026, 11, 23).toUtc(),
            ),
          );
      await loan(person: 'SinFecha', direction: 'lent', principal: 500);

      final d = await hoy.load(now);
      expect(d.dues.map((x) => x.title), ['Carlos', 'Pedro', 'maría']);
      expect(d.dues[0].overdue, isTrue);
      expect(d.dues[1].overdue, isFalse);
      expect(d.dues[1].kind, HoyDueKind.loanBorrowed);
      expect(d.dues[2].kind, HoyDueKind.loanLent);
      expect(d.dues[2].cents, 50000);
      // Frase del cobro de mañana.
      expect(d.phrases, contains('María debe pagarte mañana 500,00 Bs.'));
    });

    test('un pago parcial descuenta lo que falta', () async {
      final id = await loan(
        person: 'Ana',
        direction: 'lent',
        principal: 100000,
        due: DateTime(2026, 11, 24),
      );
      await db.into(db.loanPayments).insert(
            LoanPaymentsCompanion.insert(
              loanId: id,
              accountId: cash,
              amount: 40000,
              date: DateTime(2026, 11, 20).toUtc(),
            ),
          );
      final d = await hoy.load(now);
      expect(d.dues.single.cents, 60000);
    });

    test('recurrentes: vencido y de mañana aparecen; pausado no', () async {
      final a = await recurring.create(
        title: 'Internet',
        kind: 'expense',
        accountId: cash,
        amount: 18000,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 20,
        today: DateTime(2026, 11, 1),
      );
      expect(a, isPositive);
      await recurring.create(
        title: 'Sueldo',
        kind: 'income',
        accountId: cash,
        amount: 480000,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 25,
        today: DateTime(2026, 11, 1),
      );
      final paused = await recurring.create(
        title: 'Pausado',
        kind: 'expense',
        accountId: cash,
        amount: 100,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 24,
        today: DateTime(2026, 11, 1),
      );
      await recurring.setActive(paused, false);

      final d = await hoy.load(now);
      expect(d.dues.map((x) => x.title), ['Internet', 'Sueldo']);
      expect(d.dues[0].overdue, isTrue);
      expect(d.dues[0].kind, HoyDueKind.recurringExpense);
      expect(d.dues[1].kind, HoyDueKind.recurringIncome);
      expect(d.pendingRecurring.map((x) => x.title), ['Internet']);
    });

    test('recurrente en dólares muestra su moneda', () async {
      await recurring.create(
        title: 'Suscripción',
        kind: 'expense',
        accountId: usd,
        amount: 1500,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 24,
        today: DateTime(2026, 11, 1),
      );
      final d = await hoy.load(now);
      expect(d.dues.single.currency, 'USD');
    });
  });

  group('presupuesto', () {
    Future<void> budget(int limit, {String currency = 'BOB', int? cat}) =>
        db.into(db.budgets).insert(
              BudgetsCompanion.insert(
                categoryId: cat ?? food,
                month: '2026-11',
                currency: currency,
                limitAmount: limit,
              ),
            );

    test('sin presupuesto no hay sección ni «hoy puedes gastar»', () async {
      await expense(5000);
      expect((await hoy.load(now)).budget, isNull);
    });

    test('gastado, límite y cupo diario (días que quedan incluyen hoy)',
        () async {
      await budget(320000);
      await expense(248000);
      final b = (await hoy.load(now)).budget!;
      expect(b.limitCents, 320000);
      expect(b.spentCents, 248000);
      expect(b.daysLeft, 7); // 24..30 de noviembre
      expect(b.allowanceCents, 72000 ~/ 7);
      expect(b.over, isFalse);
    });

    test('lo fijo que falta del mes baja el cupo', () async {
      await budget(320000);
      await expense(248000);
      await recurring.create(
        title: 'Alquiler',
        kind: 'expense',
        accountId: cash,
        categoryId: food,
        amount: 30000,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 28,
        today: DateTime(2026, 11, 1),
      );
      final b = (await hoy.load(now)).budget!;
      expect(b.allowanceCents, (72000 - 30000) ~/ 7);
    });

    test('un fijo de una categoría sin presupuesto no se descuenta', () async {
      await budget(320000);
      final other = await db
          .into(db.categories)
          .insert(CategoriesCompanion.insert(name: 'Casa', kind: 'expense'));
      await recurring.create(
        title: 'Alquiler',
        kind: 'expense',
        accountId: cash,
        categoryId: other,
        amount: 30000,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 28,
        today: DateTime(2026, 11, 1),
      );
      final b = (await hoy.load(now)).budget!;
      expect(b.allowanceCents, 320000 ~/ 7);
    });

    test('presupuesto pasado: cupo cero y frase de exceso', () async {
      await budget(100000);
      await expense(112550);
      final d = await hoy.load(now);
      expect(d.budget!.over, isTrue);
      expect(d.budget!.allowanceCents, 0);
      expect(d.phrases.first,
          'Pasaste el presupuesto en 125,50 Bs. Quedan 7 días.');
    });

    test('solo cuentan presupuestos y gastos en Bs; los de USD se ignoran',
        () async {
      await budget(100000, currency: 'USD');
      await expense(5000, account: usd);
      expect((await hoy.load(now)).budget, isNull);
    });

    test('gastos de otro mes no cuentan', () async {
      await budget(100000);
      await expense(40000, at: DateTime(2026, 10, 30));
      expect((await hoy.load(now)).budget!.spentCents, 0);
    });
  });

  test('resumen en palabras: dos categorías con gasto', () async {
    final transporte = await db.into(db.categories).insert(
          CategoriesCompanion.insert(name: 'Transporte', kind: 'expense'),
        );
    await expense(124000);
    await expense(45050, category: transporte);
    final d = await hoy.load(now);
    expect(d.phrases, [
      'Este mes gastaste más en Comida (1.240,00 Bs) que en Transporte (450,50 Bs).',
    ]);
  });

  test('con 5.000 movimientos «Hoy» se calcula en menos de 1 segundo',
      () async {
    await db.batch((b) {
      b.insertAll(db.transactions, [
        for (var i = 0; i < 5000; i++)
          TransactionsCompanion.insert(
            accountId: cash,
            kind: i.isEven ? 'expense' : 'income',
            amount: 1000 + i,
            date: DateTime(2026, 1, 1).add(Duration(hours: i * 2)).toUtc(),
            categoryId: Value(i.isEven ? food : null),
          ),
      ]);
    });
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: food,
            month: '2026-11',
            currency: 'BOB',
            limitAmount: 500000,
          ),
        );
    await recurring.create(
      title: 'Internet',
      kind: 'expense',
      accountId: cash,
      amount: 18000,
      frequency: RecurrenceFrequency.monthly,
      dayOfMonth: 25,
      today: DateTime(2026, 11, 1),
    );
    await loan(
      person: 'Ana',
      direction: 'lent',
      principal: 10000,
      due: DateTime(2026, 11, 25),
    );
    final sw = Stopwatch()..start();
    final d = await hoy.load(now);
    sw.stop();
    expect(d.dues, isNotEmpty);
    expect(sw.elapsedMilliseconds, lessThan(1000),
        reason: 'tardó ${sw.elapsedMilliseconds} ms');
  });

  test('watch vuelve a calcular cuando cambia un dato', () async {
    final stream = hoy.watch(clock: () => now);
    final it = StreamIterator(stream);
    expect(await it.moveNext(), isTrue);
    expect(it.current.dues, isEmpty);
    await loan(
      person: 'Ana',
      direction: 'lent',
      principal: 10000,
      due: DateTime(2026, 11, 24),
    );
    expect(await it.moveNext(), isTrue);
    expect(it.current.dues.single.title, 'Ana');
    await it.cancel();
  });
}
