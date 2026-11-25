import 'package:drift/drift.dart';
import 'package:intl/intl.dart';

import '../../../core/db/database.dart';
import '../../../core/money/goal_projection.dart';
import '../../../core/notifications/notification_service.dart';

class BudgetProgress {
  const BudgetProgress({
    required this.budget,
    required this.category,
    required this.spent,
  });

  final Budget budget;
  final Category category;
  final int spent;

  double get ratio =>
      budget.limitAmount <= 0 ? 0 : (spent / budget.limitAmount).clamp(0, 2);

  bool get warn80 => ratio >= 0.8 && ratio < 1;
  bool get over => ratio >= 1;
}

/// Parte de una meta «apartada» que se resta de «Hoy puedes gastar»: lo
/// ahorrado que no salió de ninguna cuenta (aportes virtuales o anteriores a
/// la 1.7). Lo que ya salió de una cuenta como gasto no se cuenta dos veces.
int goalReservedCents({required int savedCents, required int takenFromAccountsCents}) {
  final v = savedCents - takenFromAccountsCents;
  return v < 0 ? 0 : v;
}

class PurchaseView {
  const PurchaseView(
    this.purchase, {
    this.phrase,
    this.reservedCents = 0,
    this.contributionCount = 0,
  });

  final PlannedPurchase purchase;

  /// «A este ritmo llegas en marzo.»; nulo si no hay aportes.
  final String? phrase;

  /// Lo que esta meta resta de «Hoy puedes gastar» (0 si no está apartada).
  final int reservedCents;
  final int contributionCount;

  double get progress => purchase.targetPrice <= 0
      ? 0
      : (purchase.savedSoFar / purchase.targetPrice).clamp(0, 1);

  int get remaining {
    final rem = purchase.targetPrice - purchase.savedSoFar;
    return rem < 0 ? 0 : rem;
  }
}

class BudgetPurchaseRepository {
  BudgetPurchaseRepository(this._db, [this._notifications]);

  final AppDatabase _db;
  final NotificationService? _notifications;

  static String monthKey([DateTime? d]) {
    final x = d ?? DateTime.now();
    return DateFormat('yyyy-MM').format(x);
  }

  Stream<List<BudgetProgress>> watchBudgetsForMonth(
    String month, {
    int? spaceId,
  }) {
    return (_db.select(
      _db.budgets,
    )..where((b) => b.month.equals(month))).watch().asyncMap((budgets) async {
      if (budgets.isEmpty) return const <BudgetProgress>[];
      final cats = await _db.select(_db.categories).get();
      final catMap = {for (final c in cats) c.id: c};
      final start = DateTime.parse('$month-01').toUtc();
      final end = DateTime(start.year, start.month + 1).toUtc();
      final spentRows = await _db
          .customSelect(
            '''
SELECT t.category_id AS category_id, a.currency AS currency,
       COALESCE(SUM(t.amount), 0) AS spent
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
WHERE t.kind = 'expense'
  AND t.date >= ? AND t.date < ?
  AND t.category_id IS NOT NULL
  ${spaceId == null ? '' : 'AND t.space_id = ?'}
GROUP BY t.category_id, a.currency
''',
            variables: [
              Variable.withDateTime(start),
              Variable.withDateTime(end),
              if (spaceId != null) Variable.withInt(spaceId),
            ],
            readsFrom: {_db.transactions, _db.accounts},
          )
          .get();
      final spentMap = <(int, String), int>{
        for (final r in spentRows)
          (r.read<int>('category_id'), r.read<String>('currency')): r.read<int>(
            'spent',
          ),
      };

      return [
        for (final b in budgets)
          if (catMap[b.categoryId] != null)
            BudgetProgress(
              budget: b,
              category: catMap[b.categoryId]!,
              spent: spentMap[(b.categoryId, b.currency)] ?? 0,
            ),
      ]..sort((a, b) => b.ratio.compareTo(a.ratio));
    });
  }

