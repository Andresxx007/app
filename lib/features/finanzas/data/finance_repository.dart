import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/money/bank_templates.dart';
import '../../../core/money/money.dart';

class DuplicateAccountException implements Exception {
  DuplicateAccountException(this.message);

  final String message;

  @override
  String toString() => message;
}

const _positiveKinds = {
  'income',
  'transfer_in',
  'loan_in',
  'invest_in',
};

int signedAmount(String kind, int amount) =>
    _positiveKinds.contains(kind) ? amount : -amount;

bool isIncomeKind(String kind) => _positiveKinds.contains(kind);

class AccountBalance {
  const AccountBalance({required this.account, required this.balance});

  final Account account;
  final int balance;
}

class MonthSummary {
  const MonthSummary({
    required this.incomeBob,
    required this.expenseBob,
    required this.incomeUsd,
    required this.expenseUsd,
  });

  final int incomeBob;
  final int expenseBob;
  final int incomeUsd;
  final int expenseUsd;
}

class FinanceRepository {
  FinanceRepository(this._db);

  final AppDatabase _db;

  Stream<List<Account>> watchAccounts({bool includeArchived = false}) {
    final q = _db.select(_db.accounts);
    if (!includeArchived) {
      q.where((a) => a.archived.equals(false));
    }
    q.orderBy([(a) => OrderingTerm.asc(a.name)]);
    return q.watch();
  }

  Future<Account?> getAccount(int id) {
    return (_db.select(_db.accounts)..where((a) => a.id.equals(id)))
        .getSingleOrNull();
  }

  Stream<List<Category>> watchCategories(String kind) {
    return (_db.select(_db.categories)
          ..where((c) => c.kind.equals(kind) & c.archived.equals(false))
          ..orderBy([(c) => OrderingTerm.asc(c.name)]))
        .watch();
  }

  Stream<List<Category>> watchAllCategories({bool includeArchived = false}) {
    final q = _db.select(_db.categories);
    if (!includeArchived) {
      q.where((c) => c.archived.equals(false));
    }
    q.orderBy([
      (c) => OrderingTerm.asc(c.kind),
      (c) => OrderingTerm.asc(c.name),
    ]);
    return q.watch();
  }

  Future<int> createCategory({
    required String name,
    required String kind,
    int? iconCode,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('El nombre no puede estar vacío');
    }
    await _assertCategoryNameFree(trimmed, kind);
    return _db.into(_db.categories).insert(
          CategoriesCompanion.insert(
            name: trimmed,
            kind: kind,
            iconCode: Value(iconCode),
          ),
        );
  }

  Future<void> archiveCategory(int id) {
    return (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
      const CategoriesCompanion(archived: Value(true)),
    );
  }

  Future<void> _assertCategoryNameFree(String name, String kind) async {
    final existing = await (_db.select(_db.categories)
          ..where((c) => c.kind.equals(kind) & c.archived.equals(false)))
        .get();
    final lower = name.toLowerCase();
    for (final c in existing) {
      if (c.name.trim().toLowerCase() == lower) {
        throw ArgumentError('Ya existe una categoría con ese nombre');
      }
    }
  }

  Future<void> _assertAccountNotDuplicate({
    required String name,
    required String type,
    required String currency,
    String? bankCode,
    int? excludeId,
  }) async {
    final accounts = await (_db.select(_db.accounts)
          ..where((a) => a.archived.equals(false)))
        .get();
    final template = bankCode != null ? templateByCode(bankCode) : null;
    final isCustom = template?.customizable == true;
    final nameKey = name.trim().toLowerCase();
    final currencyLabel = currency == 'USD' ? 'USD' : 'Bs';

    for (final a in accounts) {
      if (excludeId != null && a.id == excludeId) continue;

      // Misma entidad conocida (BCP, BNB, Yape…) + misma moneda.
      if (!isCustom &&
          bankCode != null &&
          a.bankCode == bankCode &&
          a.currency == currency) {
        final label = template?.label ?? name.trim();
        throw DuplicateAccountException(
          'Ya tienes $label en $currencyLabel. '
          'No puedes registrar el mismo banco/billetera dos veces.',
        );
      }

      // Nombre igual (sin importar plantilla) + misma moneda.
      if (a.currency == currency && a.name.trim().toLowerCase() == nameKey) {
        throw DuplicateAccountException(
          'Ya tienes una cuenta llamada “${name.trim()}” en $currencyLabel.',
        );
      }

      // Personalizadas: mismo tipo + moneda + nombre.
      if (isCustom &&
          a.type == type &&
          a.currency == currency &&
          a.name.trim().toLowerCase() == nameKey) {
        throw DuplicateAccountException(
          'Ya tienes una cuenta “${name.trim()}” en $currencyLabel.',
        );
      }
    }
  }

  Stream<List<Transaction>> watchRecentTransactions({int limit = 20}) {
    return (_db.select(_db.transactions)
          ..orderBy([(t) => OrderingTerm.desc(t.date)])
          ..limit(limit))
        .watch();
  }

