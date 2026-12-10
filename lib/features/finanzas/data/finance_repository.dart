import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../dolares/fx_ledger_repository.dart';
import '../../../core/money/bank_templates.dart';
import '../../../core/money/money.dart';
import '../../../core/money/tx_kinds.dart';

class DuplicateAccountException implements Exception {
  DuplicateAccountException(this.message);

  final String message;

  @override
  String toString() => message;
}

int signedAmount(String kind, int amount) {
  if (TxKinds.balanceInflows.contains(kind)) return amount;
  if (kind == TxKinds.tabCharge) return 0;
  return -amount;
}

bool isIncomeKind(String kind) => TxKinds.countsAsIncome(kind);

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
    // La cuenta interna de fiados no se elige ni se muestra.
    q.where(
      (a) =>
          a.bankCode.isNull() |
          a.bankCode.equals(AppDatabase.systemTabBankCode).not(),
    );
    if (!includeArchived) {
      q.where((a) => a.archived.equals(false));
    }
    q.orderBy([(a) => OrderingTerm.asc(a.name)]);
    return q.watch();
  }

  Future<Account?> getAccount(int id) {
    return (_db.select(
      _db.accounts,
    )..where((a) => a.id.equals(id))).getSingleOrNull();
  }

  Future<List<Account>> loadBankAccounts() {
    return (_db.select(
      _db.accounts,
    )..where((a) => a.type.equals('bank') & a.archived.equals(false))).get();
  }

  Future<List<Transaction>> loadAccountTransactions(int accountId) {
    return (_db.select(_db.transactions)
          ..where((t) => t.accountId.equals(accountId))
          ..orderBy([(t) => OrderingTerm.asc(t.date)]))
        .get();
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
    return _db
        .into(_db.categories)
        .insert(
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
    final existing = await (_db.select(
      _db.categories,
    )..where((c) => c.kind.equals(kind) & c.archived.equals(false))).get();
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
    final accounts = await (_db.select(
      _db.accounts,
    )..where((a) => a.archived.equals(false))).get();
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

  Stream<List<Transaction>> watchRecentTransactions({
    int limit = 20,
    int? spaceId,
  }) {
    final q = _db.select(_db.transactions)
      ..orderBy([(t) => OrderingTerm.desc(t.date)])
      ..limit(limit);
    if (spaceId != null) q.where((t) => t.spaceId.equals(spaceId));
    return q.watch();
  }

  /// Historial completo (o los últimos [limit] si se indica).
  Stream<List<Transaction>> watchAllTransactions({int? limit, int? spaceId}) {
    final q = _db.select(_db.transactions)
      ..orderBy([
        (t) => OrderingTerm.desc(t.date),
        (t) => OrderingTerm.desc(t.id),
      ]);
    if (spaceId != null) q.where((t) => t.spaceId.equals(spaceId));
    if (limit != null) q.limit(limit);
    return q.watch();
  }

  /// Un movimiento por id (para editar sin cargar todo el historial).
  Future<Transaction?> transactionById(int id) {
    return (_db.select(_db.transactions)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Stream<List<Transaction>> watchAccountTransactions(int accountId) {
    return (_db.select(_db.transactions)
          ..where((t) => t.accountId.equals(accountId))
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .watch();
  }

  Stream<int> watchBalance(int accountId) {
    return watchAccountBalances().map((list) {
      for (final b in list) {
        if (b.account.id == accountId) return b.balance;
      }
      return 0;
    });
  }

  Future<int> balanceOf(Account account, {List<Transaction>? txs}) async {
    if (txs != null) {
      return account.initialBalance +
          txs.fold<int>(0, (s, t) => s + signedAmount(t.kind, t.amount));
    }
    final row = await _db
        .customSelect(
          '''
SELECT a.initial_balance + COALESCE(SUM(
  ${TxKinds.balanceSignSql}), 0) AS balance
FROM accounts a
LEFT JOIN transactions t ON t.account_id = a.id
WHERE a.id = ?
''',
          variables: [Variable.withInt(account.id)],
          readsFrom: {_db.accounts, _db.transactions},
        )
        .getSingle();
    return row.read<int>('balance');
  }

  /// Impide gastar más de lo que hay en la cuenta (centavos).
  Future<void> ensureSufficientBalance({
    required int accountId,
    required int amountCents,
  }) async {
    if (amountCents <= 0) {
      throw ArgumentError('El monto debe ser mayor a 0');
    }
    final account = await getAccount(accountId);
    if (account == null || account.archived) {
      throw StateError('Elige una cuenta válida');
    }
    final bal = await balanceOf(account);
    if (bal <= 0) {
      throw StateError(
        'La cuenta «${account.name}» no tiene saldo. Elige otra.',
      );
    }
    if (bal < amountCents) {
      throw StateError(
        'En «${account.name}» solo tienes '
        '${Money.format(bal, account.currency)}. '
        'Baja el monto o elige otra cuenta.',
      );
    }
  }

  Stream<List<AccountBalance>> watchAccountBalances() {
    return _db
        .customSelect(
          '''
SELECT a.*,
       a.initial_balance + COALESCE(SUM(
         ${TxKinds.balanceSignSql}), 0) AS balance
FROM accounts a
LEFT JOIN transactions t ON t.account_id = a.id
WHERE a.archived = 0
  AND (a.bank_code IS NULL OR a.bank_code != '${AppDatabase.systemTabBankCode}')
GROUP BY a.id
ORDER BY a.name COLLATE NOCASE
''',
          readsFrom: {_db.accounts, _db.transactions},
        )
        .watch()
        .map((rows) {
          return [
            for (final r in rows)
              AccountBalance(
                account: _db.accounts.map(r.data),
                balance: r.read<int>('balance'),
              ),
          ];
        });
  }

  /// Totales del mes: suma SQL de **todas** las cuentas (salvo que se pase
  /// [spaceId]). Solo `income` / `expense` / `tab_charge`. Transferencias,
  /// préstamos, inversiones y `tab_pay` no entran (evita dobles conteos).
  Future<MonthSummary> monthSummary(
    DateTime month,
    int rateE4, {
    int? spaceId,
  }) async {
    final start = DateTime(month.year, month.month).toUtc();
    final end = DateTime(month.year, month.month + 1).toUtc();
    final rows = await _db
        .customSelect(
          '''
SELECT a.currency AS currency, t.kind AS kind, SUM(t.amount) AS total
FROM transactions t
INNER JOIN accounts a ON a.id = t.account_id
WHERE t.date >= ? AND t.date < ?
  AND ${TxKinds.incomeOrExpenseSql}
  ${spaceId == null ? '' : 'AND t.space_id = ?'}
GROUP BY a.currency, t.kind
''',
          variables: [
            Variable.withDateTime(start),
            Variable.withDateTime(end),
            if (spaceId != null) Variable.withInt(spaceId),
          ],
          readsFrom: {_db.accounts, _db.transactions},
        )
        .get();

    var incomeBob = 0, expenseBob = 0, incomeUsd = 0, expenseUsd = 0;
    for (final r in rows) {
      final cur = r.read<String>('currency');
      final kind = r.read<String>('kind');
      final total = r.read<int>('total');
      if (TxKinds.countsAsIncome(kind)) {
        if (cur == 'USD') {
          incomeUsd += total;
        } else {
          incomeBob += total;
        }
      } else if (TxKinds.countsAsExpense(kind)) {
        if (cur == 'USD') {
          expenseUsd += total;
        } else {
          expenseBob += total;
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
    return _db
        .into(_db.accounts)
        .insert(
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
    bool? yieldEnabled,
    int? yieldRateBps,
    int? yieldTaxBps,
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
        yieldEnabled: yieldEnabled != null
            ? Value(yieldEnabled)
            : const Value.absent(),
        yieldRateBps: yieldRateBps != null
            ? Value(yieldRateBps)
            : const Value.absent(),
        yieldTaxBps: yieldTaxBps != null
            ? Value(yieldTaxBps)
            : const Value.absent(),
      ),
    );
  }

  /// Cuenta del último ingreso o gasto anotado.
  Future<int?> lastUsedAccountId() async {
    final row = await _db
        .customSelect(
          "SELECT account_id FROM transactions WHERE kind IN ('income','expense') "
          'ORDER BY date DESC, id DESC LIMIT 1',
          readsFrom: {_db.transactions},
        )
        .getSingleOrNull();
    return row?.read<int>('account_id');
  }

  /// Categoría que más usaste con esta misma nota (sin distinguir mayúsculas),
  /// entre las vigentes de ese tipo. Nulo si nunca la usaste.
  Future<int?> categoryUsedForNote(String kind, String note) async {
    final n = note.trim();
    if (n.isEmpty) return null;
    final row = await _db
        .customSelect(
          'SELECT t.category_id AS id, COUNT(*) AS n FROM transactions t '
          'JOIN categories c ON c.id = t.category_id '
          'WHERE t.kind = ? AND c.kind = ? AND c.archived = 0 '
          'AND lower(trim(t.note)) = lower(?) '
          'GROUP BY t.category_id ORDER BY n DESC, MAX(t.date) DESC LIMIT 1',
          variables: [
            Variable.withString(kind),
            Variable.withString(kind),
            Variable.withString(n),
          ],
          readsFrom: {_db.transactions, _db.categories},
        )
        .getSingleOrNull();
    return row?.read<int>('id');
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
    int? spaceId,
  }) {
    return _db
        .into(_db.transactions)
        .insert(
          TransactionsCompanion.insert(
            accountId: accountId,
            kind: kind,
            amount: amount,
            date: date.toUtc(),
            categoryId: Value(categoryId),
            note: Value(note),
            fxRateE4: Value(fxRateE4),
            fxKind: Value(fxKind),
            spaceId: Value(spaceId ?? AppDatabase.personalSpaceId),
          ),
        );
  }

  /// Devuelve el id de la transferencia (el grupo de sus dos patas).
  Future<int> transfer({
    required int fromId,
    required int toId,
    required int amountFrom,
    required int amountTo,
    required DateTime date,
    String? note,
    int? fxRateE4,
    String? fxKind,
    int? spaceId,
  }) {
    return _db.transaction(() async {
      // Usamos el id de la primera pata como grupo (evita colisiones por timestamp).
      final outId = await _db
          .into(_db.transactions)
          .insert(
            TransactionsCompanion.insert(
              accountId: fromId,
              kind: 'transfer_out',
              amount: amountFrom,
              date: date.toUtc(),
              note: Value(note),
              fxRateE4: Value(fxRateE4),
              fxKind: Value(fxKind),
              spaceId: Value(spaceId ?? AppDatabase.personalSpaceId),
            ),
          );
      await (_db.update(_db.transactions)..where((t) => t.id.equals(outId)))
          .write(TransactionsCompanion(transferGroup: Value(outId)));
      await _db
          .into(_db.transactions)
          .insert(
            TransactionsCompanion.insert(
              accountId: toId,
              kind: 'transfer_in',
              amount: amountTo,
              date: date.toUtc(),
              note: Value(note),
              transferGroup: Value(outId),
              fxRateE4: Value(fxRateE4),
              fxKind: Value(fxKind),
              spaceId: Value(spaceId ?? AppDatabase.personalSpaceId),
            ),
          );
      return outId;
    });
  }

  Future<void> updateTransaction({
    required int id,
    required int accountId,
    required String kind,
    required int amount,
    required DateTime date,
    int? categoryId,
    String? note,
    int? spaceId,
  }) {
    if (kind != 'income' && kind != 'expense') {
      throw ArgumentError('Solo se editan ingresos y gastos');
    }
    return (_db.update(_db.transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(
        accountId: Value(accountId),
        kind: Value(kind),
        amount: Value(amount),
        date: Value(date.toUtc()),
        categoryId: Value(categoryId),
        note: Value(note),
        spaceId: spaceId == null ? const Value.absent() : Value(spaceId),
      ),
    );
  }

  Future<void> deleteTransaction(int id) async {
    await deleteTransactionSmart(id);
  }

  /// Borra un movimiento (y su pareja de transferencia / cobro de préstamo).
  /// Devuelve un paquete para poder deshacer.
  Future<DeletedTxBundle?> deleteTransactionSmart(int id) {
    return _db.transaction(() async {
      final tx = await (_db.select(
        _db.transactions,
      )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (tx == null) return null;

      final receipts = await (_db.select(
        _db.attachments,
      )..where((a) => a.transactionId.equals(id))).get();

      if (tx.transferGroup != null) {
        final legs = await (_db.select(
          _db.transactions,
        )..where((t) => t.transferGroup.equals(tx.transferGroup!))).get();
        // Libro de dólares: puede bloquear el borrado o devolver lo que quitó.
        final fx = await FxLedgerRepository(
          _db,
        ).detachTransfer(tx.transferGroup!);
        await (_db.delete(
          _db.transactions,
        )..where((t) => t.transferGroup.equals(tx.transferGroup!))).go();
        return DeletedTxBundle(
          transactions: legs,
          fx: fx.isEmpty ? null : fx,
          attachments: receipts,
        );
      }

      LoanPayment? removedPay;
      String? previousLoanStatus;

      if (tx.loanId != null &&
          (tx.kind == 'loan_in' || tx.kind == 'loan_out')) {
        final pays =
            await (_db.select(_db.loanPayments)
                  ..where((p) => p.loanId.equals(tx.loanId!))
                  ..where((p) => p.accountId.equals(tx.accountId))
                  ..where((p) => p.amount.equals(tx.amount)))
                .get();
        if (pays.isNotEmpty) {
          LoanPayment? best;
          var bestDiff = 1 << 30;
          for (final p in pays) {
            final d = (p.date.difference(tx.date).inSeconds).abs();
            if (d < bestDiff) {
              bestDiff = d;
              best = p;
            }
          }
          final matched = best;
          if (matched != null) {
            removedPay = matched;
            final loan = await (_db.select(
              _db.loans,
            )..where((l) => l.id.equals(tx.loanId!))).getSingle();
            previousLoanStatus = loan.status;
            await (_db.delete(
              _db.loanPayments,
            )..where((p) => p.id.equals(matched.id))).go();
            if (loan.status == 'closed') {
              await (_db.update(_db.loans)
                    ..where((l) => l.id.equals(tx.loanId!)))
                  .write(const LoansCompanion(status: Value('open')));
            }
          }
        }
      }

      await (_db.delete(_db.transactions)..where((t) => t.id.equals(id))).go();
      return DeletedTxBundle(
        transactions: [tx],
        loanPayment: removedPay,
        previousLoanStatus: previousLoanStatus,
        attachments: receipts,
      );
    });
  }

  Future<void> restoreDeleted(DeletedTxBundle bundle) {
    return _db.transaction(() async {
      for (final t in bundle.transactions) {
        await _db
            .into(_db.transactions)
            .insert(
              TransactionsCompanion(
                id: Value(t.id),
                accountId: Value(t.accountId),
                kind: Value(t.kind),
                amount: Value(t.amount),
                date: Value(t.date),
                categoryId: Value(t.categoryId),
                note: Value(t.note),
                loanId: Value(t.loanId),
                investmentId: Value(t.investmentId),
                transferGroup: Value(t.transferGroup),
                fxRateE4: Value(t.fxRateE4),
                fxKind: Value(t.fxKind),
                spaceId: Value(t.spaceId),
              ),
            );
      }
      if (bundle.fx != null) {
        await FxLedgerRepository(_db).reattachTransfer(bundle.fx!);
      }
      // Los archivos del recibo siguen en disco hasta que vence el «Deshacer».
      for (final r in bundle.attachments) {
        await _db
            .into(_db.attachments)
            .insert(
              AttachmentsCompanion.insert(
                id: Value(r.id),
                transactionId: r.transactionId,
                relativePath: r.relativePath,
                bytes: r.bytes,
                createdAt: r.createdAt,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
      final pay = bundle.loanPayment;
      if (pay != null) {
        await _db
            .into(_db.loanPayments)
            .insert(
              LoanPaymentsCompanion(
                id: Value(pay.id),
                loanId: Value(pay.loanId),
                accountId: Value(pay.accountId),
                amount: Value(pay.amount),
                date: Value(pay.date),
              ),
            );
        if (bundle.previousLoanStatus != null) {
          await (_db.update(_db.loans)..where((l) => l.id.equals(pay.loanId)))
              .write(LoansCompanion(status: Value(bundle.previousLoanStatus!)));
        }
      }
    });
  }
}

class DeletedTxBundle {
  const DeletedTxBundle({
    required this.transactions,
    this.loanPayment,
    this.previousLoanStatus,
    this.fx,
    this.attachments = const [],
  });

  /// Recibos del movimiento (solo las filas; los archivos no se tocan).
  final List<Attachment> attachments;

  /// Lo que se quitó del libro de dólares con esta transferencia.
  final FxDetached? fx;

  final List<Transaction> transactions;
  final LoanPayment? loanPayment;
  final String? previousLoanStatus;
}
