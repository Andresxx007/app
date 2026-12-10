import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/db/database.dart';
import '../../core/money/fx_service.dart';
import '../../core/money/month_plan_math.dart';
import '../../core/notifications/money_reminders.dart';
import '../../core/notifications/notification_service.dart';
import '../cuenta/module_settings.dart';
import '../finanzas/data/budget_purchase_repository.dart';
import '../finanzas/data/loan_repository.dart';
import '../garaje/garaje_repository.dart';
import '../libreta/libreta_repository.dart';
import 'close_day_settings.dart';

/// Programa los avisos de dinero en el teléfono y lleva la cuenta diaria.
///
/// Lo que ya se programó se guarda en `shared_preferences` (clave → hora), así
/// al reprogramar se cancela solo lo que dejó de corresponder (préstamo pagado,
/// regla cambiada o pausada, pago registrado u omitido) y nunca se borra de la
/// bandeja un aviso que ya llegó.
class MoneyReminderService {
  MoneyReminderService(
    this._db,
    this._notifications, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final NotificationService? _notifications;
  final DateTime Function() _clock;

  static const _kScheduled = 'money_scheduled_v1';
  static const _kToday = 'money_today_v1';
  static const _kImmediate = 'money_immediate_v1';
  static const _kBudgetSent = 'money_budget_sent_v1';
  static const _kFxFire = 'money_fx_fire_v1';
  static const _kInitialized = 'money_initialized_v1';
  static const _kFxPreference = 'finance_fx_preference';

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, int> _readMap(SharedPreferences p, String key) {
    final raw = p.getString(key);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, v as int));
    } catch (_) {
      return {};
    }
  }

  /// Avisos inmediatos de hoy (presupuesto).
  int _immediateToday(SharedPreferences p, DateTime now) {
    final m = _readMap(p, _kImmediate);
    return m[_ymd(now)] ?? 0;
  }

  /// Programados de hoy cuya hora ya pasó (ya llegaron).
  int _firedToday(SharedPreferences p, DateTime now) {
    final raw = p.getString(_kToday);
    if (raw == null) return 0;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (j['day'] != _ymd(now)) return 0;
      final entries = (j['entries'] as Map<String, dynamic>);
      return entries.values
          .where((v) => (v as int) <= now.millisecondsSinceEpoch)
          .length;
    } catch (_) {
      return 0;
    }
  }

  /// Programados de hoy que todavía no llegaron.
  int _pendingToday(SharedPreferences p, DateTime now) {
    final today = _ymd(now);
    return _readMap(p, _kScheduled).values.where((ms) {
      final at = DateTime.fromMillisecondsSinceEpoch(ms);
      return _ymd(at) == today && at.isAfter(now);
    }).length;
  }

  /// Avisos de dinero de hoy, contando todos (para Salud de alarmas y pruebas).
  Future<int> sentOrPendingToday() async {
    final p = await SharedPreferences.getInstance();
    final now = _clock();
    return _immediateToday(p, now) + _firedToday(p, now) + _pendingToday(p, now);
  }

  /// Cuántos avisos quedan programados (próximos 14 días).
  Future<int> scheduledCount() async {
    final p = await SharedPreferences.getInstance();
    final now = _clock();
    return _readMap(p, _kScheduled)
        .values
        .where((ms) => DateTime.fromMillisecondsSinceEpoch(ms).isAfter(now))
        .length;
  }

  Future<void> _ready() async {
    final n = _notifications;
    if (n == null) return;
    await n.whenInitialized.timeout(
      const Duration(seconds: 10),
      onTimeout: () {},
    );
  }

  // —— Datos ——

  Future<List<MoneyLoanInfo>> _loans(DateTime now) async {
    final until = DateTime(now.year, now.month, now.day + moneyPlanDays + 2).toUtc();
    final loans = await (_db.select(_db.loans)
          ..where(
            (l) =>
                l.status.isNotValue('closed') &
                l.dueDate.isNotNull() &
                l.dueDate.isSmallerThanValue(until),
          ))
        .get();
    if (loans.isEmpty) return const [];
    final paidRows = await _db.customSelect(
      'SELECT loan_id AS loan_id, COALESCE(SUM(amount), 0) AS paid '
      'FROM loan_payments GROUP BY loan_id',
      readsFrom: {_db.loanPayments},
    ).get();
    final paid = {
      for (final r in paidRows) r.read<int>('loan_id'): r.read<int>('paid'),
    };
    return [
      for (final l in loans)
        MoneyLoanInfo(
          id: l.id,
          person: l.person,
          lent: l.direction == 'lent',
          dueDay: l.dueDate!.toLocal(),
          remainingCents: loanTotalOwed(l, now) - (paid[l.id] ?? 0),
          currency: l.currency,
        ),
    ];
  }

  /// Rondas de pasanaku con algo pendiente en los próximos días.
  Future<List<MoneyPasanakuRound>> _pasanaku(DateTime now) async {
    final until =
        DateTime(now.year, now.month, now.day + moneyPlanDays + 2).toUtc();
    final groups = await (_db.select(_db.pasanakuGroups)
          ..where((g) => g.archived.equals(false)))
        .get();
    if (groups.isEmpty) return const [];
    final out = <MoneyPasanakuRound>[];
    for (final g in groups) {
      final rounds = await (_db.select(_db.pasanakuRounds)
            ..where(
              (r) =>
                  r.groupId.equals(g.id) & r.date.isSmallerThanValue(until),
            ))
          .get();
      for (final r in rounds) {
        final mine = r.roundNumber == g.myTurn;
        final collectPending = mine && !r.collected;
        if (r.paid && !collectPending) continue;
        out.add(
          MoneyPasanakuRound(
            groupId: g.id,
            groupName: g.name,
            round: r.roundNumber,
            day: r.date.toLocal(),
            quotaCents: g.quotaCents,
            currency: g.currency,
            quotaPending: !r.paid,
            collectCents:
                collectPending ? g.quotaCents * g.participants : null,
          ),
        );
      }
    }
    return out;
  }

  Future<List<MoneyRuleInfo>> _rules() async {    final accounts = await _db.select(_db.accounts).get();
    final currencyOf = {for (final a in accounts) a.id: a.currency};
    final rules = await (_db.select(_db.recurringRules)
          ..where((r) => r.active.equals(true)))
        .get();
    return [
      for (final r in rules)
        MoneyRuleInfo(
          id: r.id,
          title: r.title,
          income: r.kind == 'income',
          nextDueDay: r.nextDue.toLocal(),
          cents: r.amount,
          currency: currencyOf[r.accountId] ?? 'BOB',
          remind: r.remind,
          active: r.active,
        ),
    ];
  }

  Future<bool> _hasUsd() async {
    final row = await _db.customSelect(
      '''
SELECT COALESCE(SUM(balance), 0) AS total FROM (
  SELECT a.initial_balance + COALESCE(SUM(
    CASE
      WHEN t.kind IN ('income','transfer_in','loan_in','invest_in') THEN t.amount
      WHEN t.kind = 'tab_charge' THEN 0
      ELSE -t.amount
    END), 0) AS balance
  FROM accounts a
  LEFT JOIN transactions t ON t.account_id = a.id
  WHERE a.archived = 0 AND a.currency = 'USD'
    AND (a.bank_code IS NULL OR a.bank_code != 'system_tab')
  GROUP BY a.id
) WHERE balance > 0
''',
      readsFrom: {_db.accounts, _db.transactions},
    ).getSingle();
    return row.read<int>('total') > 0;
  }

  /// Movimientos anotados hoy (una transferencia cuenta una vez).
  Future<int> movementsToday(DateTime now) async {
    final start = DateTime(now.year, now.month, now.day).toUtc();
    final end = DateTime(now.year, now.month, now.day + 1).toUtc();
    final row = await _db.customSelect(
      "SELECT COUNT(*) AS c FROM transactions "
      "WHERE date >= ? AND date < ? AND kind != 'transfer_in'",
      variables: [Variable.withDateTime(start), Variable.withDateTime(end)],
      readsFrom: {_db.transactions},
    ).getSingle();
    return row.read<int>('c');
  }

  Future<DateTime?> _fxFireAt(SharedPreferences p, DateTime now) async {
    final rates = await FxService(_db).currentRates();
    final pref = p.getString(_kFxPreference) == 'parallel' ? 'parallel' : 'official';
    final kind = rates.activeKind(pref);
    final stored = p.getInt(_kFxFire);
    final storedAt =
        stored == null ? null : DateTime.fromMillisecondsSinceEpoch(stored);
    return nextFxNoticeAt(
      hasUsd: await _hasUsd(),
      rateUpdatedAt: kind == null ? null : rates.updatedAt(kind),
      now: now,
      lastNoticeAt: storedAt != null && !storedAt.isAfter(now) ? storedAt : null,
      pendingFireAt: storedAt != null && storedAt.isAfter(now) ? storedAt : null,
    );
  }

  Future<List<MoneyTabClosing>> _tabs(DateTime now) async {
    if (!await ModuleSettings.isLibretaEnabled()) return const [];
    final today = DateTime(now.year, now.month, now.day);
    final horizon = DateTime(today.year, today.month, today.day + moneyPlanDays);
    final repo = LibretaRepository(_db);
    final tabs = await (_db.select(_db.openTabs)
          ..where(
            (t) => t.archived.equals(false) & t.direction.equals('owe'),
          ))
        .get();
    final out = <MoneyTabClosing>[];
    for (final t in tabs) {
      final bal = await repo.tabBalanceCents(t.id);
      if (bal <= 0) continue;
      // Cierre de este mes y del siguiente (por si estamos cerca de fin de mes).
      for (final monthOffset in const [0, 1]) {
        final probe = DateTime(today.year, today.month + monthOffset, 1);
        final last = DateTime(probe.year, probe.month + 1, 0).day;
        final day = t.closingDay == 0 ? last : t.closingDay.clamp(1, last);
        final close = DateTime(probe.year, probe.month, day);
        if (!close.isBefore(today) && close.isBefore(horizon)) {
          out.add(
            MoneyTabClosing(
              id: t.id,
              name: t.name,
              closingDay: close,
              balanceCents: bal,
              currency: t.currency,
            ),
          );
          break;
        }
      }
    }
    return out;
  }

  Future<List<MoneyVehicleDoc>> _vehicleDocs(DateTime now) async {
    if (!await ModuleSettings.isGarajeEnabled()) return const [];
    final repo = GarajeRepository(_db);
    final docs = await repo.allOpenDocuments();
    final out = <MoneyVehicleDoc>[];
    for (final d in docs) {
      final v = await repo.getVehicle(d.vehicleId);
      if (v == null || v.archived) continue;
      final label = (d.title != null && d.title!.trim().isNotEmpty)
          ? d.title!.trim()
          : documentKindLabel(d.kind);
      out.add(
        MoneyVehicleDoc(
          id: d.id,
          label: label,
          vehicleName: v.name,
          dueDay: d.dueDate.toLocal(),
          remindDays: GarajeRepository.parseRemindDays(d.remindDays),
        ),
      );
    }
    return out;
  }

  Future<List<MoneyServiceDue>> _services(DateTime now) async {
    if (!await ModuleSettings.isGarajeEnabled()) return const [];
    final repo = GarajeRepository(_db);
    final vehicles = await repo.watchVehicles().first;
    final today = DateTime(now.year, now.month, now.day);
    final out = <MoneyServiceDue>[];
    for (final v in vehicles) {
      final tasks = await repo.watchTasks(v.id).first;
      if (tasks.isEmpty) continue;
      final odo = await repo.currentOdometerKm(v.id);
      final pace = await repo.kmPerDay(v.id);
      final dues = repo.taskDueInfos(tasks, odo, kmPerDay: pace, now: today);
      for (final d in dues) {
        // Aviso si faltan ≤500 km o ≤14 días, o ya venció.
        final kmSoon = d.kmLeft != null && d.kmLeft! <= 500;
        final daySoon = d.daysLeft != null && d.daysLeft! <= 14;
        if (!d.overdue && !kmSoon && !daySoon) continue;
        final fire = d.overdue || (d.daysLeft != null && d.daysLeft! <= 0)
            ? today
            : (d.daysLeft != null && d.daysLeft! <= 1
                ? today
                : DateTime(today.year, today.month, today.day + 1));
        out.add(
          MoneyServiceDue(
            taskId: d.task.id,
            taskName: d.task.name,
            vehicleName: v.name,
            fireDay: fire,
            kmLeft: d.kmLeft,
          ),
        );
      }
    }
    return out;
  }

  Future<List<MoneyTermDeposit>> _termDeposits(DateTime now) async {
    final rows = await (_db.select(_db.termDeposits)
          ..where((t) => t.status.equals('active')))
        .get();
    final out = <MoneyTermDeposit>[];
    for (final t in rows) {
      final start = t.startDate.toLocal();
      final mature = DateTime(start.year, start.month, start.day + t.days);
      final interest = termDepositInterestCents(
        capitalCents: t.capitalCents,
        rateBps: t.rateBps,
        days: t.days,
      );
      out.add(
        MoneyTermDeposit(
          id: t.id,
          name: t.name,
          matureDay: mature,
          payoutCents: t.capitalCents + interest,
          currency: t.currency,
        ),
      );
    }
    return out;
  }

  Future<MoneyPlanInput> loadInput(SharedPreferences p, DateTime now) async {
    final close = CloseDaySettings.read(p);
    return MoneyPlanInput(
      loans: await _loans(now),
      rules: await _rules(),
      pasanaku: await _pasanaku(now),
      tabs: await _tabs(now),
      vehicleDocs: await _vehicleDocs(now),
      services: await _services(now),
      termDeposits: await _termDeposits(now),
      fxFireAt: await _fxFireAt(p, now),
      closeDay: close.enabled
          ? MoneyCloseDay(
              hour: close.hour,
              minute: close.minute,
              movementsToday: await movementsToday(now),
            )
          : null,
    );
  }

  Future<List<MoneyBudgetState>> _budgetStates(DateTime now) async {
    final month = BudgetPurchaseRepository.monthKey(now);
    final progress =
        await BudgetPurchaseRepository(_db).watchBudgetsForMonth(month).first;
    return [
      for (final b in progress)
        MoneyBudgetState(
          categoryId: b.category.id,
          categoryName: b.category.name,
          limitCents: b.budget.limitAmount,
          spentCents: b.spent,
          currency: b.budget.currency,
        ),
    ];
  }

  // —— Acciones ——

  /// La primera vez solo anota lo que ya estaba cruzado (sin avisar de golpe).
  Future<void> _initializeOnce(SharedPreferences p, DateTime now) async {
    if (p.getBool(_kInitialized) == true) return;
    final month = BudgetPurchaseRepository.monthKey(now);
    final sent = (p.getStringList(_kBudgetSent) ?? const []).toSet();
    for (final a in budgetAlertsToSend(await _budgetStates(now), month, sent)) {
      sent.addAll(a.markKeys);
    }
    await p.setStringList(_kBudgetSent, sent.toList());
    await p.setBool(_kInitialized, true);
  }

  /// Avisos de presupuesto al cruzar 80 % o 100 % (al guardar un gasto).
  /// Cuentan dentro del tope diario; si ya no caben, no salen.
  Future<int> checkBudgets() async {
    await _ready();
    final p = await SharedPreferences.getInstance();
    final now = _clock();
    await _initializeOnce(p, now);
    final month = BudgetPurchaseRepository.monthKey(now);
    final sent = (p.getStringList(_kBudgetSent) ?? const []).toSet();
    final alerts = budgetAlertsToSend(await _budgetStates(now), month, sent);
    var shown = 0;
    for (final a in alerts) {
      sent.addAll(a.markKeys);
      final used = _immediateToday(p, now) + _firedToday(p, now) + _pendingToday(p, now);
      if (used >= moneyDailyCap) continue;
      await _notifications?.showMoney(
        id: moneyNotificationId(a.key),
        title: a.title,
        payload: moneyPayload,
      );
      final m = _readMap(p, _kImmediate)
        ..removeWhere((k, _) => k != _ymd(now));
      m[_ymd(now)] = (m[_ymd(now)] ?? 0) + 1;
      await p.setString(_kImmediate, jsonEncode(m));
      shown++;
    }
    await p.setStringList(_kBudgetSent, sent.toList());
    return shown;
  }

  /// Rehace el plan de 14 días y lo deja programado en el teléfono.
  Future<List<MoneyReminder>> refresh() async {
    await _ready();
    final p = await SharedPreferences.getInstance();
    final now = _clock();
    await _initializeOnce(p, now);

    final used = _immediateToday(p, now) + _firedToday(p, now);
    final plan = buildMoneyPlan(await loadInput(p, now), now, usedToday: used);

    final old = _readMap(p, _kScheduled);
    final next = {for (final r in plan) r.key: r.fireAt.millisecondsSinceEpoch};
    for (final e in old.entries) {
      if (next.containsKey(e.key)) continue;
      // Solo se cancela lo que todavía no llegó.
      if (DateTime.fromMillisecondsSinceEpoch(e.value).isAfter(now)) {
        await _notifications?.cancelId(moneyNotificationId(e.key));
      }
    }
    for (final r in plan) {
      await _notifications?.scheduleMoney(
        id: moneyNotificationId(r.key),
        when: r.fireAt,
        title: r.title,
        body: r.body,
        payload: r.payload,
      );
    }
    await p.setString(_kScheduled, jsonEncode(next));

    // Lo de hoy: lo que ya llegó más lo que queda programado.
    final today = _ymd(now);
    final entries = <String, int>{};
    final raw = p.getString(_kToday);
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        if (j['day'] == today) {
          (j['entries'] as Map<String, dynamic>).forEach((k, v) {
            if ((v as int) <= now.millisecondsSinceEpoch) entries[k] = v;
          });
        }
      } catch (_) {}
    }
    for (final r in plan) {
      if (_ymd(r.fireAt) == today) entries[r.key] = r.fireAt.millisecondsSinceEpoch;
    }
    await p.setString(_kToday, jsonEncode({'day': today, 'entries': entries}));

    for (final r in plan) {
      if (r.key.startsWith('fx:stale:')) {
        await p.setInt(_kFxFire, r.fireAt.millisecondsSinceEpoch);
      }
    }
    return plan;
  }
}