  Stream<List<Transaction>> watchAccountTransactions(int accountId) {
    return (_db.select(_db.transactions)
          ..where((t) => t.accountId.equals(accountId))
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .watch();
  }

  Stream<int> watchBalance(int accountId) {
    return watchAccountTransactions(accountId).asyncMap((txs) async {
      final acc = await getAccount(accountId);
      if (acc == null) return 0;
      return acc.initialBalance +
          txs.fold<int>(0, (s, t) => s + signedAmount(t.kind, t.amount));
    });
  }

  Future<int> balanceOf(Account account, {List<Transaction>? txs}) async {
    final list = txs ??
        await (_db.select(_db.transactions)
              ..where((t) => t.accountId.equals(account.id)))
            .get();
    return account.initialBalance +
        list.fold<int>(0, (s, t) => s + signedAmount(t.kind, t.amount));
  }

  Stream<List<AccountBalance>> watchAccountBalances() {
    // Se recalcula cuando cambian cuentas o movimientos.
    // Si no hay cuentas, emitimos [] de inmediato (sin esperar txs).
    return watchAccounts().asyncExpand((accounts) {
      if (accounts.isEmpty) {
        return Stream.value(const <AccountBalance>[]);
      }
      return _db.select(_db.transactions).watch().map((allTx) {
        return [
          for (final a in accounts)
            AccountBalance(
              account: a,
              balance: a.initialBalance +
                  allTx
                      .where((t) => t.accountId == a.id)
                      .fold<int>(
                        0,
                        (s, t) => s + signedAmount(t.kind, t.amount),
                      ),
            ),
        ];
      });
    });
  }

  Future<MonthSummary> monthSummary(DateTime month, int rateE4) async {
    final start = DateTime(month.year, month.month).toUtc();
    final end = DateTime(month.year, month.month + 1).toUtc();
    final accounts = await (_db.select(_db.accounts)).get();
    final byId = {for (final a in accounts) a.id: a};

    final txs = await (_db.select(_db.transactions)
          ..where((t) => t.date.isBiggerOrEqualValue(start))
          ..where((t) => t.date.isSmallerThanValue(end)))
        .get();

    var incomeBob = 0, expenseBob = 0, incomeUsd = 0, expenseUsd = 0;

    for (final t in txs) {
      if (t.kind != 'income' && t.kind != 'expense') continue;
      final cur = byId[t.accountId]?.currency ?? 'BOB';
      if (t.kind == 'income') {
        if (cur == 'USD') {
          incomeUsd += t.amount;
        } else {
          incomeBob += t.amount;
        }
      } else {
        if (cur == 'USD') {
          expenseUsd += t.amount;
        } else {
          expenseBob += t.amount;
        }
      }
    }

    return MonthSummary(
      incomeBob: incomeBob,
      expenseBob: expenseBob,
      incomeUsd: incomeUsd,
      expenseUsd: expenseUsd,
    );
  }

  /// Totales combinados en BOB usando [rateE4].
  int combinedBob(List<AccountBalance> balances, int rateE4) {
    var total = 0;
    for (final b in balances) {
      total += Money.convert(b.balance, b.account.currency, 'BOB', rateE4);
    }
    return total;
  }

  Future<int> createAccount({
    required String name,
    required String type,
    required String currency,
    String? bankCode,
    String? lastFour,
    int? cardColor,
    int initialBalance = 0,
  }) async {
    await _assertAccountNotDuplicate(
      name: name,
      type: type,
      currency: currency,
      bankCode: bankCode,
    );
    final now = DateTime.now().toUtc();
    // initialBalance = “cuánto tengo ahora”.
    // declaredBalance queda alineado para conciliación futura.
    return _db.into(_db.accounts).insert(
          AccountsCompanion.insert(
            name: name,
            type: type,
            currency: currency,
            bankCode: Value(bankCode),
            lastFour: Value(lastFour),
            cardColor: Value(cardColor),
            initialBalance: Value(initialBalance),
            declaredBalance: Value(initialBalance),
            declaredAt: Value(now),
          ),
        );
  }

  Future<void> patchAccount({
    required int id,
    String? name,
    String? lastFour,
    int? declaredBalance,
    bool? archived,
  }) async {
    if (name != null) {
      final existing = await getAccount(id);
      if (existing != null) {
        await _assertAccountNotDuplicate(
          name: name,
          type: existing.type,
          currency: existing.currency,
          bankCode: existing.bankCode,
          excludeId: id,
        );
      }
    }
    await (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        name: name != null ? Value(name) : const Value.absent(),
        lastFour: lastFour != null ? Value(lastFour) : const Value.absent(),
        declaredBalance: declaredBalance != null
            ? Value(declaredBalance)
            : const Value.absent(),
        declaredAt: declaredBalance != null
            ? Value(DateTime.now().toUtc())
            : const Value.absent(),
        archived: archived != null ? Value(archived) : const Value.absent(),
      ),
    );
  }

  Future<int> addTransaction({
    required int accountId,
    required String kind,
    required int amount,
    required DateTime date,
    int? categoryId,
    String? note,
    int? fxRateE4,
    String? fxKind,
  }) {
    return _db.into(_db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: accountId,
            kind: kind,
            amount: amount,
            date: date.toUtc(),
            categoryId: Value(categoryId),
            note: Value(note),
            fxRateE4: Value(fxRateE4),
            fxKind: Value(fxKind),
          ),
        );
  }

  Future<void> transfer({
    required int fromId,
    required int toId,
    required int amountFrom,
    required int amountTo,
    required DateTime date,
    String? note,
    int? fxRateE4,
    String? fxKind,
  }) {
    return _db.transaction(() async {
      final group = DateTime.now().millisecondsSinceEpoch;
      await _db.into(_db.transactions).insert(
            TransactionsCompanion.insert(
              accountId: fromId,
              kind: 'transfer_out',
              amount: amountFrom,
              date: date.toUtc(),
              note: Value(note),
              transferGroup: Value(group),
              fxRateE4: Value(fxRateE4),
              fxKind: Value(fxKind),
            ),
          );
      await _db.into(_db.transactions).insert(
            TransactionsCompanion.insert(
              accountId: toId,
              kind: 'transfer_in',
              amount: amountTo,
              date: date.toUtc(),
              note: Value(note),
              transferGroup: Value(group),
              fxRateE4: Value(fxRateE4),
              fxKind: Value(fxKind),
            ),
          );
    });
  }

  Future<void> deleteTransaction(int id) {
    return (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();
  }
}
