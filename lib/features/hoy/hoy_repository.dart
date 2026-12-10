import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/money/goal_projection.dart';
import '../dolares/fx_ledger_repository.dart';
import '../../core/money/daily_allowance.dart';
import '../agenda/data/agenda_repository.dart';
import '../cuenta/module_settings.dart';
import '../finanzas/data/budget_purchase_repository.dart';
import '../finanzas/data/finance_repository.dart';
import '../finanzas/data/loan_repository.dart';
import '../finanzas/data/recurring_repository.dart';
import '../libreta/libreta_repository.dart';
import '../mi_plata/data/month_plan_repository.dart';
import 'narrator.dart';

enum HoyDueKind { loanLent, loanBorrowed, recurringExpense, recurringIncome }

/// Algo que vence (o venció) y el usuario debe atender.
class HoyDue {
  const HoyDue({
    required this.kind,
    required this.date,
    required this.title,
    required this.cents,
    required this.currency,
    required this.refId,
    required this.overdue,
  });

  final HoyDueKind kind;

  /// Día local del vencimiento.
  final DateTime date;

  /// Persona (préstamos) o nombre de la regla (recurrentes).
  final String title;
  final int cents;
  final String currency;

  /// Id del préstamo o de la regla recurrente.
  final int refId;

  /// Venció antes de hoy.
  final bool overdue;

  bool get isLoan =>
      kind == HoyDueKind.loanLent || kind == HoyDueKind.loanBorrowed;
  bool get isRecurring => !isLoan;
  bool get isIncoming =>
      kind == HoyDueKind.loanLent || kind == HoyDueKind.recurringIncome;

  /// Pide una respuesta del usuario (una regla recurrente ya vencida o de hoy).
  bool isDueOn(DateTime day) => date == DateTime(day.year, day.month, day.day);
}

class HoyBudget {
  const HoyBudget({
    required this.limitCents,
    required this.spentCents,
    required this.daysLeft,
    required this.allowanceCents,
    this.reservedCents = 0,
  });

  /// Total de metas «apartadas» que ya se restó de [allowanceCents].
  final int reservedCents;

  final int limitCents;
  final int spentCents;
  final int daysLeft;

  /// «Hoy puedes gastar».
  final int allowanceCents;

  double get ratio =>
      limitCents <= 0 ? 0 : (spentCents / limitCents).clamp(0.0, 1.0);
  bool get over => spentCents > limitCents;
}

class HoyData {
  const HoyData({
    required this.today,
    required this.agenda,
    required this.dues,
    required this.budget,
    required this.phrases,
  });

  final DateTime today;
  final List<Event> agenda;
  final List<HoyDue> dues;
  final HoyBudget? budget;
  final List<String> phrases;

  /// Recurrentes que esperan respuesta (vencen hoy o ya vencieron).
  List<HoyDue> get pendingRecurring =>
      dues.where((d) => d.isRecurring && d.date.compareTo(today) <= 0).toList();

  bool get isEmpty =>
      agenda.isEmpty && dues.isEmpty && budget == null && phrases.isEmpty;
}

/// Lo anotado hoy, por moneda.
class DayTotals {
  const DayTotals({
    this.spent = const {},
    this.collected = const {},
    this.movements = 0,
  });

  /// Moneda → centavos gastados hoy.
  final Map<String, int> spent;

  /// Moneda → centavos cobrados hoy.
  final Map<String, int> collected;

  /// Movimientos anotados hoy; una transferencia cuenta una vez.
  final int movements;
}

/// Pantalla del cierre del día: lo de hoy, lo que vence mañana, lo pendiente
/// de confirmar y el resumen en palabras.
class CloseDayData {
  const CloseDayData({required this.hoy, required this.totals});

  final HoyData hoy;
  final DayTotals totals;

  DateTime get tomorrow =>
      DateTime(hoy.today.year, hoy.today.month, hoy.today.day + 1);

  List<HoyDue> get dueTomorrow =>
      hoy.dues.where((d) => d.date == tomorrow).toList();