  Future<int> upsertBudget({
    required int categoryId,
    required String month,
    required String currency,
    required int limitAmount,
    int? id,
  }) async {
    if (id != null) {
      await (_db.update(_db.budgets)..where((b) => b.id.equals(id))).write(
        BudgetsCompanion(
          categoryId: Value(categoryId),
          month: Value(month),
          currency: Value(currency),
          limitAmount: Value(limitAmount),
        ),
      );
      return id;
    }
    final existing =
        await (_db.select(_db.budgets)
              ..where((b) => b.categoryId.equals(categoryId))
              ..where((b) => b.month.equals(month)))
            .getSingleOrNull();
    if (existing != null) {
      await (_db.update(_db.budgets)..where((b) => b.id.equals(existing.id)))
          .write(BudgetsCompanion(limitAmount: Value(limitAmount)));
      return existing.id;
    }
    return _db
        .into(_db.budgets)
        .insert(
          BudgetsCompanion.insert(
            categoryId: categoryId,
            month: month,
            currency: currency,
            limitAmount: limitAmount,
          ),
        );
  }

  Future<void> deleteBudget(int id) {
    return (_db.delete(_db.budgets)..where((b) => b.id.equals(id))).go();
  }

  Stream<List<PurchaseView>> watchPurchases({bool includeBought = false}) {
    return (_db.select(
      _db.plannedPurchases,
    )..orderBy([(p) => OrderingTerm.asc(p.targetDate)])).watch().asyncMap((
      list,
    ) async {
      final filtered = includeBought
          ? list
          : list.where((p) => p.status == 'planned').toList();
      final now = DateTime.now();
      final out = <PurchaseView>[];
      for (final p in filtered) {
        final contribs = await contributionsOf(p.id);
        final real = contribs
            .where((c) => c.transactionId != null)
            .fold<int>(0, (s, c) => s + c.amount);
        out.add(
          PurchaseView(
            p,
            contributionCount: contribs.length,
            reservedCents: p.reserved && p.status == 'planned'
                ? goalReservedCents(
                    savedCents: p.savedSoFar,
                    takenFromAccountsCents: real,
                  )
                : 0,
            phrase: p.status == 'planned'
                ? goalPhrase(
                    targetCents: p.targetPrice,
                    savedCents: p.savedSoFar,
                    contributions: [
                      for (final c in contribs)
                        (date: c.date.toLocal(), cents: c.amount),
                    ],
                    now: now,
                  )
                : null,
          ),
        );
      }
      return out;
    });
  }

  Future<List<GoalContribution>> contributionsOf(int purchaseId) {
    return (_db.select(_db.goalContributions)
          ..where((c) => c.purchaseId.equals(purchaseId))
          ..orderBy([(c) => OrderingTerm.asc(c.date)]))
        .get();
  }

  /// La meta que antes se cumple con el ritmo actual (hasta 5 años), para la
  /// frase de «Hoy». Nulo si ninguna tiene aportes.
  Future<({String name, DateTime date})?> soonestGoal(DateTime now) async {
    final goals = await (_db.select(_db.plannedPurchases)
          ..where((p) => p.status.equals('planned')))
        .get();
    ({String name, DateTime date})? best;
    for (final g in goals) {
      if (g.targetPrice - g.savedSoFar <= 0) continue;
      final contribs = await contributionsOf(g.id);
      final date = projectGoalDate(
        targetCents: g.targetPrice,
        savedCents: g.savedSoFar,
        contributions: [
          for (final c in contribs) (date: c.date.toLocal(), cents: c.amount),
        ],
        now: now,
      );
      if (date == null || date.difference(now).inDays > goalTooLongDays) {
        continue;
      }
      if (best == null || date.isBefore(best.date)) {
        best = (name: g.name, date: date);
      }
    }
    return best;
  }

  /// «Apartar»: reserva virtual. No crea movimientos ni toca ningún saldo.
  Future<void> setReserved(int purchaseId, bool reserved) {
    return (_db.update(_db.plannedPurchases)
          ..where((p) => p.id.equals(purchaseId)))
        .write(PlannedPurchasesCompanion(reserved: Value(reserved)));
  }

  /// Total apartado en bolivianos para restar de «Hoy puedes gastar». Solo
  /// metas en Bs: el presupuesto del mes es en Bs.
  Future<int> reservedForGoalsCents() async {
    final goals = await (_db.select(_db.plannedPurchases)
          ..where((p) => p.reserved.equals(true))
          ..where((p) => p.status.equals('planned'))
          ..where((p) => p.currency.equals('BOB')))
        .get();
    var total = 0;
    for (final g in goals) {
      final contribs = await contributionsOf(g.id);
      final real = contribs
          .where((c) => c.transactionId != null)
          .fold<int>(0, (s, c) => s + c.amount);
      total += goalReservedCents(
        savedCents: g.savedSoFar,
        takenFromAccountsCents: real,
      );
    }
    return total;
  }

