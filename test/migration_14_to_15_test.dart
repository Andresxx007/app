import 'package:bitacora/core/db/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Esquema 14 mínimo (Garaje completo) para subir a 15.
sql.Database schema14() {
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
CREATE TABLE vehicles (
  id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
  kind TEXT NOT NULL DEFAULT 'auto', fuel_type TEXT NOT NULL,
  initial_odometer_km INTEGER NOT NULL DEFAULT 0,
  tank_capacity_ml INTEGER NULL, default_space_id INTEGER NULL,
  archived INTEGER NOT NULL DEFAULT 0
);
''');
  raw.execute("INSERT INTO spaces (id, name) VALUES (1, 'Personal')");
  raw.execute(
    "INSERT INTO vehicles (name, kind, fuel_type, initial_odometer_km) "
    "VALUES ('Corolla', 'auto', 'gasolina', 10000)",
  );
  raw.execute(
    "INSERT INTO vehicles (name, kind, fuel_type, initial_odometer_km) "
    "VALUES ('Hilux', 'camioneta', 'diesel', 20000)",
  );
  raw.execute(
    "INSERT INTO vehicles (name, kind, fuel_type, initial_odometer_km) "
    "VALUES ('Boxer', 'moto', 'gasolina', 5000)",
  );
  raw.execute('PRAGMA user_version = 14');
  return raw;
}

void main() {
  test('migra 14→15: agrega art_key y rellena según tipo', () async {
    final db = AppDatabase(NativeDatabase.opened(schema14()));
    addTearDown(db.close);
    expect(AppDatabase.currentSchemaVersion, greaterThanOrEqualTo(15));
    final ver = await db.customSelect('PRAGMA user_version').getSingle();
    expect(ver.read<int>('user_version'), AppDatabase.currentSchemaVersion);

    final rows = await db.select(db.vehicles).get();
    final byName = {for (final v in rows) v.name: v};
    expect(byName['Corolla']!.artKey, 'sedan');
    expect(byName['Hilux']!.artKey, 'pickup');
    expect(byName['Boxer']!.artKey, 'moto');
  });
}