  List<HoyDue> get pending => hoy.pendingRecurring;
}

/// Arma la pantalla «Hoy» con consultas agregadas (sin traer todos los
/// movimientos a Dart).
class HoyRepository {
  HoyRepository(this._db, {this.spaceId, this.fxRateE4});

  /// Tipo de cambio guardado (Bs por USD × 10.000) para valorar el libro de
  /// dólares; nulo si no hay.
  final int? fxRateE4;

  final AppDatabase _db;

  /// Espacio activo (nulo = «Todo»). Filtra movimientos, presupuesto gastado y
  /// recurrentes. Los préstamos no tienen espacio y salen siempre.
  final int? spaceId;

  String get _spaceSql => spaceId == null ? '' : 'AND t.space_id = ?';
  List<Variable> get _spaceVars =>
      spaceId == null ? const [] : [Variable.withInt(spaceId!)];

  /// Se vuelve a calcular cuando cambia cualquier tabla que alimenta «Hoy».
  Stream<HoyData> watch({DateTime Function()? clock}) {
    final now = clock ?? DateTime.now;
    return _db
        .customSelect(
          'SELECT 1 AS x',
          readsFrom: {
            _db.transactions,
            _db.accounts,
            _db.categories,
            _db.loans,
            _db.loanPayments,
            _db.recurringRules,
            _db.events,
            _db.budgets,
            _db.plannedPurchases,
            _db.goalContributions,
            _db.fxLots,
          },
        )
        .watch()
        .asyncMap((_) => load(now()));
  }

  Stream<CloseDayData> watchCloseDay({DateTime Function()? clock}) {
    final now = clock ?? DateTime.now;
    return watch(clock: now).asyncMap(
      (hoy) async => CloseDayData(hoy: hoy, totals: await dayTotals(now())),
    );
  }

