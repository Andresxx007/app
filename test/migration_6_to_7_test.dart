import 'package:bitacora/core/db/database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Base tal como quedaba en el esquema 6 (solo las tablas que importan para
/// comprobar que la migración 7 no pierde datos).
sql.Database _schema6() {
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
CREATE TABLE exchange_rates (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL DEFAULT 'official',
  bob_per_usd_e4 INTEGER NOT NULL,
  date INTEGER NOT NULL,
  source_label TEXT NOT NULL DEFAULT 'oficial'
);
''');
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance, "
      "yield_enabled, yield_rate_bps, yield_tax_bps) "
      "VALUES ('BNB sueldo', 'bank', 'BOB', 500000, 1, 200, 1300)");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Efectivo', 'cash', 'BOB', 12345)");
  raw.execute("INSERT INTO categories (name, kind) VALUES ('Comida', 'expense')");
  raw.execute("INSERT INTO transactions (account_id, category_id, kind, amount, "
      "date, note) VALUES (1, 1, 'expense', 2500, 1700000000, 'Almuerzo')");
  raw.execute("INSERT INTO exchange_rates (kind, bob_per_usd_e4, date) "
      "VALUES ('official', 117800, 1700500000)");
  raw.execute('PRAGMA user_version = 6');
  return raw;
}

void main() {
  test('migra 6 → 7 sin perder datos y crea RecurringRules vacía', () async {
    final db = AppDatabase(NativeDatabase.opened(_schema6()));

    final accounts = await (db.select(db.accounts)
          ..orderBy([(a) => OrderingTerm.asc(a.id)]))
        .get();
    expect(accounts.map((a) => a.name), ['BNB sueldo', 'Efectivo']);
    expect(accounts[0].initialBalance, 500000);
    expect(accounts[0].yieldEnabled, isTrue);
    expect(accounts[0].yieldRateBps, 200);

    final tx = await db.select(db.transactions).get();
    expect(tx.single.amount, 2500);
    expect(tx.single.note, 'Almuerzo');

    final rate = await db.select(db.exchangeRates).getSingle();
    expect(rate.bobPerUsdE4, 117800);

    expect(await db.select(db.recurringRules).get(), isEmpty);

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), AppDatabase.currentSchemaVersion);

    final idx = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_recurring_due'",
        )
        .get();
    expect(idx, hasLength(1));
    await db.close();
  });

  test('después de migrar se puede guardar y leer un recurrente', () async {
    final db = AppDatabase(NativeDatabase.opened(_schema6()));
    final id = await db.into(db.recurringRules).insert(
          RecurringRulesCompanion.insert(
            title: 'Internet',
            kind: 'expense',
            accountId: 1,
            amount: 18000,
            frequency: 'monthly',
            nextDue: DateTime(2026, 12, 10),
            dayOfMonth: const Value(10),
          ),
        );
    final row = await (db.select(db.recurringRules)
          ..where((r) => r.id.equals(id)))
        .getSingle();
    expect(row.title, 'Internet');
    expect(row.amount, 18000);
    expect(row.remind, isTrue);
    expect(row.active, isTrue);
    expect(row.endDate, isNull);
    expect(row.nextDue, DateTime(2026, 12, 10));
    await db.close();
  });

  test('base nueva (esquema 7) trae RecurringRules sin datos', () async {
    final db = AppDatabase(NativeDatabase.memory());
    expect(await db.select(db.recurringRules).get(), isEmpty);
    await db.close();
  });
}
