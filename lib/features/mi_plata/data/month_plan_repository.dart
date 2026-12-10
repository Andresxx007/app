import 'package:drift/drift.dart';
import 'package:intl/intl.dart';

import '../../../core/db/database.dart';
import '../../../core/money/daily_allowance.dart';
import '../../../core/money/month_plan_math.dart';
import '../../finanzas/data/budget_purchase_repository.dart';
import '../../finanzas/data/finance_repository.dart';
import '../../finanzas/data/recurring_repository.dart';

/// Sobre con progreso para la UI.
class EnvelopeView {
  const EnvelopeView({
    required this.row,
    required this.spentCents,
  });

  final PlanEnvelope row;
  final int spentCents;

  EnvelopeKind get kind => envelopeKindFrom(row.kind);
  int get plannedCents => row.plannedCents;
  int get remainingCents => plannedCents - spentCents;
  bool get over => remainingCents < 0;
  int get overByCents => over ? -remainingCents : 0;

  double get ratio =>
      plannedCents <= 0 ? 0 : (spentCents / plannedCents).clamp(0.0, 2.0);
}

/// Vista completa del plan del mes.
class MonthPlanView {
  const MonthPlanView({
    required this.plan,
    required this.envelopes,
    required this.breakdown,
    required this.gapCents,
    required this.liquidBalanceCents,
    required this.monthLabel,
    this.expectedIncomeCents = 0,
  });

  final MonthPlan plan;
  final List<EnvelopeView> envelopes;
  final PlanBreakdown breakdown;

  /// Positivo = plata que el plan no explica.
  final int gapCents;
  final int liquidBalanceCents;
  final String monthLabel;

  /// Ingresos recurrentes BOB que aún no cobraste este mes (no inflan el plan).
  final int expectedIncomeCents;

  bool get hasPlan => envelopes.isNotEmpty;
  bool get isSimple => plan.mode == 'simple';
}

class MonthPlanRepository {
  MonthPlanRepository(this._db, this._finance);

  final AppDatabase _db;
  final FinanceRepository _finance;

  static String monthKey([DateTime? d]) {
    final x = d ?? DateTime.now();
    return DateFormat('yyyy-MM').format(x);
  }

  static String monthLabelEs([DateTime? d]) {
    final x = d ?? DateTime.now();
    final raw = DateFormat('MMMM yyyy', 'es_BO').format(x);
    return '${raw[0].toUpperCase()}${raw.substring(1)}';
  }

  /// Obtiene el plan del mes (lo crea vacío si no existe) y siembra sobres
  /// desde presupuestos, recurrentes y metas la primera vez.
  Future<MonthPlanView> loadOrCreate({
    DateTime? now,
    int spaceId = AppDatabase.personalSpaceId,
  }) async {
    final today = now ?? DateTime.now();
    final month = monthKey(today);
    var plan = await (_db.select(_db.monthPlans)
          ..where((p) => p.month.equals(month) & p.spaceId.equals(spaceId)))
        .getSingleOrNull();

    if (plan == null) {
      final id = await _db.into(_db.monthPlans).insert(
            MonthPlansCompanion.insert(
              month: month,
              spaceId: Value(spaceId),
              mode: const Value('simple'),
            ),
          );
      plan = await (_db.select(_db.monthPlans)
            ..where((p) => p.id.equals(id)))
          .getSingle();
      await _seedEnvelopes(plan, today);
    }

    // Refresca ingresos recibidos (solo BOB) sin pisar un ajuste manual a 0
    // si el usuario aún no armó sobres: siempre recalcula desde movimientos.
    final income = await _incomeReceivedBob(month, spaceId);
    if (income != plan.incomeReceivedCents) {
      await (_db.update(_db.monthPlans)..where((p) => p.id.equals(plan!.id)))
          .write(MonthPlansCompanion(incomeReceivedCents: Value(income)));
      plan = plan.copyWith(incomeReceivedCents: income);
    }

    return _buildView(plan, today);
  }

  Stream<MonthPlanView?> watchCurrent({
    int spaceId = AppDatabase.personalSpaceId,
  }) {
    final month = monthKey();
    return (_db.select(_db.monthPlans)
          ..where((p) => p.month.equals(month) & p.spaceId.equals(spaceId)))
        .watch()
        .asyncMap((rows) async {
      if (rows.isEmpty) return null;
      return _buildView(rows.first, DateTime.now());
    });
  }

