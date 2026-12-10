import 'package:bitacora/core/db/database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;

/// Esquema 16 mínimo: planned_purchases sin columna kind.
sql.Database schema16() {
  final raw = sql.sqlite3.openInMemory();
  raw.execute('''
CREATE TABLE planned_purchases (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  currency TEXT NOT NULL,
  target_price INTEGER NOT NULL,
  saved_so_far INTEGER NOT NULL DEFAULT 0,
  target_date INTEGER NULL,
  status TEXT NOT NULL DEFAULT 'planned',
  reserved INTEGER NOT NULL DEFAULT 0
);
''');
  raw.execute(
    "INSERT INTO planned_purchases (name, currency, target_price, saved_so_far) "
    "VALUES ('Celular', 'BOB', 250000, 50000)",
  );
  raw.execute('PRAGMA user_version = 16');
  return raw;
}

void main() {
  test('migra 16→17: planned_purchases.kind = purchase por defecto', () async {
    final db = AppDatabase(NativeDatabase.opened(schema16()));
    addTearDown(db.close);
    expect(AppDatabase.currentSchemaVersion, 17);
    final ver = await db.customSelect('PRAGMA user_version').getSingle();
    expect(ver.read<int>('user_version'), 17);

    final rows = await db.select(db.plannedPurchases).get();
    expect(rows, hasLength(1));
    expect(rows.single.kind, plannedKindPurchase);
    expect(rows.single.name, 'Celular');
    expect(rows.single.savedSoFar, 50000);
  });
}
