import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/recurrence.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/recurring_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late FinanceRepository finance;
  late RecurringRepository repo;
  late int accountId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    finance = FinanceRepository(db);
    repo = RecurringRepository(db, finance);
    accountId = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Efectivo',
            currency: 'BOB',
            type: 'cash',
            initialBalance: const Value(100000),
          ),
        );
  });

  tearDown(() => db.close());

  Future<int> mensual({
    int day = 10,
    int amount = 18000,
    String kind = 'expense',
    DateTime? today,
    DateTime? endDate,
  }) =>
      repo.create(
        title: 'Internet',
        kind: kind,
        accountId: accountId,
        amount: amount,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: day,
        today: today ?? DateTime(2026, 11, 5),
        endDate: endDate,
      );

  Future<int> txCount() async =>
      (await db.select(db.transactions).get()).length;

  test('crea con el primer vencimiento en el día pedido', () async {
    final id = await mensual(day: 10, today: DateTime(2026, 11, 5));
    final r = (await repo.get(id))!;
    expect(r.nextDue, DateTime(2026, 11, 10));
    expect(r.active, isTrue);
    expect(r.remind, isTrue);
  });

  test('si el día ya pasó, el primer vencimiento es el mes siguiente', () async {
    final id = await mensual(day: 2, today: DateTime(2026, 11, 5));
    expect((await repo.get(id))!.nextDue, DateTime(2026, 12, 2));
  });

  test('rechaza monto cero, nombre vacío y tipo inválido', () async {
    expect(() => mensual(amount: 0), throwsArgumentError);
    expect(
      () => repo.create(
        title: '  ',
        kind: 'expense',
        accountId: accountId,
        amount: 100,
        frequency: RecurrenceFrequency.monthly,
        dayOfMonth: 1,
        today: DateTime(2026, 11, 5),
      ),
      throwsArgumentError,
    );
    expect(() => mensual(kind: 'transfer'), throwsArgumentError);
  });

  test('antes del día de vencimiento no está pendiente ni se puede registrar',
      () async {
    final id = await mensual(day: 10, today: DateTime(2026, 11, 5));
    final r = (await repo.get(id))!;
    expect(recurringIsPending(r, DateTime(2026, 11, 9)), isFalse);
    expect(recurringDueTomorrow(r, DateTime(2026, 11, 9)), isTrue);
    expect(recurringDueTomorrow(r, DateTime(2026, 11, 8)), isFalse);
    expect(await repo.register(id, now: DateTime(2026, 11, 9)), isNull);
    expect(await txCount(), 0);
  });

  test('registrar crea un solo movimiento y pasa al mes siguiente', () async {
    final id = await mensual(day: 10);
    final now = DateTime(2026, 11, 10, 9, 30);
    final txId = await repo.register(id, now: now);
    expect(txId, isNotNull);

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(1));
    expect(txs.single.kind, 'expense');
    expect(txs.single.amount, 18000);
    expect(txs.single.note, 'Internet');
    expect(txs.single.accountId, accountId);

    expect((await repo.get(id))!.nextDue, DateTime(2026, 12, 10));
  });

  test('doble toque no duplica el movimiento', () async {
    final id = await mensual(day: 10);
    final now = DateTime(2026, 11, 10, 9);
    await repo.register(id, now: now);
    expect(await repo.register(id, now: now), isNull);
    expect(await txCount(), 1);
  });

  test('cambiar monto: una vez, o también en la regla', () async {
    final id = await mensual(day: 10);
    await repo.register(id, amountOverride: 20000, now: DateTime(2026, 11, 10));
    expect((await db.select(db.transactions).get()).single.amount, 20000);
    expect((await repo.get(id))!.amount, 18000);

    await repo.register(
      id,
      amountOverride: 21000,
      updateRuleAmount: true,
      now: DateTime(2026, 12, 10),
    );
    expect((await repo.get(id))!.amount, 21000);
    expect(() => repo.register(id, amountOverride: 0, now: DateTime(2027, 1, 10)),
        throwsArgumentError);
  });

  test('un ingreso recurrente crea un ingreso', () async {
    final id = await mensual(day: 1, kind: 'income', amount: 480000);
    await repo.register(id, now: DateTime(2026, 12, 1));
    final t = (await db.select(db.transactions).get()).single;
    expect(t.kind, 'income');
    expect(t.amount, 480000);
  });

  test('omitir avanza sin crear movimiento', () async {
    final id = await mensual(day: 10);
    expect(await repo.skip(id, now: DateTime(2026, 11, 10)), isTrue);
    expect(await txCount(), 0);
    expect((await repo.get(id))!.nextDue, DateTime(2026, 12, 10));
    // ya no está pendiente: omitir otra vez no hace nada
    expect(await repo.skip(id, now: DateTime(2026, 11, 10)), isFalse);
  });

  test('sin respuesta la regla sigue pendiente, aunque pasen los días', () async {
    final id = await mensual(day: 10);
    final r = (await repo.get(id))!;
    expect(recurringIsPending(r, DateTime(2026, 11, 10)), isTrue);
    expect(recurringIsPending(r, DateTime(2026, 11, 28)), isTrue);
    expect(recurringIsPending(r, DateTime(2026, 12, 20)), isTrue);
    expect((await repo.get(id))!.nextDue, DateTime(2026, 11, 10));
  });

  test('día 31 cae el 30 en abril y vuelve al 31 en mayo (con la base)', () async {
    final id = await mensual(day: 31, today: DateTime(2027, 3, 31));
    expect((await repo.get(id))!.nextDue, DateTime(2027, 3, 31));
    await repo.register(id, now: DateTime(2027, 3, 31));
    expect((await repo.get(id))!.nextDue, DateTime(2027, 4, 30));
    await repo.register(id, now: DateTime(2027, 4, 30));
    expect((await repo.get(id))!.nextDue, DateTime(2027, 5, 31));
  });

  test('con fecha final, la última respuesta apaga la regla', () async {
    final id = await mensual(day: 10, endDate: DateTime(2026, 12, 15));
    await repo.register(id, now: DateTime(2026, 11, 10));
    expect((await repo.get(id))!.active, isTrue);
    await repo.register(id, now: DateTime(2026, 12, 10));
    final r = (await repo.get(id))!;
    expect(r.active, isFalse);
    expect(recurringIsPending(r, DateTime(2027, 1, 20)), isFalse);
  });

  test('pausar y reanudar; una pausada no está pendiente', () async {
    final id = await mensual(day: 10);
    await repo.setActive(id, false);
    var r = (await repo.get(id))!;
    expect(recurringIsPending(r, DateTime(2026, 11, 20)), isFalse);
    expect(await repo.register(id, now: DateTime(2026, 11, 20)), isNull);
    await repo.setActive(id, true);
    r = (await repo.get(id))!;
    expect(recurringIsPending(r, DateTime(2026, 11, 20)), isTrue);
  });

  test('terminar apaga la regla y reanudar quita la fecha final vencida',
      () async {
    final id = await mensual(day: 10);
    await repo.end(id, DateTime(2026, 11, 6));
    var r = (await repo.get(id))!;
    expect(r.active, isFalse);
    expect(r.endDate, DateTime(2026, 11, 6));
    await repo.setActive(id, true);
    r = (await repo.get(id))!;
    expect(r.active, isTrue);
    expect(r.endDate, isNull);
  });

  test('editar solo el monto no mueve el vencimiento; cambiar el día sí',
      () async {
    final id = await mensual(day: 10, today: DateTime(2026, 11, 5));
    Future<void> save({required int amount, required int day}) => repo.update(
          id,
          title: 'Internet',
          kind: 'expense',
          accountId: accountId,
          amount: amount,
          frequency: RecurrenceFrequency.monthly,
          dayOfMonth: day,
          today: DateTime(2026, 11, 5),
          remind: true,
        );
    await save(amount: 19000, day: 10);
    var r = (await repo.get(id))!;
    expect(r.amount, 19000);
    expect(r.nextDue, DateTime(2026, 11, 10));
    await save(amount: 19000, day: 20);
    r = (await repo.get(id))!;
    expect(r.nextDue, DateTime(2026, 11, 20));
  });

  test('editar una regla pausada con fecha final no la reactiva', () async {
    final id = await mensual(day: 10);
    await repo.setActive(id, false);
    await repo.update(
      id,
      title: 'Internet',
      kind: 'expense',
      accountId: accountId,
      amount: 18000,
      frequency: RecurrenceFrequency.monthly,
      dayOfMonth: 10,
      today: DateTime(2026, 11, 5),
      endDate: DateTime(2027, 6, 1),
      remind: true,
    );
    expect((await repo.get(id))!.active, isFalse);
  });

  test('semanal: viernes, y el siguiente a 7 días', () async {
    final id = await repo.create(
      title: 'Cuota',
      kind: 'expense',
      accountId: accountId,
      amount: 5000,
      frequency: RecurrenceFrequency.weekly,
      weekday: DateTime.friday,
      today: DateTime(2026, 11, 24), // martes
    );
    expect((await repo.get(id))!.nextDue, DateTime(2026, 11, 27));
    await repo.register(id, now: DateTime(2026, 11, 27));
    expect((await repo.get(id))!.nextDue, DateTime(2026, 12, 4));
  });

  group('vencimientos que faltan en el mes', () {
    test('mensual: uno; semanal: los que caen en el mes', () async {
      final m = (await repo.get(await mensual(day: 20)))!;
      expect(
        recurringDatesLeftInMonth(m, DateTime(2026, 11, 5)),
        [DateTime(2026, 11, 20)],
      );

      final wId = await repo.create(
        title: 'Cuota',
        kind: 'expense',
        accountId: accountId,
        amount: 5000,
        frequency: RecurrenceFrequency.weekly,
        weekday: DateTime.friday,
        today: DateTime(2026, 11, 24),
      );
      final w = (await repo.get(wId))!;
      expect(
        recurringDatesLeftInMonth(w, DateTime(2026, 11, 24)),
        [DateTime(2026, 11, 27)],
      );
      // En diciembre: la del 27 de noviembre sigue sin responder (atrasada,
      // cuenta una vez) y se suman los 4 viernes de diciembre.
      expect(
        recurringDatesLeftInMonth(w, DateTime(2026, 12, 1)),
        [
          DateTime(2026, 11, 27),
          DateTime(2026, 12, 4),
          DateTime(2026, 12, 11),
          DateTime(2026, 12, 18),
          DateTime(2026, 12, 25),
        ],
      );
    });

    test('atrasadas de meses anteriores cuentan como una sola', () async {
      final r = (await repo.get(await mensual(day: 3, today: DateTime(2026, 8, 1))))!;
      // nextDue = 3 ago; hoy es 10 nov: agosto, sept, oct atrasadas + nov
      final dates = recurringDatesLeftInMonth(r, DateTime(2026, 11, 10));
      expect(dates, [DateTime(2026, 8, 3), DateTime(2026, 11, 3)]);
    });

    test('pausada o terminada no aporta nada', () async {
      final id = await mensual(day: 20);
      await repo.setActive(id, false);
      expect(
        recurringDatesLeftInMonth((await repo.get(id))!, DateTime(2026, 11, 5)),
        isEmpty,
      );
    });
  });

  group('dos veces al mes', () {
    Future<int> sueldo(DateTime today) => repo.create(
          title: 'Sueldo',
          kind: 'income',
          accountId: accountId,
          amount: 300000,
          frequency: RecurrenceFrequency.semimonthly,
          today: today,
        );

    test('se guarda como semimonthly sin día ni weekday', () async {
      final id = await sueldo(DateTime(2026, 11, 5));
      final r = (await repo.get(id))!;
      expect(r.frequency, 'semimonthly');
      expect(r.dayOfMonth, isNull);
      expect(r.weekday, isNull);
      expect(r.nextDue, DateTime(2026, 11, 15));
    });

    test('registrar el 15 pasa al último día; registrar el último, al 15', () async {
      final id = await sueldo(DateTime(2026, 11, 5));
      await repo.register(id, now: DateTime(2026, 11, 15, 8));
      expect((await repo.get(id))!.nextDue, DateTime(2026, 11, 30));
      await repo.register(id, now: DateTime(2026, 11, 30, 8));
      expect((await repo.get(id))!.nextDue, DateTime(2026, 12, 15));
      expect(await txCount(), 2);
    });

    test('omitir también avanza sin crear movimiento', () async {
      final id = await sueldo(DateTime(2026, 11, 5));
      expect(await repo.skip(id, now: DateTime(2026, 11, 16)), isTrue);
      expect((await repo.get(id))!.nextDue, DateTime(2026, 11, 30));
      expect(await txCount(), 0);
    });

    test('vencimientos que faltan en el mes: el 15 y el último', () async {
      final id = await sueldo(DateTime(2026, 11, 5));
      final r = (await repo.get(id))!;
      expect(
        recurringDatesLeftInMonth(r, DateTime(2026, 11, 10)),
        [DateTime(2026, 11, 15), DateTime(2026, 11, 30)],
      );
      expect(
        recurringDatesLeftInMonth(r, DateTime(2026, 11, 20)).length,
        2,
        reason: 'el del 15 sigue sin responder y cuenta como pendiente',
      );
    });

    test('cambiar de mensual a dos veces al mes recalcula el vencimiento', () async {
      final id = await mensual(day: 10, today: DateTime(2026, 11, 5));
      await repo.update(
        id,
        title: 'Internet',
        kind: 'expense',
        accountId: accountId,
        amount: 18000,
        frequency: RecurrenceFrequency.semimonthly,
        today: DateTime(2026, 11, 5),
        remind: true,
      );
      final r = (await repo.get(id))!;
      expect(r.frequency, 'semimonthly');
      expect(r.dayOfMonth, isNull);
      expect(r.nextDue, DateTime(2026, 11, 15));
    });

    test('una regla cada 2 semanas que ya existía sigue funcionando', () async {
      final id = await repo.create(
        title: 'Cuota',
        kind: 'expense',
        accountId: accountId,
        amount: 5000,
        frequency: RecurrenceFrequency.biweekly,
        weekday: 5,
        today: DateTime(2026, 11, 24),
      );
      final r = (await repo.get(id))!;
      expect(r.nextDue, DateTime(2026, 11, 27));
      await repo.register(id, now: DateTime(2026, 11, 27, 9));
      expect((await repo.get(id))!.nextDue, DateTime(2026, 12, 11));
    });
  });

  group('fecha del movimiento al responder', () {
    test('sin fecha, usa ahora', () async {
      final id = await mensual(day: 10);
      final now = DateTime(2026, 11, 10, 9, 30);
      await repo.register(id, now: now);
      final tx = (await db.select(db.transactions).get()).single;
      expect(tx.date.toLocal(), now);
    });

    test('pagado el día 5 y registrado el 8: el movimiento queda el día 5', () async {
      final id = await mensual(day: 5, today: DateTime(2026, 11, 1));
      final now = DateTime(2026, 11, 8, 20, 15);
      await repo.register(
        id,
        date: recurringMovementDate(DateTime(2026, 11, 5), now),
        now: now,
      );
      final tx = (await db.select(db.transactions).get()).single;
      expect(tx.date.toLocal(), DateTime(2026, 11, 5, 12));
      // El vencimiento de la regla no depende de la fecha elegida.
      expect((await repo.get(id))!.nextDue, DateTime(2026, 12, 5));
    });

    test('recurringMovementDate: hoy conserva la hora, otro día va a mediodía', () {
      final now = DateTime(2026, 11, 8, 20, 15);
      expect(recurringMovementDate(DateTime(2026, 11, 8), now), now);
      expect(
        recurringMovementDate(DateTime(2026, 11, 5), now),
        DateTime(2026, 11, 5, 12),
      );
    });
  });
}
