import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqlite3/sqlite3.dart';

import '../db/database.dart';
import '../db/open_encrypted_database.dart';
import '../security/db_key_service.dart';
import '../security/lock_timeout.dart';
import 'backup_policy.dart';
import 'receipt_backup.dart';
import 'recovery_code.dart';

class BackupExportResult {
  const BackupExportResult({required this.portable, this.completed = true});

  /// true = cifrado con contraseña (sirve en otro teléfono).
  final bool portable;

  /// false si el usuario cerró el menú de compartir sin elegir destino.
  final bool completed;
}

/// Resultado de «Probar restauración»: nada se reemplaza, solo se mira.
class BackupCheck {
  const BackupCheck({
    required this.schemaVersion,
    required this.accounts,
    required this.transactions,
    required this.events,
    required this.notes,
    this.spaces = 0,
    this.fxLots = 0,
    this.goalContributions = 0,
    this.receipts = 0,
    this.receiptPhotos = 0,
  });

  final int schemaVersion;
  final int accounts;
  final int transactions;
  final int events;
  final int notes;

  /// Espacios, lotes del libro de dólares y aportes a metas (1.7).
  final int spaces;
  final int fxLots;
  final int goalContributions;

  /// Recibos anotados en el respaldo, y cuántos llevan la foto dentro.
  final int receipts;
  final int receiptPhotos;

  bool get hasReceipts => receipts > 0;
}

/// Líneas extra de «Probar restauración»: solo lo que el respaldo trae de 1.7.
List<String> backupCheckExtraLines(BackupCheck c) => [
      if (c.spaces > 0) 'Espacios: ${c.spaces}',
      if (c.fxLots > 0) 'Lotes del libro de dólares: ${c.fxLots}',
      if (c.goalContributions > 0) 'Aportes a metas: ${c.goalContributions}',
      if (c.receipts > 0)
        c.receiptPhotos > 0
            ? 'Recibos: ${c.receipts} (con foto)'
            : 'Recibos: ${c.receipts} (sin fotos en este respaldo)',
    ];

/// Ningún código o contraseña probado abre el archivo. SQLCipher no distingue
/// «código equivocado» de «archivo que no es un respaldo».
class BackupPassphraseException implements Exception {
  const BackupPassphraseException();

  @override
  String toString() => 'No se pudo abrir el respaldo con ese código.';
}

/// Contraseñas a probar: el código normalizado y, por si es un respaldo viejo
/// con contraseña propia, el texto tal cual.
List<String> passphraseCandidates(String input) {
  final raw = input.trim();
  if (raw.isEmpty) return const [];
  if (isValidRecoveryCode(raw)) {
    return [normalizeRecoveryCode(raw), raw];
  }
  return [raw];
}

class BackupService {
  BackupService(this._db, {DbKeyService? keys, ReceiptBackupBridge? receipts})
      : _keys = keys ?? DbKeyService(),
        _receipts = receipts;

  final AppDatabase _db;
  final DbKeyService _keys;
  final ReceiptBackupBridge? _receipts;

  Future<File> databaseFile() => encryptedDbFile();

  int get _maxSchema => AppDatabase.currentSchemaVersion;

  Future<void> _checkpoint() async {
    try {
      await _db.customStatement('PRAGMA wal_checkpoint(FULL);');
    } catch (_) {}
  }

  /// Crea el archivo cifrado con [passphrase] en la carpeta temporal.
  /// Quien lo llama debe borrarlo cuando termine de usarlo.
  ///
  /// Con [includeReceipts] el archivo lleva las fotos de los recibos (más
  /// grande); sin él no lleva ni fotos ni filas de recibos.
  Future<File> createBackupFile({
    required String passphrase,
    DateTime? at,
    bool includeReceipts = false,
  }) async {
    if (passphrase.trim().length < 10) {
      throw ArgumentError('La contraseña del respaldo es muy corta');
    }
    await _checkpoint();
    final key = await _keys.getOrCreateKey();
    final tmp = await getTemporaryDirectory();
    final out = File(
      p.join(tmp.path, BackupPolicy.fileName(at ?? DateTime.now())),
    );
    await exportWithPassphrase(
      deviceKey: key,
      passphrase: passphrase.trim(),
      destPath: out.path,
      onExported: (db) => writeReceiptsIntoBackup(
        db,
        include: includeReceipts,
        bridge: _receipts,
      ),
    );
    return out;
  }

