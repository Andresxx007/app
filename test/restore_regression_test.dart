import 'dart:io';

import 'package:bitacora/core/db/database.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sql;

import 'migration_5_to_6_test.dart' show schema5;
import 'migration_6_to_7_test.dart' show schema6;
import 'migration_7_to_8_test.dart' show schema7;
import 'migration_8_to_9_test.dart' show schema8;
import 'migration_9_to_10_test.dart' show schema9;

/// Restaurar un respaldo de cualquier versión anterior: el archivo (ya con la
/// clave del teléfono) se abre con la versión actual, se migra y no pierde nada.
///
/// El cifrado con contraseña (SQLCipher) solo corre en el teléfono; aquí se
/// prueba lo que viene después: la base restaurada, sea de la versión que sea.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory work;

  setUp(() async => work = await Directory.systemTemp.createTemp('restaura'));
  tearDown(() async {
    try {
      if (await work.exists()) await work.delete(recursive: true);
    } on PathAccessException {
      // Windows a veces deja el .sqlite bloqueado un instante tras cerrar.
    }
  });

  /// Deja la base [raw] como archivo, como queda tras restaurar un respaldo.
  String asFile(sql.Database raw, String name) {
    final path = p.join(work.path, name);
    raw.execute("VACUUM INTO '${path.replaceAll("'", "''")}'");
    return path;
  }

  /// Filas de las tablas que ese esquema ya tenía (los esquemas viejos de
  /// prueba no traen todas).
  Map<String, int> counts(sql.Database db, List<String> tables) {
    final existing = {
      for (final r in db.select("SELECT name FROM sqlite_master WHERE type='table'"))
        r['name'] as String,
    };
    return {
      for (final t in tables.where(existing.contains))
        t: db.select('SELECT COUNT(*) AS c FROM $t').first['c'] as int,
    };
  }

  const common = ['accounts', 'categories', 'transactions', 'loans'];

  final builders = <int, sql.Database Function()>{
    5: schema5,
    6: schema6,
    7: schema7,
    8: schema8,
    9: schema9,
  };

  for (final entry in builders.entries) {
    test('restaurar un respaldo del esquema ${entry.key}', () async {
      final raw = entry.value();
      final before = counts(raw, common);
      final balanceBefore =
          raw
                  .select(
                    'SELECT COALESCE(SUM(CASE WHEN kind IN '
                    "('income','transfer_in','loan_in','invest_in') "
                    'THEN amount ELSE -amount END), 0) AS s FROM transactions',
                  )
                  .first['s']
              as int;
      final path = asFile(raw, 'v${entry.key}.sqlite');
      raw.dispose();

      final db = AppDatabase(NativeDatabase(File(path)));
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), AppDatabase.currentSchemaVersion);

      // Nada se perdió (las categorías de Garaje 1.12 se agregan al migrar).
      final after = <String, int>{
        for (final t in before.keys)
          t: (await db.customSelect('SELECT COUNT(*) AS c FROM $t').getSingle())
              .read<int>('c'),
      };
      for (final e in before.entries) {
        if (e.key == 'categories') {
          expect(after[e.key]!, greaterThanOrEqualTo(e.value));
        } else {
          expect(after[e.key], e.value, reason: e.key);
        }
      }
      expect(before.keys, containsAll(['accounts', 'transactions']));
      final txs = await db.select(db.transactions).get();
      const inKinds = {'income', 'transfer_in', 'loan_in', 'invest_in'};
      final balanceAfter = txs.fold<int>(
        0,
        (s, t) => s + (inKinds.contains(t.kind) ? t.amount : -t.amount),
      );
      expect(balanceAfter, balanceBefore);

      // Y la base queda sana y con lo nuevo listo.
      final spaces = await db.select(db.spaces).get();
      expect(spaces.first.name, 'Personal');
      if (entry.key < 9) {
        expect(spaces, hasLength(1));
        expect(txs.every((t) => t.spaceId == 1), isTrue);
      } else {
        expect(spaces, hasLength(2));
        expect(txs.first.spaceId, 2); // lo que el usuario ya había separado
      }
      final integrity = await db.customSelect('PRAGMA integrity_check').get();
      expect(integrity.single.read<String>('integrity_check'), 'ok');
      final fk = await db.customSelect('PRAGMA foreign_key_check').get();
      expect(fk, isEmpty);

      // Se puede usar lo nuevo sobre la base restaurada.
      await db.into(db.pasanakuGroups).insert(
        PasanakuGroupsCompanion.insert(
          name: 'Oficina',
          currency: 'BOB',
          quotaCents: 10000,
          frequency: 'weekly',
          startDate: DateTime(2026, 12, 1),
          participants: 5,
          myTurn: 2,
          createdAt: DateTime(2026, 11, 25),
        ),
      );
      await db.into(db.fxLots).insert(
        FxLotsCompanion.insert(
          asset: 'USD',
          date: DateTime(2026, 11, 1),
          qtyCents: 10000,
          remainingCents: 10000,
        ),
      );
      await db.into(db.attachments).insert(
        AttachmentsCompanion.insert(
          transactionId: txs.first.id,
          relativePath: 'receipts/x.bin',
          bytes: 10,
          createdAt: DateTime(2026, 11, 25),
        ),
      );
      expect(await db.select(db.fxLots).get(), hasLength(1));
      await db.close();
    });
  }

  test('restaurar un respaldo nuevo (esquema actual) con todo lo de la 1.7', () async {
    final src = sql.sqlite3.open(p.join(work.path, 'nuevo.sqlite'));
    final live = AppDatabase(NativeDatabase.opened(src));
    final acc = await live.into(live.accounts).insert(
      AccountsCompanion.insert(
        name: 'Banco',
        currency: 'BOB',
        type: 'bank',
        initialBalance: const Value(100000),
      ),
    );
    final space = await live.into(live.spaces).insert(
      SpacesCompanion.insert(name: 'Pris Studio'),
    );
    final tx = await live.into(live.transactions).insert(
      TransactionsCompanion.insert(
        accountId: acc,
        kind: 'expense',
        amount: 4000,
        date: DateTime(2026, 11, 25),
        spaceId: Value(space),
      ),
    );
    await live.into(live.fxLots).insert(
      FxLotsCompanion.insert(
        asset: 'USD',
        date: DateTime(2026, 11, 1),
        qtyCents: 30000,
        remainingCents: 30000,
        rateE4: const Value(95000),
      ),
    );
    final goal = await live.into(live.plannedPurchases).insert(
      PlannedPurchasesCompanion.insert(
        name: 'Laptop',
        currency: 'BOB',
        targetPrice: 800000,
      ),
    );
    await live.into(live.goalContributions).insert(
      GoalContributionsCompanion.insert(
        purchaseId: goal,
        amount: 5000,
        date: DateTime(2026, 11, 25),
      ),
    );
    await live.into(live.attachments).insert(
      AttachmentsCompanion.insert(
        transactionId: tx,
        relativePath: 'receipts/a.bin',
        bytes: 1234,
        createdAt: DateTime(2026, 11, 25),
      ),
    );
    final copy = asFile(src, 'copia.sqlite');
    await live.close();

    final restored = AppDatabase(NativeDatabase(File(copy)));
    expect(await restored.select(restored.spaces).get(), hasLength(2));
    expect((await restored.select(restored.fxLots).getSingle()).rateE4, 95000);
    expect(await restored.select(restored.goalContributions).get(), hasLength(1));
    final receipt = await restored.select(restored.attachments).getSingle();
    expect(receipt.bytes, 1234);
    expect(
      (await restored.select(restored.transactions).getSingle()).spaceId,
      space,
    );
    final version = await restored.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), AppDatabase.currentSchemaVersion);
    await restored.close();
  });
}
