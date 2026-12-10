import 'package:bitacora/core/db/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Esquema 15 mínimo para subir a 16 (Mi plata).
sql.Database schema15() {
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
CREATE TABLE budgets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category_id INTEGER NOT NULL REFERENCES categories(id),
  month TEXT NOT NULL, currency TEXT NOT NULL, limit_amount INTEGER NOT NULL
);
CREATE TABLE vehicles (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  kind TEXT NOT NULL DEFAULT 'auto', fuel_type TEXT NOT NULL,
  initial_odometer_km INTEGER NOT NULL DEFAULT 0,
  tank_capacity_ml INTEGER NULL, default_space_id INTEGER NULL,
  archived INTEGER NOT NULL DEFAULT 0, art_key TEXT NOT NULL DEFAULT 'sedan'
);
''');
  raw.execute(
    "INSERT INTO categories (id, name, kind) VALUES (1, 'Comida', 'expense')",
  );
  raw.execute(
    "INSERT INTO budgets (category_id, month, currency, limit_amount) "
    "VALUES (1, '2026-12', 'BOB', 120000)",
  );
  raw.execute('PRAGMA user_version = 15');
  return raw;
}

void main() {
  test('migra 15→16: tablas del plan y plazos fijos; budgets intactos', () async {
    final db = AppDatabase(NativeDatabase.opened(schema15()));
    addTearDown(db.close);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(16));
    final ver = await db.customSelect('PRAGMA user_version').getSingle();
    expect(ver.read<int>('user_version'), AppDatabase.currentSchemaVersion);

    final tables = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name IN ('month_plans','plan_envelopes','term_deposits')",
    ).get();
    expect(tables.map((r) => r.read<String>('name')).toSet(), {
      'month_plans',
      'plan_envelopes',
      'term_deposits',
    });

    final budgets = await db.select(db.budgets).get();
    expect(budgets, hasLength(1));
    expect(budgets.first.limitAmount, 120000);
  });
}