  Future<int> createPurchase({
    required String name,
    required String currency,
    required int targetPrice,
    int savedSoFar = 0,
    DateTime? targetDate,
  }) async {
    final id = await _db
        .into(_db.plannedPurchases)
        .insert(
          PlannedPurchasesCompanion.insert(
            name: name,
            currency: currency,
            targetPrice: targetPrice,
            savedSoFar: Value(savedSoFar),
            targetDate: Value(targetDate?.toUtc()),
          ),
        );
    if (targetDate != null) {
      await _db
          .into(_db.events)
          .insert(
            EventsCompanion.insert(
              title: 'Meta: $name',
              type: 'task',
              start: DateTime(
                targetDate.year,
                targetDate.month,
                targetDate.day,
                10,
              ).toUtc(),
              allDay: const Value(true),
              notifyMinutesBefore: const Value(3 * 24 * 60),
              sourceType: const Value('purchase'),
              sourceId: Value(id),
              notes: const Value('Compra planificada'),
            ),
          );
      // Reprogramar avisos si hay servicio
      if (_notifications != null) {
        final events =
            await (_db.select(_db.events)
                  ..where((e) => e.sourceType.equals('purchase'))
                  ..where((e) => e.sourceId.equals(id)))
                .get();
        for (final e in events) {
          await _notifications.scheduleForEvent(e);
        }
      }
    }
    return id;
  }

  Future<void> addSavings({
    required int purchaseId,
    required int amount,
    int? accountId,
    DateTime? date,
  }) {
    if (amount <= 0) {
      throw ArgumentError('El aporte debe ser mayor a cero');
    }
    return _db.transaction(() async {
      final when = (date ?? DateTime.now()).toUtc();
      final p = await (_db.select(
        _db.plannedPurchases,
      )..where((x) => x.id.equals(purchaseId))).getSingle();
      final next = p.savedSoFar + amount;
      await (_db.update(_db.plannedPurchases)
            ..where((x) => x.id.equals(purchaseId)))
          .write(PlannedPurchasesCompanion(savedSoFar: Value(next)));

      int? txId;
      if (accountId != null) {
        txId = await _db
            .into(_db.transactions)
            .insert(
              TransactionsCompanion.insert(
                accountId: accountId,
                kind: 'expense',
                amount: amount,
                date: when,
                note: Value('Ahorro para ${p.name}'),
              ),
            );
      }
      await _db
          .into(_db.goalContributions)
          .insert(
            GoalContributionsCompanion.insert(
              purchaseId: purchaseId,
              amount: amount,
              date: when,
              transactionId: Value(txId),
            ),
          );
    });
  }

  Future<void> markBought({
    required int purchaseId,
    required int actualPrice,
    int? accountId,
  }) {
    return _db.transaction(() async {
      final p = await (_db.select(
        _db.plannedPurchases,
      )..where((x) => x.id.equals(purchaseId))).getSingle();
      await (_db.update(_db.plannedPurchases)
            ..where((x) => x.id.equals(purchaseId)))
          .write(const PlannedPurchasesCompanion(status: Value('bought')));
      if (accountId != null && actualPrice > 0) {
        await _db
            .into(_db.transactions)
            .insert(
              TransactionsCompanion.insert(
                accountId: accountId,
                kind: 'expense',
                amount: actualPrice,
                date: DateTime.now().toUtc(),
                note: Value('Compra: ${p.name}'),
              ),
            );
      }
      final events =
          await (_db.select(_db.events)
                ..where((e) => e.sourceType.equals('purchase'))
                ..where((e) => e.sourceId.equals(purchaseId)))
              .get();
      for (final e in events) {
        await (_db.update(_db.events)..where((x) => x.id.equals(e.id))).write(
          const EventsCompanion(done: Value(true)),
        );
      }
    });
  }

  Future<void> deletePurchase(int id) {
    return (_db.delete(
      _db.plannedPurchases,
    )..where((p) => p.id.equals(id))).go();
  }
}
