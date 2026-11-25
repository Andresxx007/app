import 'package:bitacora/core/db/database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Crea una base con las tablas tal como estaban en el esquema 5
/// (solo las que la migración 6 toca, más movimientos para comprobar
/// que no se pierden datos).
sql.Database _schema5() {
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
  archived INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE exchange_rates (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL DEFAULT 'official',
  bob_per_usd_e4 INTEGER NOT NULL,
  date INTEGER NOT NULL
);
CREATE TABLE transactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  account_id INTEGER NOT NULL,
  kind TEXT NOT NULL,
  amount INTEGER NOT NULL,
  date INTEGER NOT NULL,
  note TEXT NULL
);
''');
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('BNB sueldo', 'bank', 'BOB', 500000)");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Banco dólares', 'bank', 'USD', 10000)");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Efectivo', 'cash', 'BOB', 12345)");
  raw.execute("INSERT INTO accounts (name, type, currency, initial_balance) "
      "VALUES ('Yape', 'wallet', 'BOB', 0)");
  raw.execute("INSERT INTO transactions (account_id, kind, amount, date, note) "
      "VALUES (1, 'expense', 2500, 1700000000, 'Almuerzo')");
  raw.execute("INSERT INTO transactions (account_id, kind, amount, date, note) "
      "VALUES (3, 'income', 9900, 1700000100, 'Sueldo')");
  raw.execute('PRAGMA user_version = 5');
  return raw;
}

void main() {
  test('migra 5 → 6 sin perder datos y deja el interés en cuentas de banco',
      () async {
    final raw = _schema5();
    raw.execute(
      "INSERT INTO exchange_rates (kind, bob_per_usd_e4, date) "
      "VALUES ('official', 69600, 1700000000), "
      "('parallel', 100000, 1700000000)",
    );
    final db = AppDatabase(NativeDatabase.opened(raw));

    final accounts = await (db.select(db.accounts)
          ..orderBy([(a) => OrderingTerm.asc(a.id)]))
        .get();
    expect(accounts.map((a) => a.name),
        ['BNB sueldo', 'Banco dólares', 'Efectivo', 'Yape']);
    expect(accounts.map((a) => a.initialBalance), [500000, 10000, 12345, 0]);

    // Bancos conservan el interés (ahora con tasas visibles y editables).
    expect(accounts[0].yieldEnabled, isTrue);
    expect(accounts[0].yieldRateBps, 200);
    expect(accounts[0].yieldTaxBps, 1300);
    expect(accounts[1].yieldEnabled, isTrue);
    expect(accounts[1].yieldRateBps, 10);
    expect(accounts[1].yieldTaxBps, 1300);

    // Efectivo y billeteras no generan interés.
    expect(accounts[2].yieldEnabled, isFalse);
    expect(accounts[2].yieldRateBps, isNull);
    expect(accounts[2].yieldTaxBps, 0);
    expect(accounts[3].yieldEnabled, isFalse);

    final txCount = await db
        .customSelect('SELECT COUNT(*) AS c FROM transactions')
        .getSingle();
    expect(txCount.read<int>('c'), 2);

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    // La base sube hasta el esquema vigente pasando por la migración 6.
    expect(version.read<int>('user_version'), AppDatabase.currentSchemaVersion);
    await db.close();
  });

  test('quita los tipos de cambio de ejemplo y no inventa uno nuevo', () async {
    final raw = _schema5();
    raw.execute(
      "INSERT INTO exchange_rates (kind, bob_per_usd_e4, date) "
      "VALUES ('official', 69600, 1700000000), "
      "('parallel', 100000, 1700000000)",
    );
    final db = AppDatabase(NativeDatabase.opened(raw));
    final rows = await db.select(db.exchangeRates).get();
    expect(rows, isEmpty);
    await db.close();
  });

  test('conserva los tipos de cambio que el usuario sí guardó', () async {
    final raw = _schema5();
    raw.execute(
      "INSERT INTO exchange_rates (kind, bob_per_usd_e4, date) "
      "VALUES ('official', 69600, 1700000000), "
      "('parallel', 100000, 1700000000), "
      "('official', 117500, 1700500000), "
      "('parallel', 118000, 1700500000)",
    );
    final db = AppDatabase(NativeDatabase.opened(raw));
    final rows = await (db.select(db.exchangeRates)
          ..orderBy([(r) => OrderingTerm.asc(r.id)]))
        .get();
    expect(rows.length, 4);
    expect(rows.map((r) => r.sourceLabel),
        ['oficial', 'paralelo', 'oficial', 'paralelo']);
    expect(rows.map((r) => r.bobPerUsdE4),
        [69600, 100000, 117500, 118000]);
    await db.close();
  });

  test('base nueva (esquema 6) no trae tipo de cambio por defecto', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final rows = await db.select(db.exchangeRates).get();
    expect(rows, isEmpty);
    await db.close();
  });
}
