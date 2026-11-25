import 'package:drift/drift.dart';
import 'package:intl/intl.dart';

import '../../../core/db/database.dart';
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

class PurchaseView {
  const PurchaseView(this.purchase);

  final PlannedPurchase purchase;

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
    )..orderBy([(p) => OrderingTerm.asc(p.targetDate)])).watch().map((list) {
      final filtered = includeBought
          ? list
          : list.where((p) => p.status == 'planned').toList();
      return filtered.map(PurchaseView.new).toList();
    });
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
    return _db.transaction(() async {
      final p = await (_db.select(
        _db.plannedPurchases,
      )..where((x) => x.id.equals(purchaseId))).getSingle();
      final next = p.savedSoFar + amount;
      await (_db.update(_db.plannedPurchases)
            ..where((x) => x.id.equals(purchaseId)))
          .write(PlannedPurchasesCompanion(savedSoFar: Value(next)));

      if (accountId != null) {
        await _db
            .into(_db.transactions)
            .insert(
              TransactionsCompanion.insert(
                accountId: accountId,
                kind: 'expense',
                amount: amount,
                date: (date ?? DateTime.now()).toUtc(),
                note: Value('Ahorro para ${p.name}'),
              ),
            );
      }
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
