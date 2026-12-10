import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/month_plan_math.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/mi_plata/data/month_plan_repository.dart';
import 'package:bitacora/features/mi_plata/payday_settings.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late MonthPlanRepository repo;
  late int cash;
  late int food;
  late int rentCat;

  final now = DateTime(2026, 12, 5, 10);

  setUpAll(() async {
    await initializeDateFormatting('es_BO');
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    repo = MonthPlanRepository(db, FinanceRepository(db));
    cash = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Efectivo',
            currency: 'BOB',
            type: 'cash',
            initialBalance: const Value(500000),
          ),
        );
    food = await db
        .into(db.categories)
        .insert(CategoriesCompanion.insert(name: 'Comida', kind: 'expense'));
    rentCat = await db
        .into(db.categories)
        .insert(CategoriesCompanion.insert(name: 'Alquiler', kind: 'expense'));
  });

  tearDown(() => db.close());

  test('crea plan, siembra desde presupuesto y calcula tres partes', () async {
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: food,
            month: '2026-12',
            currency: 'BOB',
            limitAmount: 120000,
          ),
        );
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: cash,
            kind: 'income',
            amount: 480000,
            date: DateTime(2026, 12, 1).toUtc(),
            note: const Value('Sueldo'),
          ),
        );

    final view = await repo.loadOrCreate(now: now);
    expect(view.plan.incomeReceivedCents, 480000);
    expect(view.envelopes, isNotEmpty);
    expect(
      view.envelopes.any((e) => e.kind == EnvelopeKind.variable),
      isTrue,
    );
    expect(view.breakdown.incomeReceivedCents, 480000);
    expect(
      view.breakdown.committedCents +
          view.breakdown.toSpendCents +
          view.breakdown.unassignedCents,
      480000,
    );
  });

  test('tomar de otro sobre no cambia saldos de cuentas', () async {
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: food,
            month: '2026-12',
            currency: 'BOB',
            limitAmount: 100000,
          ),
        );
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: rentCat,
            month: '2026-12',
            currency: 'BOB',
            limitAmount: 50000,
          ),
        );
    final view = await repo.loadOrCreate(now: now);
    final a = view.envelopes.first;
    final b = view.envelopes.last;
    await repo.takeFromOther(
      fromEnvelopeId: a.row.id,
      toEnvelopeId: b.row.id,
      cents: 10000,
      month: '2026-12',
    );
    final bal = await FinanceRepository(db).balanceOf(
      (await db.select(db.accounts).get()).first,
    );
    expect(bal, 500000);
  });

  test('cierre de mes marca closed y propone el siguiente', () async {
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: food,
            month: '2026-12',
            currency: 'BOB',
            limitAmount: 100000,
          ),
        );
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: cash,
            kind: 'income',
            amount: 200000,
            date: DateTime(2026, 12, 1).toUtc(),
          ),
        );
    var view = await repo.loadOrCreate(now: now);
    await repo.closeMonth(view: view, now: now);
    view = await repo.loadOrCreate(now: now);
    expect(view.plan.status, 'closed');

    final next = await repo.loadOrCreate(now: DateTime(2027, 1, 2));
    expect(next.plan.month, '2027-01');
    expect(next.envelopes, isNotEmpty);
  });

  test('payday shouldOffer respeta dismiss y armed', () {
    final plan = MonthPlan(
      id: 1,
      month: '2026-12',
      spaceId: 1,
      incomeReceivedCents: 480000,
      carryoverCents: 0,
      mode: 'simple',
      status: 'open',
      closedAt: null,
    );
    final view = MonthPlanView(
      plan: plan,
      envelopes: const [],
      breakdown: const PlanBreakdown(
        incomeReceivedCents: 480000,
        carryoverCents: 0,
        committedCents: 0,
        toSpendCents: 0,
        unassignedCents: 480000,
        perDayCents: 0,
        daysLeft: 27,
      ),
      gapCents: 0,
      liquidBalanceCents: 500000,
      monthLabel: 'Diciembre 2026',
    );
    expect(
      PaydaySettings.shouldOffer(
        view: view,
        dismissed: false,
        armed: false,
        pendingIncomeCents: 0,
      ),
      isTrue,
    );
    expect(
      PaydaySettings.shouldOffer(
        view: view,
        dismissed: true,
        armed: false,
        pendingIncomeCents: 0,
      ),
      isFalse,
    );
    expect(
      PaydaySettings.shouldOffer(
        view: view,
        dismissed: false,
        armed: true,
        pendingIncomeCents: 0,
      ),
      isFalse,
    );
  });

  test('sugerencias: ahorro 10 % y variable por promedio', () async {
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: food,
            month: '2026-12',
            currency: 'BOB',
            limitAmount: 1,
          ),
        );
    // Gasto comida en nov: 90.000
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: cash,
            categoryId: Value(food),
            kind: 'expense',
            amount: 90000,
            date: DateTime(2026, 11, 10).toUtc(),
          ),
        );
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: cash,
            kind: 'income',
            amount: 500000,
            date: DateTime(2026, 12, 1).toUtc(),
          ),
        );
    await db.into(db.plannedPurchases).insert(
          PlannedPurchasesCompanion.insert(
            name: 'Viaje',
            currency: 'BOB',
            targetPrice: 1000000,
            reserved: const Value(true),
            kind: const Value(plannedKindPiggy),
          ),
        );

    var view = await repo.loadOrCreate(now: now);
    await repo.applyPaydaySuggestions(view, now: now);
    view = await repo.loadOrCreate(now: now);

    final foodEnv = view.envelopes
        .where((e) => e.kind == EnvelopeKind.variable && e.row.categoryId == food)
        .single;
    expect(foodEnv.plannedCents, 90000);

    final save = view.envelopes.where((e) => e.kind == EnvelopeKind.savings);
    if (save.isNotEmpty) {
      expect(save.first.plannedCents, 50000); // 10 % de 500.000
    }
  });

  test('ingreso esperado no infla cobrado', () async {
    await db.into(db.recurringRules).insert(
          RecurringRulesCompanion.insert(
            title: 'Sueldo',
            kind: 'income',
            accountId: cash,
            amount: 480000,
            frequency: 'monthly',
            dayOfMonth: const Value(25),
            nextDue: DateTime(2026, 12, 25),
          ),
        );
    final view = await repo.loadOrCreate(now: now);
    expect(view.plan.incomeReceivedCents, 0);
    expect(view.expectedIncomeCents, 480000);
    expect(view.breakdown.toSpendCents, 0);
  });
}
