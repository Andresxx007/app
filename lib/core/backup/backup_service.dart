import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqlite3/sqlite3.dart';

import '../db/database.dart';
import '../db/open_encrypted_database.dart';
import '../security/db_key_service.dart';

class BackupExportResult {
  const BackupExportResult({required this.file, required this.portable});

  final File file;
  /// true = se puede restaurar en otro teléfono; false = solo este Keystore.
  final bool portable;
}

class BackupService {
  BackupService(this._db, {DbKeyService? keys})
      : _keys = keys ?? DbKeyService();

  final AppDatabase _db;
  final DbKeyService _keys;

  /// Debe coincidir con AppDatabase.schemaVersion.
  static const maxSupportedSchema = 3;

  Future<File> databaseFile() => encryptedDbFile();

  Future<void> _checkpoint() async {
    try {
      await _db.customStatement('PRAGMA wal_checkpoint(FULL);');
    } catch (_) {}
  }

  /// Respaldo para compartir. Prefiere portable (en claro); si falla, cifrado
  /// solo-dispositivo y lo indica en [BackupExportResult.portable].
  Future<BackupExportResult> exportAndShare() async {
    await _checkpoint();
    final key = await _keys.getOrCreateKey();
    final stamp = DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now());
    final tmp = await getTemporaryDirectory();
    final out = File(p.join(tmp.path, 'bitacora_$stamp.db'));

    var portable = true;
    try {
      await exportPlaintextCopy(key: key, destPath: out.path);
    } catch (_) {
      await exportEncryptedCopy(key: key, destPath: out.path);
      portable = false;
    }

    final note = portable
        ? 'Respaldo portable de Bitácora ($stamp). Guárdalo en un lugar privado.'
        : 'Respaldo cifrado solo de este teléfono ($stamp). '
            'No sirve en otro dispositivo; vuelve a exportar si puedes.';

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(out.path, mimeType: 'application/octet-stream')],
        subject: 'Respaldo Bitácora $stamp',
        text: note,
      ),
    );
    return BackupExportResult(file: out, portable: portable);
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
      if (version > maxSupportedSchema) {
        throw FormatException(
          'Este respaldo es de una versión más nueva ($version). '
          'Actualiza Bitácora e inténtalo de nuevo.',
        );
      }
    } finally {
      db.dispose();
    }
  }

  Future<bool> _tryValidateEncrypted(File src, String key) async {
    try {
      final db = await openEncryptedRaw(src.path, key);
      try {
        final row = db.select('PRAGMA user_version;');
        final version = row.isEmpty ? 0 : (row.first.values.first as int? ?? 0);
        if (version > maxSupportedSchema) {
          throw FormatException(
            'Este respaldo es de una versión más nueva ($version).',
          );
        }
        return true;
      } finally {
        db.dispose();
      }
    } catch (_) {
      return false;
    }
  }

  /// Reemplaza la base con [sourcePath] (plano o cifrado con la clave local).
  Future<void> replaceDatabaseFrom(String sourcePath) async {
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
      _validatePlainSqlite(src);
      await src.copy(staging.path);
      await encryptPlainFileInPlace(staging.path, key);
    } else {
      final ok = await _tryValidateEncrypted(src, key);
      if (!ok) {
        throw FormatException(
          'No se pudo abrir el respaldo. Si es de otro teléfono, exporta un '
          'respaldo portable desde esa app (archivo .db en claro protegido por ti).',
        );
      }
      await src.copy(staging.path);
    }

    // Valida staging ANTES de tocar la DB en vivo.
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
              'Falló el import y no se pudo restaurar la base anterior. '
              'Copia de seguridad en: ${safety.path}',
            );
          }
          await safety.delete();
        } catch (rollbackErr) {
          throw StateError(
            'Falló el import ($e) y el rollback ($rollbackErr). '
            'Si existe, recupera: ${safety.path}',
          );
        }
      }
      rethrow;
    } finally {
      if (await staging.exists()) await staging.delete();
      if (importOk && await safety.exists()) await safety.delete();
    }
  }

  Future<int> databaseSizeBytes() async {
    final f = await databaseFile();
    if (!await f.exists()) return 0;
    return f.length();
  }
}