  Future<void> setIncomeReceived(int planId, int cents) async {
    await (_db.update(_db.monthPlans)..where((p) => p.id.equals(planId)))
        .write(MonthPlansCompanion(incomeReceivedCents: Value(cents)));
  }

  Future<void> setMode(int planId, String mode) async {
    await (_db.update(_db.monthPlans)..where((p) => p.id.equals(planId)))
        .write(MonthPlansCompanion(mode: Value(mode)));
  }

  Future<void> setEnvelopePlanned({
    required int envelopeId,
    required int plannedCents,
    required String month,
  }) async {
    final env = await (_db.select(_db.planEnvelopes)
          ..where((e) => e.id.equals(envelopeId)))
        .getSingle();
    await (_db.update(_db.planEnvelopes)..where((e) => e.id.equals(envelopeId)))
        .write(PlanEnvelopesCompanion(plannedCents: Value(plannedCents)));

    // Mantener Budgets alineados (sobres variables con categoría).
    if (env.kind == 'variable' && env.categoryId != null) {
      await _upsertBudget(
        categoryId: env.categoryId!,
        month: month,
        limitCents: plannedCents,
      );
    }
  }

  Future<int> addEnvelope({
    required int planId,
    required EnvelopeKind kind,
    required String name,
    required int plannedCents,
    int? categoryId,
    int? recurringRuleId,
    int? savingsPocketId,
  }) async {
    final existing = await (_db.select(_db.planEnvelopes)
          ..where((e) => e.planId.equals(planId)))
        .get();
    final order = existing.length;
    return _db.into(_db.planEnvelopes).insert(
          PlanEnvelopesCompanion.insert(
            planId: planId,
            kind: envelopeKindToDb(kind),
            name: name,
            plannedCents: plannedCents,
            categoryId: Value(categoryId),
            recurringRuleId: Value(recurringRuleId),
            savingsPocketId: Value(savingsPocketId),
            sortOrder: Value(order),
          ),
        );
  }

  /// Mueve centavos de un sobre con sobrante (o reduce el origen) hacia uno
  /// pasado. Solo cambia montos planificados: no toca cuentas.
  Future<void> takeFromOther({
    required int fromEnvelopeId,
    required int toEnvelopeId,
    required int cents,
    required String month,
  }) async {
    if (cents <= 0) return;
    final from = await (_db.select(_db.planEnvelopes)
          ..where((e) => e.id.equals(fromEnvelopeId)))
        .getSingle();
    final to = await (_db.select(_db.planEnvelopes)
          ..where((e) => e.id.equals(toEnvelopeId)))
        .getSingle();
    if (from.planId != to.planId) return;

    final newFrom = from.plannedCents - cents;
    if (newFrom < 0) return;
    final newTo = to.plannedCents + cents;

    await _db.transaction(() async {
      await (_db.update(_db.planEnvelopes)
            ..where((e) => e.id.equals(from.id)))
          .write(PlanEnvelopesCompanion(plannedCents: Value(newFrom)));
      await (_db.update(_db.planEnvelopes)..where((e) => e.id.equals(to.id)))
          .write(PlanEnvelopesCompanion(plannedCents: Value(newTo)));
    });

    if (from.kind == 'variable' && from.categoryId != null) {
      await _upsertBudget(
        categoryId: from.categoryId!,
        month: month,
        limitCents: newFrom,
      );
    }
    if (to.kind == 'variable' && to.categoryId != null) {
      await _upsertBudget(
        categoryId: to.categoryId!,
        month: month,
        limitCents: newTo,
      );
    }
  }

  Future<void> deleteEnvelope(int id) async {
    await (_db.delete(_db.planEnvelopes)..where((e) => e.id.equals(id))).go();
  }

