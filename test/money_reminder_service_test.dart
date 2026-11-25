import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/recurrence.dart';
import 'package:bitacora/core/notifications/money_reminders.dart';
import 'package:bitacora/core/notifications/notification_service.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/recurring_repository.dart';
import 'package:bitacora/features/hoy/close_day_settings.dart';
import 'package:bitacora/features/hoy/money_reminder_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Registra lo que se programaría en el teléfono.
class _FakeNotifications extends NotificationService {
  final scheduled = <int, ({DateTime when, String title})>{};
  final shown = <String>[];
  final cancelled = <int>[];

  @override
  Future<void> get whenInitialized async {}

  @override
  Future<void> scheduleMoney({
    required int id,
    required DateTime when,
    required String title,
    String? body,
    required String payload,
  }) async {
    scheduled[id] = (when: when, title: title);
  }

  @override
  Future<void> showMoney({
    required int id,
    required String title,
    String? body,
    required String payload,
  }) async {
    shown.add(title);
  }

  @override
  Future<void> cancelId(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }
}

void main() {
  late AppDatabase db;
  late _FakeNotifications notifications;
  late DateTime now;
  late MoneyReminderService service;
  late int cash;

  setUpAll(() => initializeDateFormatting('es_BO'));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    notifications = _FakeNotifications();
    now = DateTime(2026, 11, 24, 7, 30);
    service = MoneyReminderService(db, notifications, clock: () => now);
    cash = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Efectivo', currency: 'BOB', type: 'cash'),
        );
  });

  tearDown(() => db.close());

  Future<int> lend({required DateTime due, int principal = 50000}) =>
      db.into(db.loans).insert(
            LoansCompanion.insert(
              person: 'María',
              direction: 'lent',
              currency: 'BOB',
              principal: principal,
              startDate: DateTime(2026, 11, 1).toUtc(),
              dueDate: Value(due.toUtc()),
            ),
          );

  test('programa el cobro y lo cancela cuando el préstamo se paga', () async {
    final id = await lend(due: DateTime(2026, 11, 27, 12));
    await service.refresh();
    final dueTomorrow = moneyNotificationId('loan:$id:due-1d');
    expect(notifications.scheduled.keys,
        containsAll([dueTomorrow, moneyNotificationId('loan:$id:due-0d')]));
    expect(notifications.scheduled[dueTomorrow]!.when, DateTime(2026, 11, 26, 9));

    await db.into(db.loanPayments).insert(
          LoanPaymentsCompanion.insert(
            loanId: id,
            accountId: cash,
            amount: 50000,
            date: DateTime(2026, 11, 24).toUtc(),
          ),
        );
    await service.refresh();
    expect(notifications.scheduled, isEmpty);
    expect(notifications.cancelled, contains(dueTomorrow));
  });

  test('préstamo borrado: sus avisos se cancelan', () async {
    final id = await lend(due: DateTime(2026, 11, 27, 12));
    await service.refresh();
    await (db.delete(db.loans)..where((l) => l.id.equals(id))).go();
    await service.refresh();
    expect(notifications.scheduled, isEmpty);
  });

  test('regla omitida o pausada: su aviso se cancela', () async {
    final recurring = RecurringRepository(db, FinanceRepository(db));
    final id = await recurring.create(
      title: 'Internet',
      kind: 'expense',
      accountId: cash,
      amount: 18000,
      frequency: RecurrenceFrequency.monthly,
      dayOfMonth: 26,
      today: DateTime(2026, 11, 20),
    );
    await service.refresh();
    expect(notifications.scheduled.values.single.title, 'Vence mañana: Internet, 180,00 Bs');

    await recurring.setActive(id, false);
    await service.refresh();
    expect(notifications.scheduled, isEmpty);
  });

  test('presupuesto: avisa al 80 % una sola vez y cuenta en el tope del día', () async {
    final food = await db.into(db.categories).insert(
          CategoriesCompanion.insert(name: 'Comida', kind: 'expense'),
        );
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: food,
            month: '2026-11',
            currency: 'BOB',
            limitAmount: 100000,
          ),
        );
    // Primera vez: nada cruzado todavía.
    expect(await service.checkBudgets(), 0);

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: cash,
            categoryId: Value(food),
            kind: 'expense',
            amount: 85000,
            date: DateTime(2026, 11, 24, 7).toUtc(),
          ),
        );
    expect(await service.checkBudgets(), 1);
    expect(notifications.shown.single,
        'Ya usaste el 80 % de Comida este mes. Quedan 150,00 Bs');
    expect(await service.checkBudgets(), 0);
    expect(await service.sentOrPendingToday(), 1);
  });

  test('lo que ya estaba cruzado al estrenar la versión no avisa de golpe', () async {
    final food = await db.into(db.categories).insert(
          CategoriesCompanion.insert(name: 'Comida', kind: 'expense'),
        );
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: food,
            month: '2026-11',
            currency: 'BOB',
            limitAmount: 100000,
          ),
        );
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: cash,
            categoryId: Value(food),
            kind: 'expense',
            amount: 120000,
            date: DateTime(2026, 11, 20).toUtc(),
          ),
        );
    expect(await service.checkBudgets(), 0);
    expect(notifications.shown, isEmpty);
  });

  test('nunca más de 3 en el día, contando los de presupuesto', () async {
    for (var i = 0; i < 4; i++) {
      await lend(due: DateTime(2026, 11, 24, 12));
    }
    final plan = await service.refresh();
    final today = plan.where((r) => r.fireAt.day == 24).toList();
    expect(today, hasLength(3));
    expect(today.map((r) => r.title), contains('Tienes 4 avisos de dinero hoy'));
    expect(await service.sentOrPendingToday(), 3);
  });

  test('a las 10:00 los avisos de las 9:00 ya cuentan como enviados', () async {
    await lend(due: DateTime(2026, 11, 24, 12));
    await lend(due: DateTime(2026, 11, 24, 12));
    await service.refresh();
    now = DateTime(2026, 11, 24, 10);
    await service.refresh();
    expect(await service.sentOrPendingToday(), 2);
  });

  test('cierre del día: a su hora con los movimientos de hoy', () async {
    await CloseDaySettings.enable(hour: 20, minute: 30);
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: cash,
            kind: 'expense',
            amount: 2000,
            date: DateTime(2026, 11, 24, 7).toUtc(),
          ),
        );
    final plan = await service.refresh();
    expect(plan.single.title, '¿Cerramos el día? Anotaste 1 movimiento.');
    expect(plan.single.fireAt, DateTime(2026, 11, 24, 20, 30));
  });

  test('cierre del día sin movimientos: no se programa', () async {
    await CloseDaySettings.enable(hour: 20, minute: 30);
    expect(await service.refresh(), isEmpty);
  });
}
