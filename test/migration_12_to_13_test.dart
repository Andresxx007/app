import 'package:bitacora/core/db/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Esquema 12 mínimo (Libreta) para subir a 13.
sql.Database schema12() {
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
CREATE TABLE spaces (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  color_value INTEGER NULL, archived INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE categories (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kind TEXT NOT NULL,
  icon_code INTEGER NULL, archived INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE transactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT, account_id INTEGER NOT NULL,
  category_id INTEGER NULL, kind TEXT NOT NULL, amount INTEGER NOT NULL,
  date INTEGER NOT NULL, note TEXT NULL, loan_id INTEGER NULL,
  investment_id INTEGER NULL, transfer_group INTEGER NULL,
  fx_rate_e4 INTEGER NULL, fx_kind TEXT NULL, space_id INTEGER NULL DEFAULT 1
);
CREATE TABLE shopping_lists (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open', show_prices INTEGER NOT NULL DEFAULT 0,
  is_template INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL,
  closed_at INTEGER NULL, space_id INTEGER NULL
);
CREATE TABLE list_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT, list_id INTEGER NOT NULL
    REFERENCES shopping_lists(id) ON DELETE CASCADE,
  label TEXT NOT NULL, qty REAL NULL, unit TEXT NULL,
  est_price_cents INTEGER NULL, checked INTEGER NOT NULL DEFAULT 0,
  sort_order INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE open_tabs (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  note TEXT NULL, archived INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL, space_id INTEGER NULL
);
CREATE TABLE tab_entries (
  id INTEGER PRIMARY KEY AUTOINCREMENT, tab_id INTEGER NOT NULL
    REFERENCES open_tabs(id) ON DELETE CASCADE,
  kind TEXT NOT NULL, amount INTEGER NOT NULL, date INTEGER NOT NULL,
  note TEXT NULL, transaction_id INTEGER NULL
);
''');
  raw.execute("INSERT INTO spaces (id, name) VALUES (1, 'Personal')");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Efectivo', 'cash', 'BOB', 500000)");
  raw.execute(
    "INSERT INTO shopping_lists (name, created_at) VALUES ('Mercado', 1700000000)",
  );
  raw.execute('PRAGMA user_version = 12');
  return raw;
}

void main() {
  test('migra 12→13: crea Garaje y categorías; conserva Libreta', () async {
    final db = AppDatabase(NativeDatabase.opened(schema12()));
    addTearDown(db.close);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(13));
    final ver = await db.customSelect('PRAGMA user_version').getSingle();
    expect(ver.read<int>('user_version'), AppDatabase.currentSchemaVersion);

    final lists = await db.select(db.shoppingLists).get();
    expect(lists.single.name, 'Mercado');

    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name IN "
          "('vehicles','fuel_fills','odometer_readings') ORDER BY name",
        )
        .get();
    expect(tables.map((r) => r.read<String>('name')).toList(), [
      'fuel_fills',
      'odometer_readings',
      'vehicles',
    ]);

    final cats = await db.customSelect(
      "SELECT id FROM categories WHERE name = 'Combustible' AND kind = 'expense'",
    ).get();
    expect(cats, isNotEmpty);
  });
}
