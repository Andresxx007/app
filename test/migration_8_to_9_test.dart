import 'package:bitacora/core/db/database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Base tal como quedaba en el esquema 8, con datos de todo tipo.
sql.Database schema8() {
  final raw = sql.sqlite3.openInMemory();
  raw.execute('''
CREATE TABLE accounts (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, type TEXT NOT NULL,
  currency TEXT NOT NULL, bank_code TEXT NULL, last_four TEXT NULL,
  card_color INTEGER NULL, initial_balance INTEGER NOT NULL DEFAULT 0,
  declared_balance INTEGER NULL, declared_at INTEGER NULL,
  archived INTEGER NOT NULL DEFAULT 0, yield_enabled INTEGER NOT NULL DEFAULT 0,
  yield_rate_bps INTEGER NULL, yield_tax_bps INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kind TEXT NOT NULL,
  icon_code INTEGER NULL, archived INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE loans (
  id INTEGER PRIMARY KEY AUTOINCREMENT, person TEXT NOT NULL,
  direction TEXT NOT NULL, currency TEXT NOT NULL, principal INTEGER NOT NULL,
  interest_bps INTEGER NOT NULL DEFAULT 0, start_date INTEGER NOT NULL,
  due_date INTEGER NULL, status TEXT NOT NULL DEFAULT 'open', note TEXT NULL
);
CREATE TABLE transactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT, account_id INTEGER NOT NULL,
  category_id INTEGER NULL, kind TEXT NOT NULL, amount INTEGER NOT NULL,
  date INTEGER NOT NULL, note TEXT NULL, loan_id INTEGER NULL,
  investment_id INTEGER NULL, transfer_group INTEGER NULL,
  fx_rate_e4 INTEGER NULL, fx_kind TEXT NULL
);
CREATE TABLE budgets (
  id INTEGER PRIMARY KEY AUTOINCREMENT, category_id INTEGER NOT NULL,
  month TEXT NOT NULL, currency TEXT NOT NULL, limit_amount INTEGER NOT NULL
);
CREATE TABLE planned_purchases (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  currency TEXT NOT NULL, target_price INTEGER NOT NULL,
  saved_so_far INTEGER NOT NULL DEFAULT 0, target_date INTEGER NULL,
  status TEXT NOT NULL DEFAULT 'planned'
);
CREATE TABLE recurring_rules (
  id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, kind TEXT NOT NULL,
  account_id INTEGER NOT NULL, category_id INTEGER NULL, amount INTEGER NOT NULL,
  frequency TEXT NOT NULL, day_of_month INTEGER NULL, weekday INTEGER NULL,
  next_due INTEGER NOT NULL, end_date INTEGER NULL,
  remind INTEGER NOT NULL DEFAULT 1, active INTEGER NOT NULL DEFAULT 1
);
''');
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('BNB sueldo', 'bank', 'BOB', 500000)");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Dólares', 'cash', 'USD', 30000)");
  raw.execute("INSERT INTO categories (name, kind) VALUES ('Comida', 'expense')");
  raw.execute("INSERT INTO loans (person, direction, currency, principal, "
      "start_date) VALUES ('Ana', 'lent', 'BOB', 20000, 1700000000)");
  raw.execute("INSERT INTO transactions (account_id, category_id, kind, amount, "
      "date, note) VALUES (1, 1, 'expense', 2500, 1700000000, 'Almuerzo')");
  raw.execute("INSERT INTO transactions (account_id, kind, amount, date, "
      "loan_id) VALUES (1, 'loan_out', 20000, 1700000100, 1)");
  raw.execute("INSERT INTO transactions (account_id, kind, amount, date, "
      "transfer_group, fx_rate_e4, fx_kind) VALUES (2, 'transfer_in', 10000, "
      "1700000200, 3, 117800, 'official')");
  raw.execute("INSERT INTO budgets (category_id, month, currency, limit_amount) "
      "VALUES (1, '2026-11', 'BOB', 150000)");
  raw.execute("INSERT INTO planned_purchases (name, currency, target_price, "
      "saved_so_far) VALUES ('Laptop', 'USD', 80000, 15000)");
  raw.execute("INSERT INTO recurring_rules (title, kind, account_id, amount, "
      "frequency, day_of_month, next_due) "
      "VALUES ('Internet', 'expense', 1, 18000, 'monthly', 10, 1701000000)");
  raw.execute('PRAGMA user_version = 8');
  return raw;
}

