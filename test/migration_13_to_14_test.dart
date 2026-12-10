import 'package:bitacora/core/db/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Esquema 13 mínimo (Garaje parte 1) para subir a 14.
sql.Database schema13() {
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
CREATE TABLE vehicles (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  kind TEXT NOT NULL DEFAULT 'auto', fuel_type TEXT NOT NULL,
  initial_odometer_km INTEGER NOT NULL DEFAULT 0,
  tank_capacity_ml INTEGER NULL, default_space_id INTEGER NULL,
  archived INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE fuel_fills (
  id INTEGER PRIMARY KEY AUTOINCREMENT, vehicle_id INTEGER NOT NULL
    REFERENCES vehicles(id) ON DELETE CASCADE,
  date INTEGER NOT NULL, odometer_km INTEGER NOT NULL,
  volume_milli INTEGER NOT NULL, fuel_type TEXT NOT NULL,
  price_cents_per_unit INTEGER NOT NULL, total_cents INTEGER NOT NULL,
  full_tank INTEGER NOT NULL DEFAULT 0, station TEXT NULL,
  transaction_id INTEGER NULL, space_id INTEGER NULL
);
CREATE TABLE odometer_readings (
  id INTEGER PRIMARY KEY AUTOINCREMENT, vehicle_id INTEGER NOT NULL
    REFERENCES vehicles(id) ON DELETE CASCADE,
  date INTEGER NOT NULL, odometer_km INTEGER NOT NULL, source TEXT NOT NULL
);
''');
  raw.execute("INSERT INTO spaces (id, name) VALUES (1, 'Personal')");
  raw.execute(
    "INSERT INTO vehicles (name, fuel_type, initial_odometer_km) "
    "VALUES ('Corolla', 'gasolina', 10000)",
  );
  raw.execute('PRAGMA user_version = 13');
  return raw;
}

void main() {
  test('migra 13→actual: crea mantenimiento/documentos y art_key', () async {
    final db = AppDatabase(NativeDatabase.opened(schema13()));
    addTearDown(db.close);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(14));
    final ver = await db.customSelect('PRAGMA user_version').getSingle();
    expect(ver.read<int>('user_version'), AppDatabase.currentSchemaVersion);

    final vehicles = await db.select(db.vehicles).get();
    expect(vehicles.single.name, 'Corolla');
    expect(vehicles.single.artKey, isNotEmpty);

    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' AND name IN "
          "('maintenance_tasks','service_records','vehicle_documents') "
          'ORDER BY name',
        )
        .get();
    expect(tables.map((r) => r.read<String>('name')).toList(), [
      'maintenance_tasks',
      'service_records',
      'vehicle_documents',
    ]);
  });
}
