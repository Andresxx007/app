import 'package:drift/drift.dart';
import 'package:intl/intl.dart';

import '../../../core/db/database.dart';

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

  /// USD→BOB en SQL con enteros (rateE4 / 10000, redondeo mitad arriba).
  String _toBobExpr(String amountCol, String currencyCol, int rateE4) {
    return '''
CASE WHEN $currencyCol = 'USD'
  THEN ($amountCol * $rateE4 + 5000) / 10000
  ELSE $amountCol
END''';
  }

  Future<List<CategorySpend>> expensesByCategory(
    DateTime month,
    int rateE4, {
    int? spaceId,
  }) async {
    final start = DateTime(month.year, month.month).toUtc();
    final end = DateTime(month.year, month.month + 1).toUtc();
    final bob = _toBobExpr('t.amount', 'a.currency', rateE4);

    final rows = await _db
        .customSelect(
          '''
SELECT t.category_id AS category_id,
       COALESCE(c.name, 'Sin categoría') AS name,
       COALESCE(SUM($bob), 0) AS amount_bob
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
LEFT JOIN categories c ON c.id = t.category_id
WHERE t.kind IN ('expense', 'tab_charge')
  AND t.date >= ? AND t.date < ?
  ${spaceId == null ? '' : 'AND t.space_id = ?'}
GROUP BY t.category_id, c.name
ORDER BY amount_bob DESC
''',
          variables: [
            Variable.withDateTime(start),
            Variable.withDateTime(end),
            if (spaceId != null) Variable.withInt(spaceId),
          ],
          readsFrom: {_db.transactions, _db.accounts, _db.categories},
        )
        .get();

    return [
      for (final r in rows)
        CategorySpend(
          categoryId: r.data['category_id'] == null
              ? null
              : r.read<int>('category_id'),
          name: r.read<String>('name'),
          amountBob: r.read<int>('amount_bob'),
        ),
    ];
  }

  Future<List<MonthFlow>> lastMonths(
    int count,
    int rateE4, {
    int? spaceId,
  }) async {
    final now = DateTime.now();
    final bob = _toBobExpr('t.amount', 'a.currency', rateE4);
    final result = <MonthFlow>[];

    for (var i = count - 1; i >= 0; i--) {
      final m = DateTime(now.year, now.month - i);
      final start = DateTime(m.year, m.month).toUtc();
      final end = DateTime(m.year, m.month + 1).toUtc();
      final rows = await _db
          .customSelect(
            '''
SELECT t.kind AS kind, COALESCE(SUM($bob), 0) AS total_bob
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
WHERE t.date >= ? AND t.date < ?
  AND t.kind IN ('income', 'expense', 'tab_charge')
  ${spaceId == null ? '' : 'AND t.space_id = ?'}
GROUP BY t.kind
''',
            variables: [
              Variable.withDateTime(start),
              Variable.withDateTime(end),
              if (spaceId != null) Variable.withInt(spaceId),
            ],
            readsFrom: {_db.transactions, _db.accounts},
          )
          .get();

      var income = 0;
      var expense = 0;
      for (final r in rows) {
        final kind = r.read<String>('kind');
        final total = r.read<int>('total_bob');
        if (kind == 'income') {
          income += total;
        } else {
          expense += total; // expense + tab_charge
        }
      }
      result.add(MonthFlow(month: m, incomeBob: income, expenseBob: expense));
    }
    return result;
  }
}
