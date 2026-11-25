import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

import 'package:bitacora/core/backup/auto_backup.dart';
import 'package:bitacora/core/backup/backup_service.dart';
import 'package:bitacora/core/backup/receipt_backup.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/recibos/receipt_cipher.dart';
import 'package:bitacora/features/recibos/receipt_repository.dart';

import 'helpers/receipt_fakes.dart';

/// Las funciones de respaldo con SQLCipher solo corren en el teléfono. Aquí se
/// prueba lo que se les engancha (recibos dentro y fuera del respaldo) con
/// SQLite común: `VACUUM INTO` hace de `sqlcipher_export`.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory work;
  late Directory phoneA;
  late Directory phoneB;
  late String livePath;
  late ReceiptRepository repoA;
  late AppDatabase dbA;
  late Uint8List photo;

  Uint8List small(int shade) => Uint8List.fromList(
    img.encodeJpg(
      img.Image(width: 120, height: 90)..clear(img.ColorRgb8(shade, 80, 200)),
    ),
  );

  setUp(() async {
    work = await Directory.systemTemp.createTemp('resp_recibos');
    phoneA = await Directory(p.join(work.path, 'a')).create();
    phoneB = await Directory(p.join(work.path, 'b')).create();
    livePath = p.join(work.path, 'live.sqlite');
    dbA = AppDatabase(NativeDatabase(File(livePath)));
    repoA = ReceiptRepository(
      dbA,
      cipher: FakeCipher(),
      baseDir: () async => phoneA,
    );
    final acc = await dbA
        .into(dbA.accounts)
        .insert(
          AccountsCompanion.insert(
            name: 'Banco',
            currency: 'BOB',
            type: 'bank',
            initialBalance: const Value(100000),
          ),
        );
    final tx = await FinanceRepository(dbA).addTransaction(
      accountId: acc,
      kind: 'expense',
      amount: 2500,
      date: DateTime(2026, 11, 25),
    );
    photo = small(30);
    await repoA.attach(tx, photo);
    await repoA.attach(tx, small(200));
    await dbA.close();
  });

  tearDown(() async {
    if (await work.exists()) await work.delete(recursive: true);
  });

  /// Copia la base viva y la deja adjunta como `backup`, como en el export.
  raw.Database openWithBackup(String destName) {
    final dest = p.join(work.path, destName);
    final live = raw.sqlite3.open(livePath);
    live.execute("VACUUM INTO '${dest.replaceAll("'", "''")}'");
    live.execute("ATTACH DATABASE '${dest.replaceAll("'", "''")}' AS backup");
    return live;
  }

  int count(raw.Database db, String sql) =>
      db.select(sql).first.values.first as int;

  test('sin «Incluir recibos» el respaldo no lleva fotos ni filas', () async {
    final db = openWithBackup('excluido.sqlite');
    addTearDown(db.dispose);
    await writeReceiptsIntoBackup(db, include: false, bridge: repoA);
    expect(count(db, 'SELECT COUNT(*) FROM backup.attachments'), 0);
    final tables = db
        .select("SELECT name FROM backup.sqlite_master WHERE type='table'")
        .map((r) => r['name'] as String)
        .toSet();
    expect(tables.contains(receiptBlobsTable), isFalse);
    // La base viva no se toca.
    expect(count(db, 'SELECT COUNT(*) FROM main.attachments'), 2);
  });

  test('con «Incluir recibos» las fotos viajan en el respaldo', () async {
    final db = openWithBackup('incluido.sqlite');
    addTearDown(db.dispose);
    await writeReceiptsIntoBackup(db, include: true, bridge: repoA);
    expect(count(db, 'SELECT COUNT(*) FROM backup.attachments'), 2);
    expect(count(db, 'SELECT COUNT(*) FROM backup.$receiptBlobsTable'), 2);
    final first = db
        .select('SELECT jpeg FROM backup.$receiptBlobsTable LIMIT 1')
        .first['jpeg'] as Uint8List;
    expect(img.decodeJpg(first), isNotNull); // dentro del respaldo va la foto
  });

  test('un recibo que no se puede leer no rompe el respaldo', () async {
    final rows = raw.sqlite3.open(livePath);
    final path =
        rows
                .select('SELECT relative_path FROM attachments LIMIT 1')
                .first
                .columnAt(0)
            as String;
    rows.dispose();
    await File(p.join(phoneA.path, path)).delete();
    final db = openWithBackup('roto.sqlite');
    addTearDown(db.dispose);
    await writeReceiptsIntoBackup(db, include: true, bridge: repoA);
    expect(count(db, 'SELECT COUNT(*) FROM backup.$receiptBlobsTable'), 1);
    expect(count(db, 'SELECT COUNT(*) FROM backup.attachments'), 1);
  });

  test('restaurar en otro teléfono vuelve a cifrar y las fotos abren', () async {
    // Respaldo con fotos.
    var db = openWithBackup('respaldo.sqlite');
    await writeReceiptsIntoBackup(db, include: true, bridge: repoA);
    db.dispose();
    final backupPath = p.join(work.path, 'respaldo.sqlite');

    // «Teléfono nuevo»: otra carpeta y otra clave de cifrado.
    final cipherB = FakeCipher(mask: 0x33);
    final repoB = ReceiptRepository(
      AppDatabase(NativeDatabase.memory()),
      cipher: cipherB,
      baseDir: () async => phoneB,
    );
    final src = raw.sqlite3.open(backupPath);
    final stagingPath = p.join(work.path, 'staging.sqlite');
    final restored = await restoreReceiptsFromBackup(src, repoB);
    expect(restored, hasLength(2));
    src.execute("VACUUM INTO '$stagingPath'"); // hace de sqlcipher_export
    src.execute("ATTACH DATABASE '$stagingPath' AS staging");
    cleanReceiptsInStaging(src, restored);
    expect(
      src
          .select("SELECT name FROM staging.sqlite_master WHERE name=?", [
            receiptBlobsTable,
          ])
          .isEmpty,
      isTrue,
    );
    expect(count(src, 'SELECT COUNT(*) FROM staging.attachments'), 2);
    src.dispose();

    // La base restaurada ve los recibos y se abren con la clave del teléfono B.
    final restoredDb = AppDatabase(NativeDatabase(File(stagingPath)));
    addTearDown(restoredDb.close);
    final repoB2 = ReceiptRepository(
      restoredDb,
      cipher: cipherB,
      baseDir: () async => phoneB,
    );
    final rows = await restoredDb.select(restoredDb.attachments).get();
    expect(rows, hasLength(2));
    final shown = await repoB2.readImage(rows.first);
    expect(img.decodeJpg(shown), isNotNull);
    // Y no se abren con la clave del otro teléfono: están cifrados de nuevo.
    final wrong = ReceiptRepository(
      restoredDb,
      cipher: FakeCipher(),
      baseDir: () async => phoneB,
    );
    await expectLater(
      wrong.readImage(rows.first),
      throwsA(isA<ReceiptException>()),
    );
  });

  test('si una foto no se pudo guardar, su fila no queda colgando', () async {
    final db = openWithBackup('parcial.sqlite');
    await writeReceiptsIntoBackup(db, include: true, bridge: repoA);
    db.dispose();
    final src = raw.sqlite3.open(p.join(work.path, 'parcial.sqlite'));
    final stagingPath = p.join(work.path, 'st2.sqlite');
    final restored = await restoreReceiptsFromBackup(src, repoA);
    final partial = {restored.first};
    src.execute("VACUUM INTO '$stagingPath'");
    src.execute("ATTACH DATABASE '$stagingPath' AS staging");
    cleanReceiptsInStaging(src, partial);
    expect(count(src, 'SELECT COUNT(*) FROM staging.attachments'), 1);
    src.dispose();
  });

  test('un respaldo sin la tabla de fotos no restaura nada y no falla', () async {
    final db = openWithBackup('simple.sqlite');
    await writeReceiptsIntoBackup(db, include: false, bridge: repoA);
    db.dispose();
    final src = raw.sqlite3.open(p.join(work.path, 'simple.sqlite'));
    addTearDown(src.dispose);
    expect(await restoreReceiptsFromBackup(src, repoA), isEmpty);
  });

  test('«Incluir recibos» viene apagado y se recuerda al cambiarlo', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = BackupPrefs(await SharedPreferences.getInstance());
    expect(prefs.includeReceipts, isFalse);
    await prefs.setIncludeReceipts(true);
    expect(
      BackupPrefs(await SharedPreferences.getInstance()).includeReceipts,
      isTrue,
    );
  });

  test('Probar restauración cuenta espacios, libro, aportes y recibos', () {
    const c = BackupCheck(
      schemaVersion: 9,
      accounts: 1,
      transactions: 2,
      events: 0,
      notes: 0,
      spaces: 2,
      fxLots: 3,
      goalContributions: 4,
      receipts: 5,
      receiptPhotos: 5,
    );
    expect(c.hasReceipts, isTrue);
    expect(c.spaces + c.fxLots + c.goalContributions + c.receipts, 14);
    expect(backupCheckExtraLines(c), [
      'Espacios: 2',
      'Lotes del libro de dólares: 3',
      'Aportes a metas: 4',
      'Recibos: 5 (con foto)',
    ]);
    expect(
      backupCheckExtraLines(
        const BackupCheck(
          schemaVersion: 9,
          accounts: 0,
          transactions: 0,
          events: 0,
          notes: 0,
          receipts: 2,
        ),
      ),
      ['Recibos: 2 (sin fotos en este respaldo)'],
    );
  });
}