  Future<void> copyFromPreviousMonth({
    required MonthPlan current,
    required DateTime now,
  }) async {
    final prev = DateTime(now.year, now.month - 1);
    final prevKey = monthKey(prev);
    final old = await (_db.select(_db.monthPlans)
          ..where(
            (p) =>
                p.month.equals(prevKey) &
                p.spaceId.equals(current.spaceId ?? AppDatabase.personalSpaceId),
          ))
        .getSingleOrNull();
    if (old == null) return;

    final oldEnvs = await (_db.select(_db.planEnvelopes)
          ..where((e) => e.planId.equals(old.id))
          ..orderBy([(e) => OrderingTerm.asc(e.sortOrder)]))
        .get();
    if (oldEnvs.isEmpty) return;

    await _db.transaction(() async {
      await (_db.delete(_db.planEnvelopes)
            ..where((e) => e.planId.equals(current.id)))
          .go();
      for (final e in oldEnvs) {
        await _db.into(_db.planEnvelopes).insert(
              PlanEnvelopesCompanion.insert(
                planId: current.id,
                kind: e.kind,
                name: e.name,
                plannedCents: e.plannedCents,
                categoryId: Value(e.categoryId),
                recurringRuleId: Value(e.recurringRuleId),
                savingsPocketId: Value(e.savingsPocketId),
                rollover: Value(e.rollover),
                sortOrder: Value(e.sortOrder),
              ),
            );
        if (e.kind == 'variable' && e.categoryId != null) {
          await _upsertBudget(
            categoryId: e.categoryId!,
            month: current.month,
            limitCents: e.plannedCents,
          );
        }
      }
    });
  }

  // —— Ahorros / plazos fijos ——

  Stream<List<TermDeposit>> watchTermDeposits() {
    return (_db.select(_db.termDeposits)
          ..where((t) => t.status.equals('active'))
          ..orderBy([(t) => OrderingTerm.asc(t.startDate)]))
        .watch();
  }

  Future<int> addTermDeposit({
    required String name,
    required int capitalCents,
    required int rateBps,
    required int days,
    required DateTime startDate,
    String currency = 'BOB',
    int? accountId,
  }) {
    return _db.into(_db.termDeposits).insert(
          TermDepositsCompanion.insert(
            name: name,
            capitalCents: capitalCents,
            rateBps: rateBps,
            days: days,
            startDate: startDate,
            currency: Value(currency),
            accountId: Value(accountId),
          ),
        );
  }

  Future<void> closeTermDeposit(int id) async {
    await (_db.update(_db.termDeposits)..where((t) => t.id.equals(id))).write(
          const TermDepositsCompanion(status: Value('closed')),
        );
  }

  /// Reinicia el plazo desde hoy (renovar al vencer).
  Future<void> renewTermDeposit(int id, {DateTime? now}) async {
    final n = now ?? DateTime.now();
    await (_db.update(_db.termDeposits)..where((t) => t.id.equals(id))).write(
          TermDepositsCompanion(
            startDate: Value(DateTime(n.year, n.month, n.day).toUtc()),
            status: const Value('active'),
          ),
        );
  }

  /// Meses de colchón = chanchitos apartados (BOB) / gasto promedio 3 meses.
  /// No mezcla saldos de cuentas bancarias: el colchón de «Mi plata» es virtual.
  Future<({int savingsCents, int avgSpendCents, double months})>
      cushionMonths() async {
    var savings = 0;
    final goals = await (_db.select(_db.plannedPurchases)
          ..where(
            (p) =>
                p.status.equals('planned') &
                p.currency.equals('BOB') &
                p.kind.equals(plannedKindPiggy),
          ))
        .get();
    for (final g in goals) {
      if (g.reserved) savings += g.savedSoFar;
    }

    final now = DateTime.now();
    var spend = 0;
    for (var i = 1; i <= 3; i++) {
      final m = DateTime(now.year, now.month - i);
      spend += await _expenseBobInMonth(monthKey(m));
    }
    final avg = spend ~/ 3;
    final months = avg <= 0 ? 0.0 : savings / avg;
    return (savingsCents: savings, avgSpendCents: avg, months: months);
  }

  // —— internos ——

