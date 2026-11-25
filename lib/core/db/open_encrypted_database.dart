import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import '../backup/receipt_backup.dart';
import '../security/db_key_service.dart';

/// Archivo cifrado nuevo. El legado plano era `bitacora.sqlite`.
const encryptedDbName = 'bitacora_enc';

/// Main isolate: workaround + override + temp dir (VACUUM/export en Android).
Future<void> setupSqlCipherMainIsolate() async {
  if (Platform.isAndroid) {
    await applyWorkaroundToOpenSqlCipherOnOldAndroidVersions();
  }
  open.overrideFor(OperatingSystem.android, openCipherOnAndroid);
  final cache = await getTemporaryDirectory();
  sqlite3.tempDirectory = cache.path;
}

void setupSqlCipherBackgroundIsolate({String? tempDirectory}) {
  open.overrideFor(OperatingSystem.android, openCipherOnAndroid);
  if (tempDirectory != null) {
    sqlite3.tempDirectory = tempDirectory;
  }
}

bool _hasSqlCipher(Database database) {
  try {
    return database.select('PRAGMA cipher_version;').isNotEmpty;
  } catch (_) {
    return false;
  }
}

String _escape(String s) => DbKeyService.escapeSqlString(s);

Future<Directory> _docsDir() => getApplicationDocumentsDirectory();

Future<File> plaintextLegacyFile() async {
  final dir = await _docsDir();
  return File(p.join(dir.path, 'bitacora.sqlite'));
}

Future<File> encryptedDbFile() async {
  final dir = await _docsDir();
  return File(p.join(dir.path, '$encryptedDbName.sqlite'));
}

Future<void> _deleteDbSidecars(String basePath) async {
  for (final suffix in ['', '-wal', '-shm']) {
    final f = File('$basePath$suffix');
    if (await f.exists()) await f.delete();
  }
}

/// Aplica la clave en formato crudo `x'<hex>'` (sin PBKDF2 por apertura).
void applyCipherKey(Database db, String key) {
  if (!_hasSqlCipher(db)) {
    throw UnsupportedError('SQLCipher no disponible');
  }
  final hex = DbKeyService.keyHex(key);
  db.execute('PRAGMA key = "x\'$hex\'"');
  // Lecturas que fallan con clave incorrecta (SQLITE_NOTADB).
  db.select('PRAGMA user_version;');
  db.select('SELECT count(*) AS c FROM sqlite_master;');
}

/// Abre con la clave en texto (legado) y rekey a formato crudo (T10b).
Future<void> migrateDeviceKeyToRawIfNeeded(String key) async {
  final keys = DbKeyService();
  if (await keys.usesRawKeyFormat()) return;

  final enc = await encryptedDbFile();
  if (!await enc.exists()) {
    await keys.markRawKeyFormat();
    return;
  }

  await setupSqlCipherMainIsolate();
  final db = sqlite3.open(enc.path);
  try {
    if (!_hasSqlCipher(db)) {
      throw UnsupportedError('SQLCipher no disponible');
    }
    // Formato viejo: passphrase = string base64 → PBKDF2 interno.
    db.execute("PRAGMA key = '${_escape(key)}'");
    db.select('PRAGMA user_version;');
    db.select('SELECT count(*) AS c FROM sqlite_master;');

    final hex = DbKeyService.keyHex(key);
    db.execute('PRAGMA rekey = "x\'$hex\'"');
    db.select('PRAGMA user_version;');
    db.select('SELECT count(*) AS c FROM sqlite_master;');
  } catch (_) {
    // ¿Ya estaba en crudo? Probar y marcar.
    try {
      db.dispose();
    } catch (_) {}
    final retry = sqlite3.open(enc.path);
    try {
      applyCipherKey(retry, key);
      await keys.markRawKeyFormat();
      return;
    } finally {
      retry.dispose();
    }
  } finally {
    try {
      db.dispose();
    } catch (_) {}
  }
  await keys.markRawKeyFormat();
}

