import 'package:drift/drift.dart';
import 'package:intl/intl.dart';

import '../../../core/db/database.dart';
import '../../../core/money/money.dart';

class CategorySpend {
  const CategorySpend({
    required this.categoryId,
    required this.name,
    required this.amountBob,
  });

  final int? categoryId;
  final String name;
  final int amountBob;
}

class MonthFlow {
  const MonthFlow({
    required this.month,
    required this.incomeBob,
    required this.expenseBob,
  });

  final DateTime month;
  final int incomeBob;
  final int expenseBob;

  String get label => DateFormat('MMM', 'es_BO').format(month);
}

class AnalyticsRepository {
  AnalyticsRepository(this._db);

  final AppDatabase _db;

  Future<List<CategorySpend>> expensesByCategory(
    DateTime month,
    int rateE4,
  ) async {
    final start = DateTime(month.year, month.month).toUtc();
    final end = DateTime(month.year, month.month + 1).toUtc();
    final accounts = await _db.select(_db.accounts).get();
    final byAcc = {for (final a in accounts) a.id: a};
    final cats = await _db.select(_db.categories).get();
    final byCat = {for (final c in cats) c.id: c};

    final txs = await (_db.select(_db.transactions)
          ..where((t) => t.kind.equals('expense'))
          ..where((t) => t.date.isBiggerOrEqualValue(start))
          ..where((t) => t.date.isSmallerThanValue(end)))
        .get();

    final map = <int?, int>{};
    for (final t in txs) {
      final cur = byAcc[t.accountId]?.currency ?? 'BOB';
      final bob = Money.convert(t.amount, cur, 'BOB', rateE4);
      map[t.categoryId] = (map[t.categoryId] ?? 0) + bob;
    }

    final list = map.entries
        .map(
          (e) => CategorySpend(
            categoryId: e.key,
            name: e.key == null
                ? 'Sin categoría'
                : (byCat[e.key]?.name ?? 'Sin categoría'),
            amountBob: e.value,
          ),
        )
        .toList()
      ..sort((a, b) => b.amountBob.compareTo(a.amountBob));
    return list;
  }

  Future<List<MonthFlow>> lastMonths(int count, int rateE4) async {
    final now = DateTime.now();
    final accounts = await _db.select(_db.accounts).get();
    final byAcc = {for (final a in accounts) a.id: a};
    final first = DateTime(now.year, now.month - (count - 1)).toUtc();
    final txs = await (_db.select(_db.transactions)
          ..where((t) => t.date.isBiggerOrEqualValue(first)))
        .get();

    final result = <MonthFlow>[];
    for (var i = count - 1; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i);
      final start = DateTime(m.year, m.month).toUtc();
      final end = DateTime(m.year, m.month + 1).toUtc();
      var income = 0;
      var expense = 0;
      for (final t in txs) {
        if (t.date.isBefore(start) || !t.date.isBefore(end)) continue;
        if (t.kind != 'income' && t.kind != 'expense') continue;
        final cur = byAcc[t.accountId]?.currency ?? 'BOB';
        final bob = Money.convert(t.amount, cur, 'BOB', rateE4);
        if (t.kind == 'income') {
          income += bob;
        } else {
          expense += bob;
        }
      }
      result.add(MonthFlow(month: m, incomeBob: income, expenseBob: expense));
    }
    return result;
  }
}