  Future<MonthPlanView> _buildView(MonthPlan plan, DateTime today) async {
    final envs = await (_db.select(_db.planEnvelopes)
          ..where((e) => e.planId.equals(plan.id))
          ..orderBy([(e) => OrderingTerm.asc(e.sortOrder)]))
        .get();

    final spentByCategory = await _spentByCategoryBob(plan.month);
    final views = <EnvelopeView>[
      for (final e in envs)
        EnvelopeView(
          row: e,
          spentCents: e.categoryId == null
              ? 0
              : (spentByCategory[e.categoryId!] ?? 0),
        ),
    ];

    // Ahorro depositado: aportes a la meta en el mes.
    for (var i = 0; i < views.length; i++) {
      final e = views[i];
      if (e.kind == EnvelopeKind.savings && e.row.savingsPocketId != null) {
        final deposited =
            await _goalDepositsInMonth(e.row.savingsPocketId!, plan.month);
        views[i] = EnvelopeView(row: e.row, spentCents: deposited);
      }
    }

    final amounts = [
      for (final v in views)
        EnvelopeAmounts(
          kind: v.kind,
          plannedCents: v.plannedCents,
          spentCents: v.spentCents,
        ),
    ];

    final breakdown = computePlanBreakdown(
      incomeReceivedCents: plan.incomeReceivedCents,
      carryoverCents: plan.carryoverCents,
      envelopes: amounts,
      daysLeftInclToday: daysLeftInMonth(today),
    );

    final liquid = await _liquidBob();
    final gap = planGapCents(
      liquidBalanceCents: liquid,
      toSpendCents: breakdown.toSpendCents,
      committedPendingCents: breakdown.committedCents,
      unassignedCents: breakdown.unassignedCents < 0
          ? 0
          : breakdown.unassignedCents,
    );
    final expected = await _expectedIncomeBob(today, plan.spaceId);

    return MonthPlanView(
      plan: plan,
      envelopes: views,
      breakdown: breakdown,
      gapCents: gap,
      liquidBalanceCents: liquid,
      monthLabel: monthLabelEs(today),
      expectedIncomeCents: expected,
    );
  }

  /// Promedio de gasto BOB por categoría en los últimos 3 meses cerrados.
  Future<Map<int, int>> averageSpendByCategory({DateTime? now}) async {
    final today = now ?? DateTime.now();
    final totals = <int, int>{};
    final counts = <int, int>{};
    for (var i = 1; i <= 3; i++) {
      final m = DateTime(today.year, today.month - i);
      final spent = await _spentByCategoryBob(monthKey(m));
      for (final e in spent.entries) {
        totals[e.key] = (totals[e.key] ?? 0) + e.value;
        counts[e.key] = (counts[e.key] ?? 0) + 1;
      }
    }
    return {
      for (final id in totals.keys)
        id: totals[id]! ~/ (counts[id] ?? 1),
    };
  }

  /// Aplica sugerencias: fijos se mantienen; variables → promedio 3 meses;
  /// ahorro sin monto → 10 % del ingreso; colchón sin monto → 5 %.
  Future<void> applyPaydaySuggestions(
    MonthPlanView view, {
    DateTime? now,
  }) async {
    final income = view.plan.incomeReceivedCents > 0
        ? view.plan.incomeReceivedCents
        : view.expectedIncomeCents;
    final averages = await averageSpendByCategory(now: now);
    for (final e in view.envelopes) {
      var next = e.plannedCents;
      switch (e.kind) {
        case EnvelopeKind.fixed:
          break;
        case EnvelopeKind.variable:
          if (e.row.categoryId != null && averages[e.row.categoryId!] != null) {
            next = averages[e.row.categoryId!]!;
          }
        case EnvelopeKind.savings:
          if (next <= 0 && income > 0) next = income ~/ 10;
        case EnvelopeKind.buffer:
          if (next <= 0 && income > 0) next = income ~/ 20;
      }
      if (next != e.plannedCents) {
        await setEnvelopePlanned(
          envelopeId: e.row.id,
          plannedCents: next,
          month: view.plan.month,
        );
      }
    }
  }

  /// Suma al plan un ingreso recién cobrado (ya está en movimientos).
  Future<void> refreshIncomeFromMovements(MonthPlan plan) async {
    final income = await _incomeReceivedBob(
      plan.month,
      plan.spaceId ?? AppDatabase.personalSpaceId,
    );
    await setIncomeReceived(plan.id, income);
  }

