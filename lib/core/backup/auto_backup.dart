import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'backup_folder.dart';
import 'backup_policy.dart';

/// Estado del respaldo guardado en preferencias (sin datos sensibles).
class BackupPrefs {
  BackupPrefs(this._p);

  final SharedPreferences _p;

  static const _kLast = 'backup_last_at';
  static const _kFirstSeen = 'backup_first_seen_at';
  static const _kFolderUri = 'backup_folder_uri';
  static const _kFolderName = 'backup_folder_name';
  static const _kAutoFailed = 'backup_auto_failed';
  static const _kIncludeReceipts = 'backup_include_receipts';

  DateTime? get lastBackupAt => _read(_kLast);
  DateTime? get firstSeenAt => _read(_kFirstSeen);
  String? get folderUri => _p.getString(_kFolderUri);
  String? get folderName => _p.getString(_kFolderName);
  bool get autoFailed => _p.getBool(_kAutoFailed) ?? false;
  bool get hasFolder => (folderUri ?? '').isNotEmpty;

  /// Referencia para la franja: último respaldo o, si nunca hubo, desde
  /// cuándo se vigila.
  DateTime? get reference => lastBackupAt ?? firstSeenAt;

  Future<void> ensureFirstSeen(DateTime now) async {
    if (firstSeenAt == null) {
      await _p.setString(_kFirstSeen, now.toUtc().toIso8601String());
    }
  }

  Future<void> markBackedUp(DateTime at) async {
    await _p.setString(_kLast, at.toUtc().toIso8601String());
    await _p.setBool(_kAutoFailed, false);
  }

  Future<void> setAutoFailed(bool v) => _p.setBool(_kAutoFailed, v);

  /// ¿El respaldo lleva las fotos de los recibos? Apagado por defecto.
  bool get includeReceipts => _p.getBool(_kIncludeReceipts) ?? false;

  Future<void> setIncludeReceipts(bool v) => _p.setBool(_kIncludeReceipts, v);

  Future<void> setFolder(String uri, String name) async {
    await _p.setString(_kFolderUri, uri);
    await _p.setString(_kFolderName, name);
    await _p.setBool(_kAutoFailed, false);
  }

  Future<void> clearFolder() async {
    await _p.remove(_kFolderUri);
    await _p.remove(_kFolderName);
    await _p.setBool(_kAutoFailed, false);
  }

  DateTime? _read(String key) {
    final raw = _p.getString(key);
    if (raw == null) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }
}

enum AutoBackupOutcome { notDue, noFolder, noCode, done, failed }

/// Respaldo automático: al abrir la app (o volver a primer plano), si pasaron
/// más de 7 días, crea el archivo cifrado con el código y lo deja en la
/// carpeta elegida. No usa trabajos en segundo plano.
class AutoBackupRunner {
  AutoBackupRunner({
    required this.prefs,
    required this.folder,
    required this.readCode,
    required this.createBackup,
  });

  final BackupPrefs prefs;
  final BackupFolderApi folder;

  /// Código de recuperación guardado (o nulo si todavía no hay).
  final Future<String?> Function() readCode;

  /// Crea el archivo cifrado en una ruta temporal.
  final Future<File> Function(String passphrase, DateTime at) createBackup;

  static bool _running = false;

  Future<AutoBackupOutcome> runIfDue(DateTime now) async {
    if (_running) return AutoBackupOutcome.notDue;
    _running = true;
    try {
      await prefs.ensureFirstSeen(now);
      final uri = prefs.folderUri;
      if (uri == null || uri.isEmpty) return AutoBackupOutcome.noFolder;
      final code = await readCode();
      if (code == null) return AutoBackupOutcome.noCode;
      if (!BackupPolicy.autoBackupDue(last: prefs.lastBackupAt, now: now)) {
        return AutoBackupOutcome.notDue;
      }

      File? tmp;
      try {
        if (!await folder.canWrite(uri)) {
          await prefs.setAutoFailed(true);
          return AutoBackupOutcome.failed;
        }
        tmp = await createBackup(code, now);
        await folder.writeFile(uri, BackupPolicy.fileName(now), tmp.path);
        await prefs.markBackedUp(now);
        await _prune(uri);
        return AutoBackupOutcome.done;
      } catch (_) {
        await prefs.setAutoFailed(true);
        return AutoBackupOutcome.failed;
      } finally {
        try {
          if (tmp != null && await tmp.exists()) await tmp.delete();
        } catch (_) {}
      }
    } finally {
      _running = false;
    }
  }

  /// Deja solo los últimos [BackupPolicy.keepLast]. Un fallo al limpiar no
  /// invalida el respaldo ya hecho.
  Future<void> _prune(String uri) async {
    try {
      final entries = await folder.list(uri);
      final doomed = BackupPolicy.namesToDelete(entries.map((e) => e.name));
      for (final e in entries) {
        if (doomed.contains(e.name)) {
          await folder.delete(e.uri);
        }
      }
    } catch (_) {}
  }
}
