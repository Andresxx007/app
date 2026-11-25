import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'database.dart';

/// Sembrador de estrés solo en debug (T8/T9). No llamar en release.
Future<int> seedDebugTransactions(
  AppDatabase db, {
  int count = 20000,
  int? accountId,
}) async {
  assert(kDebugMode, 'seedDebugTransactions solo en debug');
  if (!kDebugMode) return 0;

  var accId = accountId;
  if (accId == null) {
    final existing = await (db.select(db.accounts)
          ..where((a) => a.archived.equals(false))
          ..limit(1))
        .get();
    if (existing.isEmpty) {
      accId = await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              name: 'Debug',
              type: 'cash',
              currency: 'BOB',
            ),
          );
    } else {
      accId = existing.first.id;
    }
  }

  final cats = await (db.select(db.categories)
        ..where((c) => c.kind.equals('expense')))
      .get();
  final catIds = cats.map((c) => c.id).toList();

  final now = DateTime.now().toUtc();
  final batch = <TransactionsCompanion>[];
  for (var i = 0; i < count; i++) {
    final day = now.subtract(Duration(hours: i % (24 * 400)));
    final isIncome = i % 7 == 0;
    batch.add(
      TransactionsCompanion.insert(
        accountId: accId,
        kind: isIncome ? 'income' : 'expense',
        amount: 100 + (i % 5000),
        date: day,
        categoryId: Value(
          isIncome || catIds.isEmpty ? null : catIds[i % catIds.length],
        ),
        note: Value('debug-$i'),
      ),
    );
    if (batch.length >= 500) {
      await db.batch((b) => b.insertAll(db.transactions, batch));
      batch.clear();
    }
  }
  if (batch.isNotEmpty) {
    await db.batch((b) => b.insertAll(db.transactions, batch));
  }
  return count;
}