  Future<DayTotals> dayTotals(DateTime now) async {
    final from = DateTime(now.year, now.month, now.day).toUtc();
    final to = DateTime(now.year, now.month, now.day + 1).toUtc();
    final rows = await _db
        .customSelect(
          '''
SELECT a.currency AS currency, t.kind AS kind, SUM(t.amount) AS total
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
WHERE t.kind IN ('income','expense','tab_charge') AND t.date >= ? AND t.date < ?
  $_spaceSql
GROUP BY a.currency, t.kind
''',
          variables: [
            Variable.withDateTime(from),
            Variable.withDateTime(to),
            ..._spaceVars,
          ],
          readsFrom: {_db.transactions, _db.accounts},
        )
        .get();
    final spent = <String, int>{};
    final collected = <String, int>{};
    for (final r in rows) {
      final kind = r.read<String>('kind');
      final cur = r.read<String>('currency');
      final total = r.read<int>('total');
      if (kind == 'income') {
        collected[cur] = (collected[cur] ?? 0) + total;
      } else {
        spent[cur] = (spent[cur] ?? 0) + total;
      }
    }
    // Igual que el aviso: una transferencia cuenta una vez.
    final count = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM transactions t '
          "WHERE t.date >= ? AND t.date < ? AND t.kind != 'transfer_in' "
          '$_spaceSql',
          variables: [
            Variable.withDateTime(from),
            Variable.withDateTime(to),
            ..._spaceVars,
          ],
          readsFrom: {_db.transactions},
        )
        .getSingle();
    return DayTotals(
      spent: spent,
      collected: collected,
      movements: count.read<int>('c'),
    );
  }

  Future<HoyData> load(DateTime now) async {
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);

    // —— Agenda de hoy ——
    // Los vencimientos de préstamos ya salen en «Dinero que vence».
    final events = await _db.select(_db.events).get();
    final agenda = eventsOnDay(
      events,
      today,
    ).where((e) => !e.done && e.sourceType != 'loan').toList();

    // —— Dinero que vence ——
    final dues = <HoyDue>[];
    dues.addAll(await _loanDues(now, today, tomorrow));

    final accounts = await _db.select(_db.accounts).get();
    final currencyOf = {for (final a in accounts) a.id: a.currency};
    final rules =
        await (_db.select(_db.recurringRules)
              ..where((r) => r.active.equals(true))
              ..where(
                (r) => spaceId == null
                    ? const Constant(true)
                    : r.spaceId.equals(spaceId!),
              ))
            .get();
    for (final r in rules) {
      final pending = recurringIsPending(r, today);
      if (!pending && !recurringDueTomorrow(r, today)) continue;
      final date = DateTime(
        r.nextDue.toLocal().year,
        r.nextDue.toLocal().month,
        r.nextDue.toLocal().day,
      );
      dues.add(
        HoyDue(
          kind: r.kind == 'income'
              ? HoyDueKind.recurringIncome
              : HoyDueKind.recurringExpense,
          date: date,
          title: r.title,
          cents: r.amount,
          currency: currencyOf[r.accountId] ?? 'BOB',
          refId: r.id,
          overdue: date.isBefore(today),
        ),
      );
    }
    dues.sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0
          ? c
          : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

    // —— Presupuesto / plan del mes (solo en Bs) ——
    final month = BudgetPurchaseRepository.monthKey(now);
    final daysLeft = daysLeftInMonth(today);
    final reserved =
        await BudgetPurchaseRepository(_db).reservedForGoalsCents();
    HoyBudget? budget;

    // Si hay «Mi plata» armado, «Hoy puedes gastar» sale del plan.
    final planPeek = await MonthPlanRepository(
      _db,
      FinanceRepository(_db),
    ).peekSpendable(today);
    if (planPeek != null) {
      budget = HoyBudget(
        reservedCents: reserved,
        limitCents: planPeek.limitCents,
        spentCents: planPeek.spentCents,
        daysLeft: daysLeft,
        allowanceCents: planPeek.perDayCents,
      );
    } else {
      final progress = await BudgetPurchaseRepository(
        _db,
      ).watchBudgetsForMonth(month, spaceId: spaceId).first;
      final bob = progress.where((p) => p.budget.currency == 'BOB').toList();
      if (bob.isNotEmpty) {
        final limit = bob.fold<int>(0, (s, p) => s + p.budget.limitAmount);
        final spent = bob.fold<int>(0, (s, p) => s + p.spent);
        final budgeted = {for (final p in bob) p.budget.categoryId};
        var pendingFixed = 0;
        for (final r in rules) {
          if (r.kind != 'expense') continue;
          if (currencyOf[r.accountId] != 'BOB') continue;
          if (r.categoryId == null || !budgeted.contains(r.categoryId)) {
            continue;
          }
          pendingFixed +=
              r.amount * recurringDatesLeftInMonth(r, today).length;
        }
        budget = HoyBudget(
          reservedCents: reserved,
          limitCents: limit,
          spentCents: spent,
          daysLeft: daysLeft,
          allowanceCents: dailyAllowanceCents(
            monthlyBudgetCents: limit,
            spentThisMonthCents: spent,
            pendingFixedCents: pendingFixed,
            reservedForGoalsCents: reserved,
            daysLeftInclToday: daysLeft,
          ),
        );
      }
    }

    // —— Resumen en palabras ——
    final monthStart = DateTime(now.year, now.month).toUtc();
    final monthEnd = DateTime(now.year, now.month + 1).toUtc();
    final topRows = await _db
        .customSelect(
          '''
SELECT c.name AS name, SUM(t.amount) AS total
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
INNER JOIN categories c ON c.id = t.category_id
WHERE t.kind IN ('expense', 'tab_charge') AND a.currency = 'BOB'
  AND t.date >= ? AND t.date < ?
  $_spaceSql
GROUP BY t.category_id
ORDER BY total DESC
LIMIT 2
''',
          variables: [
            Variable.withDateTime(monthStart),
            Variable.withDateTime(monthEnd),
            ..._spaceVars,
          ],
          readsFrom: {_db.transactions, _db.accounts, _db.categories},
        )
        .get();

    final goal = await BudgetPurchaseRepository(_db).soonestGoal(now);
    NarratorFx? fx;
    if (fxRateE4 != null) {
      final s = await FxLedgerRepository(_db).summary('USD', fxRateE4);
      if (s.knownCostCents > 0 && s.valueBobCents != null) {
        fx = NarratorFx(
          usdCents: s.knownCostCents,
          costBobCents: s.costBobCents,
          valueBobCents: s.valueBobCents!,
        );
      }
    }
    final phrases = narrate(
      NarratorInput(
        fx: fx,
        goal: goal == null
            ? null
            : NarratorGoal(name: goal.name, monthLabel: goalMonthLabel(goal.date, now)),
        topCategories: [
          for (final r in topRows)
            NarratorCategory(r.read<String>('name'), r.read<int>('total')),
        ],
        budget: budget == null
            ? null
            : NarratorBudget(
                limitCents: budget.limitCents,
                spentCents: budget.spentCents,
                daysLeft: budget.daysLeft,
              ),
        loansDueTomorrow: [
          for (final d in dues)
            if (d.isLoan && d.date == tomorrow)
              NarratorLoanDue(
                lent: d.kind == HoyDueKind.loanLent,
                person: d.title,
                cents: d.cents,
                currency: d.currency,
              ),
        ],
        tabsClosingTomorrow: await _tabsClosingOn(tomorrow),
      ),
    );

    return HoyData(
      today: today,
      agenda: agenda,
      dues: dues,
      budget: budget,
      phrases: phrases,
    );
  }

  /// Préstamos abiertos que vencen mañana, hoy o ya vencieron, con lo que falta.
  Future<List<HoyDue>> _loanDues(
    DateTime now,
    DateTime today,
    DateTime tomorrow,
  ) async {
    final until = DateTime(now.year, now.month, now.day + 2).toUtc();
    final loans =
        await (_db.select(_db.loans)..where(
              (l) =>
                  l.status.isNotValue('closed') &
                  l.dueDate.isNotNull() &
                  l.dueDate.isSmallerThanValue(until),
            ))
            .get();
    if (loans.isEmpty) return const [];

    final paidRows = await _db
        .customSelect(
          'SELECT loan_id AS loan_id, COALESCE(SUM(amount), 0) AS paid '
          'FROM loan_payments GROUP BY loan_id',
          readsFrom: {_db.loanPayments},
        )
        .get();
    final paid = {
      for (final r in paidRows) r.read<int>('loan_id'): r.read<int>('paid'),
    };

    final out = <HoyDue>[];
    for (final l in loans) {
      final remaining = loanTotalOwed(l, now) - (paid[l.id] ?? 0);
      if (remaining <= 0) continue;
      final local = l.dueDate!.toLocal();
      final date = DateTime(local.year, local.month, local.day);
      out.add(
        HoyDue(
          kind: l.direction == 'lent'
              ? HoyDueKind.loanLent
              : HoyDueKind.loanBorrowed,
          date: date,
          title: l.person,
          cents: remaining,
          currency: l.currency,
          refId: l.id,
          overdue: date.isBefore(today),
        ),
      );
    }
    return out;
  }

  Future<List<NarratorTabClosing>> _tabsClosingOn(DateTime day) async {
    if (!await ModuleSettings.isLibretaEnabled()) return const [];
    final repo = LibretaRepository(_db);
    final tabs = await (_db.select(_db.openTabs)
          ..where(
            (t) => t.archived.equals(false) & t.direction.equals('owe'),
          ))
        .get();
    final out = <NarratorTabClosing>[];
    final last = DateTime(day.year, day.month + 1, 0).day;
    for (final t in tabs) {
      final closeDay = t.closingDay == 0 ? last : t.closingDay.clamp(1, last);
      if (closeDay != day.day) continue;
      final bal = await repo.tabBalanceCents(t.id);
      if (bal <= 0) continue;
      out.add(
        NarratorTabClosing(
          name: t.name,
          cents: bal,
          currency: t.currency,
        ),
      );
    }
    return out;
  }
}
