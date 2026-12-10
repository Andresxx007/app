import 'package:bitacora/core/db/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Base al estilo esquema 10 (1.8–1.10), con un pasanaku y un movimiento.
sql.Database schema10() {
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
CREATE TABLE transactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT, account_id INTEGER NOT NULL,
  category_id INTEGER NULL, kind TEXT NOT NULL, amount INTEGER NOT NULL,
  date INTEGER NOT NULL, note TEXT NULL, loan_id INTEGER NULL,
  investment_id INTEGER NULL, transfer_group INTEGER NULL,
  fx_rate_e4 INTEGER NULL, fx_kind TEXT NULL, space_id INTEGER NULL DEFAULT 1
);
CREATE TABLE loans (
  id INTEGER PRIMARY KEY AUTOINCREMENT, person TEXT NOT NULL,
  direction TEXT NOT NULL, currency TEXT NOT NULL, principal INTEGER NOT NULL,
  interest_bps INTEGER NOT NULL DEFAULT 0, start_date INTEGER NOT NULL,
  due_date INTEGER NULL, status TEXT NOT NULL DEFAULT 'open', note TEXT NULL,
  source_transaction_id INTEGER NULL
);
CREATE TABLE pasanaku_groups (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  currency TEXT NOT NULL, quota_cents INTEGER NOT NULL, frequency TEXT NOT NULL,
  start_date INTEGER NOT NULL, participants INTEGER NOT NULL,
  my_turn INTEGER NOT NULL, account_id INTEGER NULL,
  archived INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL
);
CREATE TABLE pasanaku_rounds (
  id INTEGER PRIMARY KEY AUTOINCREMENT, group_id INTEGER NOT NULL
    REFERENCES pasanaku_groups (id) ON DELETE CASCADE,
  round_number INTEGER NOT NULL, date INTEGER NOT NULL,
  collector_name TEXT NULL, paid INTEGER NOT NULL DEFAULT 0,
  paid_at INTEGER NULL, collected INTEGER NOT NULL DEFAULT 0,
  collected_at INTEGER NULL, transaction_id INTEGER NULL,
  collection_transaction_id INTEGER NULL
);
''');
  raw.execute("INSERT INTO spaces (id, name) VALUES (1, 'Personal')");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Efectivo', 'cash', 'BOB', 100000)");
  raw.execute("INSERT INTO transactions (account_id, kind, amount, date, note) "
      "VALUES (1, 'expense', 1500, 1700000000, 'Pan')");
  raw.execute(
    "INSERT INTO pasanaku_groups (name, currency, quota_cents, frequency, "
    "start_date, participants, my_turn, created_at) VALUES "
    "('Oficina', 'BOB', 10000, 'monthly', 1700000000, 5, 2, 1700000000)",
  );
  raw.execute('PRAGMA user_version = 10');
  return raw;
}

void main() {
  test('migra 10→11 y conserva datos; crea tablas del grupo', () async {
    final raw = schema10();
    final db = AppDatabase(NativeDatabase.opened(raw));
    addTearDown(db.close);

    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(11));
    final ver = await db.customSelect('PRAGMA user_version').getSingle();
    expect(ver.read<int>('user_version'), AppDatabase.currentSchemaVersion);

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(1));
    expect(txs.single.note, 'Pan');

    final groups = await db.select(db.pasanakuGroups).get();
    expect(groups, hasLength(1));
    expect(groups.single.name, 'Oficina');

    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name IN ('share_groups','share_group_members','share_group_events') "
          'ORDER BY name',
        )
        .get();
    expect(
      tables.map((r) => r.read<String>('name')).toList(),
      [
        'share_group_events',
        'share_group_members',
        'share_groups',
      ],
    );

    final idx = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='index' "
          "AND name = 'idx_share_event_uuid'",
        )
        .get();
    expect(idx, hasLength(1));
  });

  test('onCreate del esquema 11 incluye las tablas de grupos', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name LIKE 'share_group%'",
        )
        .get();
    expect(tables.length, 3);
  });

  test('índice único evita dos veces el mismo event_uuid en un grupo', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final gid = await db.into(db.shareGroups).insert(
          ShareGroupsCompanion.insert(
            uuid: 'g-1',
            name: 'Casa',
            createdAt: DateTime.utc(2026, 12, 1),
          ),
        );
    Future<void> insertEvent() => db.into(db.shareGroupEvents).insert(
          ShareGroupEventsCompanion.insert(
            groupId: gid,
            eventUuid: 'same',
            authorUuid: 'me',
            kind: 'member_join',
            payloadJson: '{}',
            occurredAt: DateTime.utc(2026, 12, 1),
            receivedAt: DateTime.utc(2026, 12, 1),
          ),
        );
    await insertEvent();
    await expectLater(insertEvent(), throwsA(anything));
  });
}