void main() {
  test('migra 8 → 9 sin perder datos y deja todo en «Personal»', () async {
    final db = AppDatabase(NativeDatabase.opened(schema8()));

    final spaces = await db.select(db.spaces).get();
    expect(spaces, hasLength(1));
    expect(spaces.single.id, AppDatabase.personalSpaceId);
    expect(spaces.single.name, 'Personal');
    expect(spaces.single.archived, isFalse);

    final txs = await (db.select(db.transactions)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    expect(txs, hasLength(3));
    expect(txs.every((t) => t.spaceId == 1), isTrue);
    expect(txs[0].amount, 2500);
    expect(txs[0].note, 'Almuerzo');
    expect(txs[1].loanId, 1);
    expect(txs[2].fxRateE4, 117800);
    expect(txs[2].transferGroup, 3);

    final rule = await db.select(db.recurringRules).getSingle();
    expect(rule.title, 'Internet');
    expect(rule.spaceId, 1);

    final loan = await db.select(db.loans).getSingle();
    expect(loan.person, 'Ana');
    expect(loan.principal, 20000);

    final budget = await db.select(db.budgets).getSingle();
    expect(budget.limitAmount, 150000);

    final goal = await db.select(db.plannedPurchases).getSingle();
    expect(goal.name, 'Laptop');
    expect(goal.savedSoFar, 15000);
    expect(goal.reserved, isFalse);

    final accounts = await db.select(db.accounts).get();
    expect(accounts.map((a) => a.name), ['BNB sueldo', 'Dólares']);

    for (final empty in [
      db.select(db.fxLots),
      db.select(db.fxDisposals),
      db.select(db.goalContributions),
      db.select(db.attachments),
    ]) {
      expect(await empty.get(), isEmpty);
    }

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), AppDatabase.currentSchemaVersion);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(9));
    await db.close();
  });

  test('crea los índices nuevos al migrar y en una base nueva', () async {
    Future<Set<String>> indexes(AppDatabase db) async {
      final r = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      return {for (final x in r) x.read<String>('name')};
    }

    const wanted = {
      'idx_tx_space_date',
      'idx_fxlots_asset',
      'idx_fxdisp_lot',
      'idx_goalc_purchase',
      'idx_attach_tx',
    };
    final migrated = AppDatabase(NativeDatabase.opened(schema8()));
    expect(await indexes(migrated), containsAll(wanted));
    await migrated.close();

    final fresh = AppDatabase(NativeDatabase.memory());
    expect(await indexes(fresh), containsAll(wanted));
    await fresh.close();
  });

  test('una base nueva (onCreate) llega al mismo resultado', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final spaces = await db.select(db.spaces).get();
    expect(spaces.single.id, AppDatabase.personalSpaceId);
    expect(spaces.single.name, 'Personal');
    expect(await db.select(db.fxLots).get(), isEmpty);
    expect(await db.select(db.attachments).get(), isEmpty);
    await db.close();
  });

  test('borrar un movimiento borra sus recibos (cascada) y los aportes quedan',
      () async {
    final db = AppDatabase(NativeDatabase.opened(schema8()));
    await db.into(db.attachments).insert(
          AttachmentsCompanion.insert(
            transactionId: 1,
            relativePath: 'receipts/a.bin',
            bytes: 1000,
            createdAt: DateTime(2026, 11, 25),
          ),
        );
    await db.into(db.goalContributions).insert(
          GoalContributionsCompanion.insert(
            purchaseId: 1,
            amount: 5000,
            date: DateTime(2026, 11, 25),
          ),
        );
    await (db.delete(db.transactions)..where((t) => t.id.equals(1))).go();
    expect(await db.select(db.attachments).get(), isEmpty);
    expect(await db.select(db.goalContributions).get(), hasLength(1));
    await db.close();
  });

  test('un lote sin costo conocido se guarda con tasa nula', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final id = await db.into(db.fxLots).insert(
          FxLotsCompanion.insert(
            asset: 'USD',
            date: DateTime(2026, 11, 1),
            qtyCents: 30000,
            remainingCents: 30000,
          ),
        );
    final lot = await (db.select(db.fxLots)..where((l) => l.id.equals(id)))
        .getSingle();
    expect(lot.rateE4, isNull);
    expect(lot.remainingCents, 30000);
    await db.close();
  });
}