Future<bool> _canOpenEncrypted(String path, String key) async {
  try {
    final db = await openEncryptedRaw(path, key);
    db.dispose();
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> _canOpenEncryptedLegacyPassphrase(String path, String key) async {
  try {
    await setupSqlCipherMainIsolate();
    final db = sqlite3.open(path);
    try {
      if (!_hasSqlCipher(db)) return false;
      db.execute("PRAGMA key = '${_escape(key)}'");
      db.select('PRAGMA user_version;');
      return true;
    } finally {
      db.dispose();
    }
  } catch (_) {
    return false;
  }
}

Future<void> migratePlaintextIfNeeded(String key) async {
  final plain = await plaintextLegacyFile();
  final enc = await encryptedDbFile();
  final hasPlain = await plain.exists();
  final hasEnc = await enc.exists();

  if (hasEnc) {
    if (await _canOpenEncrypted(enc.path, key) ||
        await _canOpenEncryptedLegacyPassphrase(enc.path, key)) {
      // Migración ya hecha (o pendiente de rekey); limpia legado si quedó.
      if (hasPlain) await _deleteDbSidecars(plain.path);
      return;
    }
    // Enc huérfano / clave incorrecta.
    if (!hasPlain) {
      throw StateError(
        'La base cifrada no abre con la clave del dispositivo. '
        'Restaura un respaldo portable.',
      );
    }
    await _deleteDbSidecars(enc.path);
  }

  if (!hasPlain) return; // instalación limpia → Drift crea enc nueva

  final tmp = File('${enc.path}.tmp');
  if (await tmp.exists()) await tmp.delete();

  await setupSqlCipherMainIsolate();

  final plaintextDb = sqlite3.open(plain.path)
    ..execute("VACUUM INTO '${_escape(tmp.path)}'");
  plaintextDb.dispose();

  final toEncrypt = sqlite3.open(tmp.path);
  try {
    if (!_hasSqlCipher(toEncrypt)) {
      throw UnsupportedError(
        'SQLCipher no está disponible en este dispositivo.',
      );
    }
    final hex = DbKeyService.keyHex(key);
    toEncrypt.execute('PRAGMA rekey = "x\'$hex\'"');
    applyCipherKey(toEncrypt, key);
  } catch (e) {
    toEncrypt.dispose();
    if (await tmp.exists()) await tmp.delete();
    rethrow;
  }
  toEncrypt.dispose();

  await tmp.rename(enc.path);
  await _deleteDbSidecars(plain.path);
}

/// Abre Drift + SQLCipher. La clave vive en el Keystore.
QueryExecutor openEncryptedExecutor() {
  return LazyDatabase(() async {
    await setupSqlCipherMainIsolate();
    final keys = DbKeyService();
    final enc = await encryptedDbFile();
    final plain = await plaintextLegacyFile();
    final hasEnc = await enc.exists();
    final hasPlain = await plain.exists();

    // Enc sin clave y sin plano legado = datos irrecuperables sin respaldo.
    if (hasEnc && !await keys.hasKey() && !hasPlain) {
      throw StateError(
        'Se perdió la clave de cifrado del Keystore. Restaura un respaldo '
        'portable o reinstala la app.',
      );
    }

    final key = await keys.getOrCreateKey();
    // Primero passphrase→raw (si hay enc legado); luego plano→enc con clave cruda.
    await migrateDeviceKeyToRawIfNeeded(key);
    await migratePlaintextIfNeeded(key);

    final file = await encryptedDbFile();
    final cachePath = (await getTemporaryDirectory()).path;
    return NativeDatabase.createInBackground(
      file,
      isolateSetup: () {
        // Sin platform channels aquí; el .so ya se cargó en el isolate principal.
        setupSqlCipherBackgroundIsolate(tempDirectory: cachePath);
      },
      setup: (rawDb) {
        applyCipherKey(rawDb, key);
        rawDb.execute('PRAGMA journal_mode = WAL');
        rawDb.execute('PRAGMA synchronous = NORMAL');
        rawDb.execute('PRAGMA foreign_keys = ON');
      },
    );
  });
}

Future<Database> openEncryptedRaw(String path, String key) async {
  await setupSqlCipherMainIsolate();
  final db = sqlite3.open(path);
  try {
    applyCipherKey(db, key);
    return db;
  } catch (e) {
    db.dispose();
    rethrow;
  }
}

Future<void> exportEncryptedCopy({
  required String key,
  required String destPath,
}) async {
  final src = await encryptedDbFile();
  if (!await src.exists()) {
    throw StateError('No hay base cifrada para exportar');
  }
  final db = await openEncryptedRaw(src.path, key);
  try {
    final dest = File(destPath);
    if (await dest.exists()) await dest.delete();
    db.execute("VACUUM INTO '${_escape(destPath)}'");
  } finally {
    db.dispose();
  }
}

/// Respaldo portable en claro (legado; preferir [exportWithPassphrase]).
Future<void> exportPlaintextCopy({
  required String key,
  required String destPath,
}) async {
  final src = await encryptedDbFile();
  if (!await src.exists()) {
    throw StateError('No hay base cifrada para exportar');
  }
  final dest = File(destPath);
  if (await dest.exists()) await dest.delete();

  final db = await openEncryptedRaw(src.path, key);
  try {
    final version =
        db.select('PRAGMA main.user_version;').first.values.first as int;
    db.execute("ATTACH DATABASE '${_escape(destPath)}' AS plaintext KEY ''");
    db.execute("SELECT sqlcipher_export('plaintext')");
    // sqlcipher_export no copia user_version de forma fiable.
    db.execute('PRAGMA plaintext.user_version = $version');
    db.execute('DETACH DATABASE plaintext');
  } finally {
    db.dispose();
  }
}

/// Respaldo portable cifrado con contraseña del usuario (SQLCipher).
/// El archivo **no** empieza con "SQLite format 3".
///
/// [onExported] (opcional) corre con la copia ya hecha y adjunta como ackup;
/// sirve para sumar o quitar los recibos. Sin él, la copia es idéntica a la base.
Future<void> exportWithPassphrase({
  required String deviceKey,
  required String passphrase,
  required String destPath,
  Future<void> Function(Database db)? onExported,
}) async {
  final src = await encryptedDbFile();
  if (!await src.exists()) {
    throw StateError('No hay base cifrada para exportar');
  }
  if (passphrase.length < 10) {
    throw ArgumentError('La contraseña debe tener al menos 10 caracteres');
  }
  final dest = File(destPath);
  if (await dest.exists()) await dest.delete();

  final db = await openEncryptedRaw(src.path, deviceKey);
  try {
    final version =
        db.select('PRAGMA main.user_version;').first.values.first as int;
    db.execute(
      "ATTACH DATABASE '${_escape(destPath)}' AS backup "
      "KEY '${_escape(passphrase)}'",
    );
    db.execute("SELECT sqlcipher_export('backup')");
    if (onExported != null) await onExported(db);
    db.execute('PRAGMA backup.user_version = $version');
    db.execute('DETACH DATABASE backup');
  } finally {
    db.dispose();
  }
}

/// Prueba [candidates] contra el respaldo cifrado [sourcePath] en otro isolate
/// (cada intento tarda) y devuelve la primera que lo abre. Solo lee.
Future<String?> firstPassphraseThatOpens(
  String sourcePath,
  List<String> candidates,
) async {
  if (candidates.isEmpty) return null;
  await setupSqlCipherMainIsolate();
  final tempDir = sqlite3.tempDirectory;
  return Isolate.run(() {
    setupSqlCipherBackgroundIsolate(tempDirectory: tempDir);
    for (final c in candidates) {
      final db = sqlite3.open(sourcePath, mode: OpenMode.readOnly);
      try {
        db.execute("PRAGMA key = '${DbKeyService.escapeSqlString(c)}'");
        db.select('SELECT count(*) AS c FROM sqlite_master;');
        return c;
      } catch (_) {
        // Código incorrecto: sigue con el próximo.
      } finally {
        db.dispose();
      }
    }
    return null;
  });
}

/// Abre un respaldo con contraseña y lo reexporta cifrado con la clave del dispositivo.
///
/// Con [receipts], las fotos que lleve el respaldo se vuelven a guardar cifradas
/// en este teléfono y la tabla temporal de fotos no pasa a la base. Sin él (por
/// ejemplo en «Probar restauración») no se escribe nada fuera de [stagingPath].
Future<void> importPassphraseBackupToStaging({
  required String sourcePath,
  required String passphrase,
  required String deviceKey,
  required String stagingPath,
  ReceiptBackupBridge? receipts,
}) async {
  await setupSqlCipherMainIsolate();
  final staging = File(stagingPath);
  if (await staging.exists()) await staging.delete();

  final src = sqlite3.open(sourcePath);
  try {
    if (!_hasSqlCipher(src)) {
      throw UnsupportedError('SQLCipher no disponible');
    }
    src.execute("PRAGMA key = '${_escape(passphrase)}'");
    // Fuerza lectura (falla si la contraseña es incorrecta).
    src.select('PRAGMA user_version;');
    src.select('SELECT count(*) AS c FROM sqlite_master;');

    final version =
        src.select('PRAGMA main.user_version;').first.values.first as int? ?? 0;

    final restored = await restoreReceiptsFromBackup(src, receipts);

    final hex = DbKeyService.keyHex(deviceKey);
    src.execute(
      "ATTACH DATABASE '${_escape(stagingPath)}' AS staging "
      "KEY \"x'$hex'\"",
    );
    src.execute("SELECT sqlcipher_export('staging')");
    if (receipts != null) {
      cleanReceiptsInStaging(src, restored);
      try {
        src.execute('VACUUM staging');
      } catch (_) {
        // Solo achica el archivo; si no se puede, la base queda igual de válida.
      }
    }
    src.execute('PRAGMA staging.user_version = $version');
    src.execute('DETACH DATABASE staging');
  } finally {
    src.dispose();
  }

  // Verifica que el staging abre con la clave del dispositivo.
  final check = await openEncryptedRaw(stagingPath, deviceKey);
  check.dispose();
}

/// Cifra un archivo SQLite plano in-place (tras copiar a staging).
Future<void> encryptPlainFileInPlace(String path, String key) async {
  await setupSqlCipherMainIsolate();
  final db = sqlite3.open(path);
  try {
    if (!_hasSqlCipher(db)) {
      throw UnsupportedError('SQLCipher no disponible');
    }
    final hex = DbKeyService.keyHex(key);
    db.execute('PRAGMA rekey = "x\'$hex\'"');
    applyCipherKey(db, key);
  } finally {
    db.dispose();
  }
}

bool looksLikeSqliteHeader(List<int> header) {
  if (header.length < 16) return false;
  return String.fromCharCodes(header).startsWith('SQLite format 3');
}
