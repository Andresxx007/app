import 'package:bitacora/core/db/database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Base tal como quedaba en el esquema 9 (1.7), con datos de todo tipo.
sql.Database schema9() {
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
  fx_rate_e4 INTEGER NULL, fx_kind TEXT NULL, space_id INTEGER NULL DEFAULT 1
);
CREATE TABLE fx_lots (
  id INTEGER PRIMARY KEY AUTOINCREMENT, asset TEXT NOT NULL, date INTEGER NOT NULL,
  qty_cents INTEGER NOT NULL, remaining_cents INTEGER NOT NULL,
  rate_e4 INTEGER NULL, account_id INTEGER NULL REFERENCES accounts (id)
    ON DELETE SET NULL, note TEXT NULL, transfer_group INTEGER NULL
);
CREATE TABLE fx_disposals (
  id INTEGER PRIMARY KEY AUTOINCREMENT, lot_id INTEGER NOT NULL
    REFERENCES fx_lots (id), date INTEGER NOT NULL, qty_cents INTEGER NOT NULL,
  sell_rate_e4 INTEGER NOT NULL, cost_bob_cents INTEGER NULL,
  proceeds_bob_cents INTEGER NOT NULL, transfer_group INTEGER NULL
);
CREATE TABLE planned_purchases (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  currency TEXT NOT NULL, target_price INTEGER NOT NULL,
  saved_so_far INTEGER NOT NULL DEFAULT 0, target_date INTEGER NULL,
  status TEXT NOT NULL DEFAULT 'planned', reserved INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE goal_contributions (
  id INTEGER PRIMARY KEY AUTOINCREMENT, purchase_id INTEGER NOT NULL
    REFERENCES planned_purchases (id) ON DELETE CASCADE,
  amount INTEGER NOT NULL, date INTEGER NOT NULL,
  transaction_id INTEGER NULL REFERENCES transactions (id) ON DELETE SET NULL
);
CREATE TABLE attachments (
  id INTEGER PRIMARY KEY AUTOINCREMENT, transaction_id INTEGER NOT NULL
    REFERENCES transactions (id) ON DELETE CASCADE,
  relative_path TEXT NOT NULL, bytes INTEGER NOT NULL, created_at INTEGER NOT NULL
);
''');
  raw.execute("INSERT INTO spaces (id, name) VALUES (1, 'Personal')");
  raw.execute("INSERT INTO spaces (id, name) VALUES (2, 'Pris Studio')");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('BNB sueldo', 'bank', 'BOB', 500000)");
  raw.execute("INSERT INTO loans (person, direction, currency, principal, "
      "start_date, due_date, note) VALUES ('Ana', 'lent', 'BOB', 20000, "
      "1700000000, 1701000000, 'Almuerzo')");
  raw.execute("INSERT INTO loans (person, direction, currency, principal, "
      "start_date, status) VALUES ('Luis', 'borrowed', 'USD', 5000, "
      "1700000500, 'closed')");
  raw.execute("INSERT INTO transactions (account_id, kind, amount, date, note, "
      "space_id) VALUES (1, 'expense', 2500, 1700000000, 'Almuerzo', 2)");
  raw.execute("INSERT INTO transactions (account_id, kind, amount, date, "
      "loan_id) VALUES (1, 'loan_out', 20000, 1700000100, 1)");
  raw.execute('PRAGMA user_version = 9');
  return raw;
}

void main() {
  test('migra 9 → 10 sin perder datos: préstamos y gastos quedan igual', () async {
    final db = AppDatabase(NativeDatabase.opened(schema9()));

    final loans = await (db.select(db.loans)
          ..orderBy([(l) => OrderingTerm.asc(l.id)]))
        .get();
    expect(loans, hasLength(2));
    expect(loans[0].person, 'Ana');
    expect(loans[0].principal, 20000);
    expect(loans[0].note, 'Almuerzo');
    expect(loans[0].sourceTransactionId, isNull);
    expect(loans[1].status, 'closed');
    expect(loans[1].sourceTransactionId, isNull);

    final txs = await (db.select(db.transactions)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    expect(txs, hasLength(2));
    expect(txs[0].spaceId, 2);
    expect(txs[1].loanId, 1);

    expect(await db.select(db.spaces).get(), hasLength(2));
    expect(await db.select(db.pasanakuGroups).get(), isEmpty);
    expect(await db.select(db.pasanakuRounds).get(), isEmpty);

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), AppDatabase.currentSchemaVersion);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(10));
    await db.close();
  });

  test('después de migrar se puede ligar un préstamo a un gasto', () async {
    final db = AppDatabase(NativeDatabase.opened(schema9()));
    await (db.update(db.loans)..where((l) => l.id.equals(1))).write(
      const LoansCompanion(sourceTransactionId: Value(1)),
    );
    final loan = await (db.select(db.loans)..where((l) => l.id.equals(1)))
        .getSingle();
    expect(loan.sourceTransactionId, 1);
    // Borrar el gasto no borra el préstamo ni se queja por clave foránea.
    await (db.delete(db.transactions)..where((t) => t.id.equals(1))).go();
    expect(await db.select(db.loans).get(), hasLength(2));
    await db.close();
  });

  test('crea los índices nuevos al migrar y en una base nueva', () async {
    Future<Set<String>> indexes(AppDatabase db) async {
      final r = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      return {for (final x in r) x.read<String>('name')};
    }

    const wanted = {'idx_loans_source_tx', 'idx_pasanaku_rounds'};
    final migrated = AppDatabase(NativeDatabase.opened(schema9()));
    expect(await indexes(migrated), containsAll(wanted));
    await migrated.close();

    final fresh = AppDatabase(NativeDatabase.memory());
    expect(await indexes(fresh), containsAll(wanted));
    await fresh.close();
  });

  test('las tablas del pasanaku se crean y la ronda se borra con su grupo', () async {
    final db = AppDatabase(NativeDatabase.opened(schema9()));
    final g = await db.into(db.pasanakuGroups).insert(
          PasanakuGroupsCompanion.insert(
            name: 'Oficina',
            currency: 'BOB',
            quotaCents: 10000,
            frequency: 'weekly',
            startDate: DateTime(2026, 12, 1),
            participants: 8,
            myTurn: 3,
            createdAt: DateTime(2026, 11, 25),
          ),
        );
    await db.into(db.pasanakuRounds).insert(
          PasanakuRoundsCompanion.insert(
            groupId: g,
            roundNumber: 1,
            date: DateTime(2026, 12, 1),
          ),
        );
    expect(await db.select(db.pasanakuRounds).get(), hasLength(1));
    await (db.delete(db.pasanakuGroups)..where((x) => x.id.equals(g))).go();
    expect(await db.select(db.pasanakuRounds).get(), isEmpty);
    await db.close();
  });

  test('una base nueva (onCreate) llega al mismo resultado', () async {
    final db = AppDatabase(NativeDatabase.memory());
    expect(await db.select(db.pasanakuGroups).get(), isEmpty);
    final id = await db.into(db.loans).insert(
          LoansCompanion.insert(
            person: 'Ana',
            direction: 'lent',
            currency: 'BOB',
            principal: 1000,
            startDate: DateTime(2026, 11, 1),
          ),
        );
    final loan = await (db.select(db.loans)..where((l) => l.id.equals(id)))
        .getSingle();
    expect(loan.sourceTransactionId, isNull);
    await db.close();
  });
}
