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

  Future<int> account(String name) {
    return db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: name,
            currency: 'BOB',
            type: 'cash',
          ),
        );
  }

  test('borrar transferencia elimina ambas patas y equilibra saldos', () async {
    final a = await account('A');
    final b = await account('B');
    await finance.addTransaction(
      accountId: a,
      kind: 'income',
      amount: 10000,
      date: DateTime(2026, 1, 1),
    );
    await finance.transfer(
      fromId: a,
      toId: b,
      amountFrom: 3000,
      amountTo: 3000,
      date: DateTime(2026, 1, 2),
    );

    final before = await finance.watchAccountBalances().first;
    expect(before.firstWhere((x) => x.account.id == a).balance, 7000);
    expect(before.firstWhere((x) => x.account.id == b).balance, 3000);

    final txs = await finance.watchAllTransactions().first;
    final out = txs.firstWhere((t) => t.kind == 'transfer_out');
    expect(out.transferGroup, out.id);

    await finance.deleteTransactionSmart(out.id);

    final after = await finance.watchAccountBalances().first;
    expect(after.firstWhere((x) => x.account.id == a).balance, 10000);
    expect(after.firstWhere((x) => x.account.id == b).balance, 0);
    final left = await finance.watchAllTransactions().first;
    expect(left.where((t) => t.transferGroup != null), isEmpty);
  });

  test('borrar cobro revierte LoanPayment y reabre préstamo', () async {
    final a = await account('Caja');
    final loanId = await db.into(db.loans).insert(
          LoansCompanion.insert(
            person: 'Ana',
            direction: 'lent',
            currency: 'BOB',
            principal: 10000,
            startDate: DateTime(2026, 1, 2).toUtc(),
            status: const Value('closed'),
          ),
        );
    await db.into(db.loanPayments).insert(
          LoanPaymentsCompanion.insert(
            loanId: loanId,
            accountId: a,
            amount: 10000,
            date: DateTime(2026, 1, 3).toUtc(),
          ),
        );
    final txId = await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: a,
            kind: 'loan_in',
            amount: 10000,
            date: DateTime(2026, 1, 3).toUtc(),
            note: const Value('Cobro total'),
            loanId: Value(loanId),
          ),
        );

    await finance.deleteTransactionSmart(txId);

    final loan =
        await (db.select(db.loans)..where((l) => l.id.equals(loanId))).getSingle();
    expect(loan.status, 'open');
    final pays = await (db.select(db.loanPayments)
          ..where((p) => p.loanId.equals(loanId)))
        .get();
    expect(pays, isEmpty);
  });

  test('deshacer restaura transferencia', () async {
    final a = await account('X');
    final b = await account('Y');
    await finance.addTransaction(
      accountId: a,
      kind: 'income',
      amount: 5000,
      date: DateTime(2026, 2, 1),
    );
    await finance.transfer(
      fromId: a,
      toId: b,
      amountFrom: 2000,
      amountTo: 2000,
      date: DateTime(2026, 2, 2),
    );
    final txs = await finance.watchAllTransactions().first;
    final out = txs.firstWhere((t) => t.kind == 'transfer_out');
    final bundle = await finance.deleteTransactionSmart(out.id);
    expect(bundle != null, isTrue);
    await finance.restoreDeleted(bundle!);
    final again = await finance.watchAllTransactions().first;
    expect(again.where((t) => t.kind.startsWith('transfer_')).length, 2);
  });
}