  Future<int> _expectedIncomeBob(DateTime today, int? spaceId) async {
    final accounts = await _db.select(_db.accounts).get();
    final currencyOf = {for (final a in accounts) a.id: a.currency};
    final rules = await (_db.select(_db.recurringRules)
          ..where((r) => r.active.equals(true) & r.kind.equals('income')))
        .get();
    var total = 0;
    for (final r in rules) {
      if (currencyOf[r.accountId] != 'BOB') continue;
      if (spaceId != null &&
          r.spaceId != null &&
          r.spaceId != spaceId) {
        continue;
      }
      final dates = recurringDatesLeftInMonth(r, today);
      total += r.amount * dates.length;
    }
    return total;
  }

  Future<void> _seedEnvelopes(MonthPlan plan, DateTime today) async {
    final month = plan.month;
    var order = 0;

    final recurrings = await (_db.select(_db.recurringRules)
          ..where((r) => r.active.equals(true) & r.kind.equals('expense')))
        .get();
    for (final r in recurrings) {
      final account = await (_db.select(_db.accounts)
            ..where((a) => a.id.equals(r.accountId)))
          .getSingleOrNull();
      if (account == null || account.currency != 'BOB') continue;
      await _db.into(_db.planEnvelopes).insert(
            PlanEnvelopesCompanion.insert(
              planId: plan.id,
              kind: 'fixed',
              name: r.title,
              plannedCents: r.amount,
              categoryId: Value(r.categoryId),
              recurringRuleId: Value(r.id),
              sortOrder: Value(order++),
            ),
          );
    }

    final budgets = await (_db.select(_db.budgets)
          ..where((b) => b.month.equals(month) & b.currency.equals('BOB')))
        .get();
    final cats = {
      for (final c in await _db.select(_db.categories).get()) c.id: c,
    };
    for (final b in budgets) {
      final cat = cats[b.categoryId];
      if (cat == null) continue;
      await _db.into(_db.planEnvelopes).insert(
            PlanEnvelopesCompanion.insert(
              planId: plan.id,
              kind: 'variable',
              name: cat.name,
              plannedCents: b.limitAmount,
              categoryId: Value(b.categoryId),
              sortOrder: Value(order++),
            ),
          );
    }

    final goals = await (_db.select(_db.plannedPurchases)
          ..where(
            (p) =>
                p.status.equals('planned') &
                p.reserved.equals(true) &
                p.currency.equals('BOB'),
          ))
        .get();
    for (final g in goals) {
      await _db.into(_db.planEnvelopes).insert(
            PlanEnvelopesCompanion.insert(
              planId: plan.id,
              kind: 'savings',
              name: g.name,
              plannedCents: 0,
              savingsPocketId: Value(g.id),
              sortOrder: Value(order++),
            ),
          );
    }
  }

  Future<void> _upsertBudget({
    required int categoryId,
    required String month,
    required int limitCents,
  }) async {
    final existing = await (_db.select(_db.budgets)
          ..where(
            (b) =>
                b.categoryId.equals(categoryId) &
                b.month.equals(month) &
                b.currency.equals('BOB'),
          ))
        .get();
    if (existing.isEmpty) {
      await _db.into(_db.budgets).insert(
            BudgetsCompanion.insert(
              categoryId: categoryId,
              month: month,
              currency: 'BOB',
              limitAmount: limitCents,
            ),
          );
    } else {
      await (_db.update(_db.budgets)..where((b) => b.id.equals(existing.first.id)))
          .write(BudgetsCompanion(limitAmount: Value(limitCents)));
    }
  }

  Future<int> _incomeReceivedBob(String month, int spaceId) async {
    final start = DateTime.parse('$month-01');
    final end = DateTime(start.year, start.month + 1);
    final row = await _db.customSelect(
      '''
SELECT COALESCE(SUM(t.amount), 0) AS total
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
WHERE t.kind = 'income'
  AND a.currency = 'BOB'
  AND t.date >= ? AND t.date < ?
  AND (t.space_id IS NULL OR t.space_id = ?)
''',
      variables: [
        Variable.withDateTime(start.toUtc()),
        Variable.withDateTime(end.toUtc()),
        Variable.withInt(spaceId),
      ],
      readsFrom: {_db.transactions, _db.accounts},
    ).getSingle();
    return row.read<int>('total');
  }