/// Reprograma los avisos de dinero cuando cambia algo que los alimenta
/// (agrupando cambios seguidos) y al volver a la app.
class MoneyReminderSync {
  MoneyReminderSync(this._db, this._service);

  final AppDatabase _db;
  final MoneyReminderService _service;
  StreamSubscription<void>? _sub;
  Timer? _debounce;
  Future<void>? _running;

  bool get started => _sub != null;

  void start() {
    if (_sub != null) return;
    _sub = _db
        .customSelect(
          'SELECT 1 AS x',
          readsFrom: {
            _db.transactions,
            _db.accounts,
            _db.loans,
            _db.loanPayments,
            _db.recurringRules,
            _db.budgets,
            _db.exchangeRates,
            _db.pasanakuGroups,
            _db.pasanakuRounds,
          },
        )
        .watch()
        .listen((_) => schedule());
  }

  void schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), run);
  }

  /// Corre ya (al abrir o volver a la app).
  Future<void> run() {
    return _running ??= _run().whenComplete(() => _running = null);
  }

  Future<void> _run() async {
    try {
      await _service.checkBudgets();
      await _service.refresh();
    } catch (_) {
      // Sin avisos esta vez; se reintenta en el próximo cambio o al volver.
    }
  }

  void stop() {
    _debounce?.cancel();
    _debounce = null;
    _sub?.cancel();
    _sub = null;
  }
}
