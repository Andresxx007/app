import 'package:bitacora/core/db/database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Base tal como quedaba en el esquema 7 (solo las tablas que importan para
/// comprobar que la migración 8 no pierde datos).
sql.Database _schema7() {
  final raw = sql.sqlite3.openInMemory();
  raw.execute('''
CREATE TABLE planned_purchases (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  currency TEXT NOT NULL,
  target_price INTEGER NOT NULL,
  saved_so_far INTEGER NOT NULL DEFAULT 0,
  target_date INTEGER NULL,
  status TEXT NOT NULL DEFAULT 'planned'
);
CREATE TABLE accounts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  type TEXT NOT NULL,
  currency TEXT NOT NULL,
  bank_code TEXT NULL,
  last_four TEXT NULL,
  card_color INTEGER NULL,
  initial_balance INTEGER NOT NULL DEFAULT 0,
  declared_balance INTEGER NULL,
  declared_at INTEGER NULL,
  archived INTEGER NOT NULL DEFAULT 0,
  yield_enabled INTEGER NOT NULL DEFAULT 0,
  yield_rate_bps INTEGER NULL,
  yield_tax_bps INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  icon_code INTEGER NULL,
  archived INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE transactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_id INTEGER NOT NULL,
  category_id INTEGER NULL,
  kind TEXT NOT NULL,
  amount INTEGER NOT NULL,
  date INTEGER NOT NULL,
  note TEXT NULL,
  loan_id INTEGER NULL,
  investment_id INTEGER NULL,
  transfer_group INTEGER NULL,
  fx_rate_e4 INTEGER NULL,
  fx_kind TEXT NULL
);
CREATE TABLE recurring_rules (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  kind TEXT NOT NULL,
  account_id INTEGER NOT NULL,
  category_id INTEGER NULL,
  amount INTEGER NOT NULL,
  frequency TEXT NOT NULL,
  day_of_month INTEGER NULL,
  weekday INTEGER NULL,
  next_due INTEGER NOT NULL,
  end_date INTEGER NULL,
  remind INTEGER NOT NULL DEFAULT 1,
  active INTEGER NOT NULL DEFAULT 1
);
''');
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('BNB sueldo', 'bank', 'BOB', 500000)");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Efectivo', 'cash', 'BOB', 12345)");
  raw.execute("INSERT INTO categories (name, kind) VALUES ('Comida', 'expense')");
  raw.execute("INSERT INTO transactions (account_id, category_id, kind, amount, "
      "date, note) VALUES (1, 1, 'expense', 2500, 1700000000, 'Almuerzo')");
  raw.execute("INSERT INTO recurring_rules (title, kind, account_id, amount, "
      "frequency, day_of_month, next_due) "
      "VALUES ('Internet', 'expense', 1, 18000, 'monthly', 10, 1701000000)");
  raw.execute('PRAGMA user_version = 7');
  return raw;
}

void main() {
  test('migra 7 → 8 sin perder datos y crea las tablas nuevas vacías', () async {
    final db = AppDatabase(NativeDatabase.opened(_schema7()));

    final accounts = await (db.select(db.accounts)
          ..orderBy([(a) => OrderingTerm.asc(a.id)]))
        .get();
    expect(accounts.map((a) => a.name), ['BNB sueldo', 'Efectivo']);
    expect(accounts[0].initialBalance, 500000);

    final tx = await db.select(db.transactions).get();
    expect(tx.single.amount, 2500);
    expect(tx.single.note, 'Almuerzo');

    final rule = await db.select(db.recurringRules).getSingle();
    expect(rule.title, 'Internet');
    expect(rule.amount, 18000);

    expect(await db.select(db.pendingEntries).get(), isEmpty);
    expect(await db.select(db.merchantRules).get(), isEmpty);

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), AppDatabase.currentSchemaVersion);

    final idx = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_pending_status'",
        )
        .get();
    expect(idx, hasLength(1));
    await db.close();
  });

  test('después de migrar se guarda una propuesta con sus valores por defecto',
      () async {
    final db = AppDatabase(NativeDatabase.opened(_schema7()));
    final id = await db.into(db.pendingEntries).insert(
          PendingEntriesCompanion.insert(
            source: 'notification',
            kind: 'income',
            amount: 3500,
            currency: 'BOB',
            occurredAt: DateTime(2026, 11, 24, 10, 30),
            dedupeKey: 'abc123',
            createdAt: DateTime(2026, 11, 24, 10, 31),
          ),
        );
    final row = await (db.select(db.pendingEntries)
          ..where((p) => p.id.equals(id)))
        .getSingle();
    expect(row.status, 'pending');
    expect(row.amount, 3500);
    expect(row.currency, 'BOB');
    expect(row.counterparty, isNull);
    expect(row.accountId, isNull);
    expect(row.categoryId, isNull);
    expect(row.recurringId, isNull);
    await db.close();
  });

  test('la misma propuesta no se guarda dos veces (dedupeKey único)', () async {
    final db = AppDatabase(NativeDatabase.memory());
    PendingEntriesCompanion entry(String key) => PendingEntriesCompanion.insert(
          source: 'notification',
          kind: 'income',
          amount: 100,
          currency: 'BOB',
          occurredAt: DateTime(2026, 11, 24),
          dedupeKey: key,
          createdAt: DateTime(2026, 11, 24),
        );
    await db.into(db.pendingEntries).insert(entry('k1'));
    await expectLater(
      db.into(db.pendingEntries).insert(entry('k1')),
      throwsA(anything),
    );
    await db.into(db.pendingEntries).insert(entry('k2'));
    expect(await db.select(db.pendingEntries).get(), hasLength(2));
    await db.close();
  });

  test('comercio aprendido: nombre único y borrar la categoría no rompe nada',
      () async {
    final db = AppDatabase(NativeDatabase.opened(_schema7()));
    await db.into(db.merchantRules).insert(
          MerchantRulesCompanion.insert(
            normalizedName: 'ana maria mamani quispe',
            categoryId: const Value(1),
            accountId: const Value(1),
          ),
        );
    await expectLater(
      db.into(db.merchantRules).insert(
            MerchantRulesCompanion.insert(
              normalizedName: 'ana maria mamani quispe',
            ),
          ),
      throwsA(anything),
    );
    final rule = await db.select(db.merchantRules).getSingle();
    expect(rule.hits, 1);

    // Borrar la categoría deja el comercio sin categoría (no falla).
    await (db.delete(db.categories)..where((c) => c.id.equals(1))).go();
    // La transacción de ejemplo apuntaba a la categoría; Drift con
    // foreign_keys activas la deja sin categoría.
    final after = await db.select(db.merchantRules).getSingle();
    expect(after.categoryId, isNull);
    expect(after.accountId, 1);
    await db.close();
  });

  test('base nueva (esquema 8) trae las tablas sin datos', () async {
    final db = AppDatabase(NativeDatabase.memory());
    expect(await db.select(db.pendingEntries).get(), isEmpty);
    expect(await db.select(db.merchantRules).get(), isEmpty);
    final idx = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_pending_status'",
        )
        .get();
    expect(idx, hasLength(1));
    await db.close();
  });
}