  Future<Map<int, int>> _spentByCategoryBob(String month) async {
    final start = DateTime.parse('$month-01');
    final end = DateTime(start.year, start.month + 1);
    final rows = await _db.customSelect(
      '''
SELECT t.category_id AS category_id, COALESCE(SUM(t.amount), 0) AS spent
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
WHERE t.kind IN ('expense', 'tab_charge')
  AND a.currency = 'BOB'
  AND t.date >= ? AND t.date < ?
  AND t.category_id IS NOT NULL
GROUP BY t.category_id
''',
      variables: [
        Variable.withDateTime(start.toUtc()),
        Variable.withDateTime(end.toUtc()),
      ],
      readsFrom: {_db.transactions, _db.accounts},
    ).get();
    return {
      for (final r in rows) r.read<int>('category_id'): r.read<int>('spent'),
    };
  }

  Future<int> _goalDepositsInMonth(int purchaseId, String month) async {
    final start = DateTime.parse('$month-01');
    final end = DateTime(start.year, start.month + 1);
    final row = await _db.customSelect(
      '''
SELECT COALESCE(SUM(amount), 0) AS total
FROM goal_contributions
WHERE purchase_id = ?
  AND date >= ? AND date < ?
''',
      variables: [
        Variable.withInt(purchaseId),
        Variable.withDateTime(start.toUtc()),
        Variable.withDateTime(end.toUtc()),
      ],
      readsFrom: {_db.goalContributions},
    ).getSingle();
    return row.read<int>('total');
  }

  Future<int> _liquidBob() async {
    final bals = await _finance.watchAccountBalances().first;
    var total = 0;
    for (final b in bals) {
      if (b.account.archived) continue;
      if (b.account.currency != 'BOB') continue;
      // Fuera del líquido del plan: cuentas con interés (ahorro) y system tab.
      if (b.account.yieldEnabled) continue;
      if (b.account.bankCode == AppDatabase.systemTabBankCode) continue;
      total += b.balance;
    }
    return total;
  }

  Future<int> _expenseBobInMonth(String month) async {
    final start = DateTime.parse('$month-01');
    final end = DateTime(start.year, start.month + 1);
    final row = await _db.customSelect(
      '''
SELECT COALESCE(SUM(t.amount), 0) AS total
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
WHERE t.kind IN ('expense', 'tab_charge')
  AND a.currency = 'BOB'
  AND t.date >= ? AND t.date < ?
''',
      variables: [
        Variable.withDateTime(start.toUtc()),
        Variable.withDateTime(end.toUtc()),
      ],
      readsFrom: {_db.transactions, _db.accounts},
    ).getSingle();
    return row.read<int>('total');
  }

  /// Consulta ligera para Hoy: null si aún no hay plan con sobres.
  Future<({int toSpendCents, int perDayCents, int limitCents, int spentCents})?>
      peekSpendable(DateTime today) async {
    final month = monthKey(today);
    final plan = await (_db.select(_db.monthPlans)
          ..where(
            (p) =>
                p.month.equals(month) &
                p.spaceId.equals(AppDatabase.personalSpaceId),
          ))
        .getSingleOrNull();
    if (plan == null) return null;
    final view = await _buildView(plan, today);
    if (!view.hasPlan) return null;
    final variables =
        view.envelopes.where((e) => e.kind == EnvelopeKind.variable);
    final limit = variables.fold<int>(0, (s, e) => s + e.plannedCents);
    final spent = variables.fold<int>(0, (s, e) => s + e.spentCents);
    return (
      toSpendCents: view.breakdown.toSpendCents,
      perDayCents: view.breakdown.perDayCents,
      limitCents: limit,
      spentCents: spent,
    );
  }

  /// Proyección de caja del mes a partir del plan y lo anotado.
  Future<CashProjection> projectMonth(
    MonthPlanView view, {
    DateTime? now,
    int floorCents = 0,
  }) async {
    final today = now ?? DateTime.now();
    final events = await _cashEventsForMonth(view, today);
    return projectCashFlow(
      startingLiquidCents: view.liquidBalanceCents,
      today: today,
      variablePerDayCents: view.breakdown.perDayCents,
      events: events,
      floorCents: floorCents,
    );
  }

