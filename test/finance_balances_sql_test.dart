import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late FinanceRepository finance;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    finance = FinanceRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('watchAccountBalances agrega en SQL con schema 9', () async {
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(10));

    final a = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Caja',
            currency: 'BOB',
            type: 'cash',
            initialBalance: const Value(1000),
          ),
        );
    await finance.addTransaction(
      accountId: a,
      kind: 'income',
      amount: 5000,
      date: DateTime(2026, 3, 1),
    );
    await finance.addTransaction(
      accountId: a,
      kind: 'expense',
      amount: 2000,
      date: DateTime(2026, 3, 2),
    );

    final balances = await finance.watchAccountBalances().first;
    final bal = balances.firstWhere((b) => b.account.id == a).balance;
    expect(bal, 4000); // 1000 + 5000 - 2000
  });

  test('monthSummary agrupa por moneda y kind en SQL', () async {
    final bob = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Bs',
            currency: 'BOB',
            type: 'cash',
          ),
        );
    final usd = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Usd',
            currency: 'USD',
            type: 'cash',
          ),
        );
    await finance.addTransaction(
      accountId: bob,
      kind: 'income',
      amount: 10000,
      date: DateTime(2026, 4, 5),
    );
    await finance.addTransaction(
      accountId: usd,
      kind: 'expense',
      amount: 2500,
      date: DateTime(2026, 4, 6),
    );

    final summary = await finance.monthSummary(DateTime(2026, 4), 69600);
    expect(summary.incomeBob, 10000);
    expect(summary.expenseUsd, 2500);
    expect(summary.incomeUsd, 0);
    expect(summary.expenseBob, 0);
  });

  test('migración crea índices en onCreate', () async {
    final rows = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'",
    ).get();
    final names = {for (final r in rows) r.read<String>('name')};
    expect(names.contains('idx_tx_account_date'), isTrue);
    expect(names.contains('idx_loanpay_loan'), isTrue);
  });
}
