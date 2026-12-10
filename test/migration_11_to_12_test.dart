import 'package:bitacora/core/db/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Esquema 11 mínimo (grupos) para subir a 12.
sql.Database schema11() {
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
CREATE TABLE share_groups (
  id INTEGER PRIMARY KEY AUTOINCREMENT, uuid TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL, invite_hint TEXT NULL, created_at INTEGER NOT NULL,
  archived INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE share_group_members (
  id INTEGER PRIMARY KEY AUTOINCREMENT, group_id INTEGER NOT NULL
    REFERENCES share_groups(id) ON DELETE CASCADE,
  member_uuid TEXT NOT NULL, display_name TEXT NOT NULL,
  is_self INTEGER NOT NULL DEFAULT 0, joined_at INTEGER NOT NULL
);
CREATE TABLE share_group_events (
  id INTEGER PRIMARY KEY AUTOINCREMENT, group_id INTEGER NOT NULL
    REFERENCES share_groups(id) ON DELETE CASCADE,
  event_uuid TEXT NOT NULL, author_uuid TEXT NOT NULL, kind TEXT NOT NULL,
  payload_json TEXT NOT NULL, occurred_at INTEGER NOT NULL,
  received_at INTEGER NOT NULL
);
''');
  raw.execute("INSERT INTO spaces (id, name) VALUES (1, 'Personal')");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Efectivo', 'cash', 'BOB', 500000)");
  raw.execute(
    "INSERT INTO share_groups (uuid, name, created_at) "
    "VALUES ('g-1', 'Casa', 1700000000)",
  );
  raw.execute('PRAGMA user_version = 11');
  return raw;
}

void main() {
  test('migra 11→12 y conserva grupos; crea tablas de Libreta', () async {
    final db = AppDatabase(NativeDatabase.opened(schema11()));
    addTearDown(db.close);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(12));
    final ver = await db.customSelect('PRAGMA user_version').getSingle();
    expect(ver.read<int>('user_version'), AppDatabase.currentSchemaVersion);

    final groups = await db.select(db.shareGroups).get();
    expect(groups.single.name, 'Casa');

    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name IN "
          "('shopping_lists','list_items','open_tabs','tab_entries') "
          'ORDER BY name',
        )
        .get();
    expect(tables.map((r) => r.read<String>('name')).toList(), [
      'list_items',
      'open_tabs',
      'shopping_lists',
      'tab_entries',
    ]);
  });
}
