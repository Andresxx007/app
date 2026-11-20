import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlcipher_flutter_libs/sqlcipher_flutter_libs.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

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

/// Aplica la clave y exige lectura real (evita que Drift haga onCreate sobre
/// un archivo cifrado con clave incorrecta).
void applyCipherKey(Database db, String key) {
  if (!_hasSqlCipher(db)) {
    throw UnsupportedError('SQLCipher no disponible');
  }
  db.execute("PRAGMA key = '${_escape(key)}'");
  // Lecturas que fallan con clave incorrecta (SQLITE_NOTADB).
  db.select('PRAGMA user_version;');
  db.select('SELECT count(*) AS c FROM sqlite_master;');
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

Future<void> migratePlaintextIfNeeded(String key) async {
  final plain = await plaintextLegacyFile();
  final enc = await encryptedDbFile();
  final hasPlain = await plain.exists();
  final hasEnc = await enc.exists();

  if (hasEnc) {
    if (await _canOpenEncrypted(enc.path, key)) {
      // Migración ya hecha; limpia legado si quedó.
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
    toEncrypt.execute("PRAGMA rekey = '${_escape(key)}'");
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

/// Respaldo portable en claro (para compartir / otro teléfono).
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
    db.execute("ATTACH DATABASE '${_escape(destPath)}' AS plaintext KEY ''");
    db.execute("SELECT sqlcipher_export('plaintext')");
    db.execute('DETACH DATABASE plaintext');
  } finally {
    db.dispose();
  }
}

/// Cifra un archivo SQLite plano in-place (tras copiar a staging).
Future<void> encryptPlainFileInPlace(String path, String key) async {
  await setupSqlCipherMainIsolate();
  final db = sqlite3.open(path);
  try {
    if (!_hasSqlCipher(db)) {
      throw UnsupportedError('SQLCipher no disponible');
    }
    db.execute("PRAGMA rekey = '${_escape(key)}'");
    applyCipherKey(db, key);
  } finally {
    db.dispose();
  }
}

bool looksLikeSqliteHeader(List<int> header) {
  if (header.length < 16) return false;
  return String.fromCharCodes(header).startsWith('SQLite format 3');
}