  /// Exporta respaldo cifrado con [passphrase] y lo comparte.
  Future<BackupExportResult> exportAndShare({
    required String passphrase,
    bool includeReceipts = false,
  }) async {
    final now = DateTime.now();
    final out = await createBackupFile(
      passphrase: passphrase,
      at: now,
      includeReceipts: includeReceipts,
    );
    final stamp = DateFormat('yyyy-MM-dd_HHmm').format(now);
    try {
      final shared = await ExternalActivity.run(() => SharePlus.instance.share(
        ShareParams(
          files: [XFile(out.path, mimeType: 'application/octet-stream')],
          subject: 'Respaldo Bitácora $stamp',
          text:
              'Respaldo cifrado de Bitácora ($stamp). '
              'Sin el código de recuperación no se puede abrir. '
              'Guárdalo en un lugar privado.',
        ),
      ));
      return BackupExportResult(
        portable: true,
        completed: shared.status != ShareResultStatus.dismissed,
      );
    } finally {
      try {
        if (await out.exists()) await out.delete();
      } catch (_) {}
    }
  }

  /// «Probar restauración»: descifra [path] con el código, abre una copia
  /// temporal, revisa el esquema y cuenta filas. **No** toca la base actual.
  Future<BackupCheck> checkBackup(String path, String codeOrPassphrase) async {
    final src = File(path);
    if (!await src.exists()) {
      throw StateError('Archivo de respaldo no encontrado');
    }
    final key = await _keys.getOrCreateKey();
    final tmpDir = await getTemporaryDirectory();
    final staging = File(
      p.join(
        tmpDir.path,
        'bitacora_check_${DateTime.now().millisecondsSinceEpoch}.sqlite',
      ),
    );
    try {
      var opened = false;
      for (final candidate in passphraseCandidates(codeOrPassphrase)) {
        try {
          await importPassphraseBackupToStaging(
            sourcePath: path,
            passphrase: candidate,
            deviceKey: key,
            stagingPath: staging.path,
          );
          opened = true;
          break;
        } catch (_) {}
      }
      if (!opened) throw const BackupPassphraseException();
      final db = await openEncryptedRaw(staging.path, key);
      try {
        final row = db.select('PRAGMA user_version;');
        final version = row.isEmpty ? 0 : (row.first.values.first as int? ?? 0);
        if (version > _maxSchema) {
          throw FormatException(
            'Este respaldo es de una versión más nueva ($version). '
            'Actualiza Bitácora.',
          );
        }
        _assertExpectedTables(db);
        int count(String table) {
          final r = db.select('SELECT COUNT(*) AS c FROM $table');
          return r.first['c'] as int;
        }
        final names = {
          for (final r in db.select(
            "SELECT name FROM sqlite_master WHERE type='table'",
          ))
            r['name'] as String,
        };
        int countIf(String table) => names.contains(table) ? count(table) : 0;
        return BackupCheck(
          schemaVersion: version,
          accounts: count('accounts'),
          transactions: count('transactions'),
          events: count('events'),
          notes: countIf('notes'),
          spaces: countIf('spaces'),
          fxLots: countIf('fx_lots'),
          goalContributions: countIf('goal_contributions'),
          receipts: countIf('attachments'),
          receiptPhotos: countIf(receiptBlobsTable),
        );
      } finally {
        db.dispose();
      }
    } finally {
      for (final suffix in ['', '-wal', '-shm']) {
        final f = File('${staging.path}$suffix');
        try {
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  void _validatePlainSqlite(File src) {
    final raf = src.openSync();
    try {
      final header = raf.readSync(16);
      if (!looksLikeSqliteHeader(header)) {
        throw FormatException(
          'El archivo no parece un respaldo válido de Bitácora',
        );
      }
    } finally {
      raf.closeSync();
    }

    final db = sqlite3.open(src.path, mode: OpenMode.readOnly);
    try {
      final row = db.select('PRAGMA user_version;');
      final version = row.isEmpty ? 0 : (row.first.values.first as int? ?? 0);
      if (version > _maxSchema) {
        throw FormatException(
          'Este respaldo es de una versión más nueva ($version). '
          'Actualiza Bitácora e inténtalo de nuevo.',
        );
      }
      _assertExpectedTables(db);
    } finally {
      db.dispose();
    }
  }

  void _assertExpectedTables(Database db) {
    final rows = db.select(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    final names = {for (final r in rows) r['name'] as String};
    const required = {
      'accounts',
      'categories',
      'transactions',
      'loans',
      'events',
    };
    for (final t in required) {
      if (!names.contains(t)) {
        throw FormatException(
          'El respaldo no parece de Bitácora (falta la tabla $t)',
        );
      }
    }
  }

  Future<bool> _tryValidateEncrypted(File src, String key) async {
    try {
      final db = await openEncryptedRaw(src.path, key);
      try {
        final row = db.select('PRAGMA user_version;');
        final version = row.isEmpty ? 0 : (row.first.values.first as int? ?? 0);
        if (version > _maxSchema) {
          throw FormatException(
            'Este respaldo es de una versión más nueva ($version).',
          );
        }
        _assertExpectedTables(db);
        return true;
      } finally {
        db.dispose();
      }
    } catch (_) {
      return false;
    }
  }

  /// Reemplaza la base. [passphrase] hace falta si el archivo está cifrado
  /// con contraseña de respaldo (no la clave del Keystore).
  Future<void> replaceDatabaseFrom(
    String sourcePath, {
    String? passphrase,
  }) async {
    final src = File(sourcePath);
    if (!await src.exists()) {
      throw StateError('Archivo de respaldo no encontrado');
    }

    final key = await _keys.getOrCreateKey();
    final dest = await encryptedDbFile();
    final dir = dest.parent;
    final tmpDir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final staging = File(p.join(tmpDir.path, 'bitacora_import_$stamp.sqlite'));
    final safety = File(p.join(tmpDir.path, 'bitacora_pre_import_$stamp.sqlite'));

    final raf = await src.open();
    final hdr = await raf.read(16);
    await raf.close();
    final isPlain = looksLikeSqliteHeader(hdr);

    if (isPlain) {
      // Legado: respaldos viejos en claro.
      _validatePlainSqlite(src);
      await src.copy(staging.path);
      await encryptPlainFileInPlace(staging.path, key);
    } else if (passphrase != null && passphrase.trim().isNotEmpty) {
      var opened = false;
      for (final candidate in passphraseCandidates(passphrase)) {
        try {
          await importPassphraseBackupToStaging(
            sourcePath: sourcePath,
            passphrase: candidate,
            deviceKey: key,
            stagingPath: staging.path,
            receipts: _receipts,
          );
          opened = true;
          break;
        } catch (_) {}
      }
      if (!opened) throw const BackupPassphraseException();
      // Validar versión del staging
      final check = await openEncryptedRaw(staging.path, key);
      try {
        final row = check.select('PRAGMA user_version;');
        final version = row.isEmpty ? 0 : (row.first.values.first as int? ?? 0);
        if (version > _maxSchema) {
          throw FormatException(
            'Este respaldo es de una versión más nueva ($version).',
          );
        }
        _assertExpectedTables(check);
      } finally {
        check.dispose();
      }
    } else {
      final ok = await _tryValidateEncrypted(src, key);
      if (!ok) {
        throw FormatException(
          'Este respaldo está cifrado. Indica la contraseña con la que lo exportaste.',
        );
      }
      await src.copy(staging.path);
    }

    final stagingCheck = await openEncryptedRaw(staging.path, key);
    stagingCheck.dispose();

    var hadSafety = false;
    if (await dest.exists()) {
      await dest.copy(safety.path);
      hadSafety = true;
    }

    final destNew = File('${dest.path}.new');
    if (await destNew.exists()) await destNew.delete();

    var importOk = false;
    try {
      await staging.copy(destNew.path);
      final checkNew = await openEncryptedRaw(destNew.path, key);
      checkNew.dispose();

      for (final suffix in ['', '-wal', '-shm']) {
        final f = File(p.join(dir.path, '$encryptedDbName.sqlite$suffix'));
        if (await f.exists()) await f.delete();
      }
      final legacy = await plaintextLegacyFile();
      for (final suffix in ['', '-wal', '-shm']) {
        final f = File('${legacy.path}$suffix');
        if (await f.exists()) await f.delete();
      }

      await destNew.rename(dest.path);
      if (!await dest.exists()) {
        throw StateError('No se pudo escribir la base restaurada');
      }
      importOk = true;
    } catch (e) {
      if (await destNew.exists()) {
        try {
          await destNew.delete();
        } catch (_) {}
      }
      if (hadSafety && await safety.exists()) {
        try {
          for (final suffix in ['', '-wal', '-shm']) {
            final f =
                File(p.join(dir.path, '$encryptedDbName.sqlite$suffix'));
            if (await f.exists()) await f.delete();
          }
          await safety.copy(dest.path);
          if (!await dest.exists()) {
            throw StateError(
              'Falló el import y no se pudo restaurar la base anterior.',
            );
          }
          await safety.delete();
        } catch (_) {
          throw StateError(
            'No se pudo restaurar. Si tienes una copia, recupérala desde Respaldo.',
          );
        }
      }
      rethrow;
    } finally {
      if (await staging.exists()) await staging.delete();
      if (importOk && await safety.exists()) await safety.delete();
    }
  }

  /// Busca entre [similarRecoveryCodes] el que abre [path]. No toca la base.
  Future<String?> findSimilarCode(String path, String typed) =>
      firstPassphraseThatOpens(path, similarRecoveryCodes(typed));

  Future<int> databaseSizeBytes() async {
    final f = await databaseFile();
    if (!await f.exists()) return 0;
    return f.length();
  }
}