  /// Cierra el plan: opcionalmente pasa sobrantes variables a un chanchito
  /// (aporte virtual) y propone el plan del mes siguiente.
  Future<void> closeMonth({
    required MonthPlanView view,
    int? chanchitoPurchaseId,
    DateTime? now,
  }) async {
    final today = now ?? DateTime.now();
    if (view.plan.status == 'closed') return;

    final surplusEnvs = view.envelopes
        .where((e) => e.kind == EnvelopeKind.variable && e.remainingCents > 0)
        .toList();
    final surplus = surplusEnvs.fold<int>(0, (s, e) => s + e.remainingCents);

    if (chanchitoPurchaseId != null && surplus > 0) {
      await BudgetPurchaseRepository(_db).addSavings(
        purchaseId: chanchitoPurchaseId,
        amount: surplus,
      );
    }

    await (_db.update(_db.monthPlans)..where((p) => p.id.equals(view.plan.id)))
        .write(
      MonthPlansCompanion(
        status: const Value('closed'),
        closedAt: Value(today.toUtc()),
      ),
    );

    // Mes siguiente: copia sobres y arrastra sobrantes con rollover=carry.
    final next = DateTime(today.year, today.month + 1, 1);
    final nextKey = monthKey(next);
    final spaceId = view.plan.spaceId ?? AppDatabase.personalSpaceId;
    var nextPlan = await (_db.select(_db.monthPlans)
          ..where((p) => p.month.equals(nextKey) & p.spaceId.equals(spaceId)))
        .getSingleOrNull();

    var carry = 0;
    for (final e in view.envelopes) {
      if (e.row.rollover == 'carry' && e.remainingCents > 0) {
        carry += e.remainingCents;
      }
    }
    // Si pasó sobrantes al chanchito, no los arrastra otra vez.
    if (chanchitoPurchaseId != null) carry = 0;

    if (nextPlan == null) {
      final id = await _db.into(_db.monthPlans).insert(
            MonthPlansCompanion.insert(
              month: nextKey,
              spaceId: Value(spaceId),
              carryoverCents: Value(carry),
              mode: Value(view.plan.mode),
            ),
          );
      nextPlan = await (_db.select(_db.monthPlans)
            ..where((p) => p.id.equals(id)))
          .getSingle();
    } else if (carry > 0) {
      await (_db.update(_db.monthPlans)..where((p) => p.id.equals(nextPlan!.id)))
          .write(MonthPlansCompanion(carryoverCents: Value(carry)));
    }

    final existingNext = await (_db.select(_db.planEnvelopes)
          ..where((e) => e.planId.equals(nextPlan!.id)))
        .get();
    if (existingNext.isEmpty) {
      for (final e in view.envelopes) {
        var planned = e.plannedCents;
        if (e.row.rollover == 'carry' &&
            e.remainingCents > 0 &&
            chanchitoPurchaseId == null) {
          planned = e.remainingCents; // arrastra solo el sobrante
        }
        await _db.into(_db.planEnvelopes).insert(
              PlanEnvelopesCompanion.insert(
                planId: nextPlan.id,
                kind: e.row.kind,
                name: e.row.name,
                plannedCents: planned,
                categoryId: Value(e.row.categoryId),
                recurringRuleId: Value(e.row.recurringRuleId),
                savingsPocketId: Value(e.row.savingsPocketId),
                rollover: Value(e.row.rollover),
                sortOrder: Value(e.row.sortOrder),
              ),
            );
        if (e.kind == EnvelopeKind.variable && e.row.categoryId != null) {
          await _upsertBudget(
            categoryId: e.row.categoryId!,
            month: nextKey,
            limitCents: planned,
          );
        }
      }
    }
  }

  Future<List<CashFlowEvent>> _cashEventsForMonth(
    MonthPlanView view,
    DateTime today,
  ) async {
    final events = <CashFlowEvent>[];
    final monthEnd = DateTime(today.year, today.month + 1, 0);
    final accounts = await _db.select(_db.accounts).get();
    final currencyOf = {for (final a in accounts) a.id: a.currency};

    // Recurrentes BOB: gastos pendientes = salida; ingresos = esperados.
    final rules = await (_db.select(_db.recurringRules)
          ..where((r) => r.active.equals(true)))
        .get();
    for (final r in rules) {
      if (currencyOf[r.accountId] != 'BOB') continue;
      final dates = recurringDatesLeftInMonth(r, today);
      for (final d in dates) {
        if (d.isAfter(monthEnd)) continue;
        if (r.kind == 'expense') {
          // Si el sobre fijo ya está gastado del todo, no proyectar de nuevo.
          final linked = view.envelopes.where(
            (e) =>
                e.kind == EnvelopeKind.fixed &&
                e.row.recurringRuleId == r.id &&
                e.remainingCents <= 0,
          );
          if (linked.isNotEmpty) continue;
          events.add(
            CashFlowEvent(
              day: d,
              cents: r.amount,
              label: r.title,
              kind: CashEventKind.fixedOut,
            ),
          );
        } else if (r.kind == 'income') {
          events.add(
            CashFlowEvent(
              day: d,
              cents: r.amount,
              label: r.title,
              kind: CashEventKind.incomeIn,
            ),
          );
        }
      }
    }

    // Préstamos abiertos con vencimiento este mes.
    final loans = await (_db.select(_db.loans)
          ..where((l) => l.status.equals('open')))
        .get();
    for (final loan in loans) {
      final due = loan.dueDate;
      if (due == null) continue;
      final local = due.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      if (day.year != today.year || day.month != today.month) continue;
      if (day.isBefore(DateTime(today.year, today.month, today.day))) continue;
      if (loan.currency != 'BOB') continue;
      // Saldo pendiente aproximado: principal − pagos.
      final paid = await _db.customSelect(
        'SELECT COALESCE(SUM(amount), 0) AS t FROM loan_payments WHERE loan_id = ?',
        variables: [Variable.withInt(loan.id)],
        readsFrom: {_db.loanPayments},
      ).getSingle();
      final left = loan.principal - paid.read<int>('t');
      if (left <= 0) continue;
      events.add(
        CashFlowEvent(
          day: day,
          cents: left,
          label: loan.person,
          kind: loan.direction == 'borrowed'
              ? CashEventKind.loanOut
              : CashEventKind.loanIn,
        ),
      );
    }

    // Fiados (Libreta): cierres con saldo este mes.
    final tabs = await (_db.select(_db.openTabs)
          ..where(
            (t) => t.archived.equals(false) & t.direction.equals('owe'),
          ))
        .get();
    for (final t in tabs) {
      if (t.currency != 'BOB') continue;
      final balRow = await _db.customSelect(
        '''
SELECT COALESCE(SUM(CASE WHEN kind = 'charge' THEN amount ELSE -amount END), 0) AS bal
FROM tab_entries WHERE tab_id = ?
''',
        variables: [Variable.withInt(t.id)],
        readsFrom: {_db.tabEntries},
      ).getSingle();
      final bal = balRow.read<int>('bal');
      if (bal <= 0) continue;
      final last = monthEnd.day;
      final closeDay = t.closingDay == 0 ? last : t.closingDay.clamp(1, last);
      final day = DateTime(today.year, today.month, closeDay);
      if (day.isBefore(DateTime(today.year, today.month, today.day))) continue;
      events.add(
        CashFlowEvent(
          day: day,
          cents: bal,
          label: 'Fiado ${t.name}',
          kind: CashEventKind.fixedOut,
        ),
      );
    }

    // Documentos del auto con costo y vencimiento este mes.
    final docs = await (_db.select(_db.vehicleDocuments)
          ..where((d) => d.archived.equals(false)))
        .get();
    for (final d in docs) {
      final cost = d.costCents;
      if (cost == null || cost <= 0) continue;
      final local = d.dueDate.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      if (day.year != today.year || day.month != today.month) continue;
      if (day.isBefore(DateTime(today.year, today.month, today.day))) continue;
      final label = (d.title != null && d.title!.trim().isNotEmpty)
          ? d.title!.trim()
          : d.kind;
      events.add(
        CashFlowEvent(
          day: day,
          cents: cost,
          label: label,
          kind: CashEventKind.fixedOut,
        ),
      );
    }

    return events;
  }
}

/// «Hoy puedes gastar» desde el plan, si hay sobres variables.
int? planDailyAllowance(MonthPlanView? view) {
  if (view == null || !view.hasPlan) return null;
  return view.breakdown.perDayCents;
}
