import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/recibos/receipt_providers.dart';
import '../providers.dart';
import '../security/lock_timeout.dart';
import 'auto_backup.dart';
import 'backup_folder.dart';
import 'backup_policy.dart';
import 'backup_service.dart';
import 'recovery_code.dart';

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    ref.watch(databaseProvider),
    receipts: ref.watch(receiptRepositoryProvider),
  );
});

final backupFolderProvider =
    Provider<BackupFolderApi>((ref) => const AndroidBackupFolder());

/// Lo que la interfaz necesita saber del respaldo.
class BackupStatus {
  const BackupStatus({
    required this.lastBackupAt,
    required this.folderName,
    required this.autoFailed,
    required this.hasCode,
    required this.level,
    required this.days,
  });

  final DateTime? lastBackupAt;
  final String? folderName;
  final bool autoFailed;
  final bool hasCode;
  final BackupBannerLevel level;

  /// Días desde el último respaldo (o desde que se vigila); nulo si no hay referencia.
  final int? days;

  bool get hasFolder => (folderName ?? '').isNotEmpty;
  bool get neverBackedUp => lastBackupAt == null;
}

final backupStatusProvider = FutureProvider<BackupStatus>((ref) async {
  final prefs = BackupPrefs(await SharedPreferences.getInstance());
  final now = DateTime.now();
  await prefs.ensureFirstSeen(now);
  final reference = prefs.reference;
  return BackupStatus(
    lastBackupAt: prefs.lastBackupAt,
    folderName: prefs.hasFolder ? (prefs.folderName ?? 'Carpeta elegida') : null,
    autoFailed: prefs.autoFailed,
    hasCode: await ref.read(recoveryStoreProvider).hasCode(),
    level: BackupPolicy.bannerLevel(
      reference: reference,
      now: now,
      folderConfigured: prefs.hasFolder,
      autoFailed: prefs.autoFailed,
    ),
    days: BackupPolicy.daysSince(reference, now),
  );
});

class NoBackupFoundException implements Exception {
  const NoBackupFoundException();
}

/// Orquesta el respaldo (automático, manual y prueba) sobre los servicios.
class BackupCoordinator {
  BackupCoordinator(this._ref);

  final Ref _ref;

  Future<BackupPrefs> _prefs() async =>
      BackupPrefs(await SharedPreferences.getInstance());

  /// Al abrir la app o volver a primer plano. No hace nada si no toca.
  Future<AutoBackupOutcome> runAutoIfDue() async {
    final backup = _ref.read(backupServiceProvider);
    final prefs = await _prefs();
    final runner = AutoBackupRunner(
      prefs: prefs,
      folder: _ref.read(backupFolderProvider),
      readCode: _ref.read(recoveryStoreProvider).readCode,
      createBackup: (code, at) => backup.createBackupFile(
        passphrase: normalizeRecoveryCode(code),
        at: at,
        includeReceipts: prefs.includeReceipts,
      ),
    );
    final outcome = await runner.runIfDue(DateTime.now());
    _ref.invalidate(backupStatusProvider);
    return outcome;
  }

  /// «Respaldar ahora»: menú de compartir del teléfono. Nulo si todavía no
  /// hay código de recuperación (quien llama debe crearlo primero).
  Future<BackupExportResult?> backupNowShare() async {
    final code = await _ref.read(recoveryStoreProvider).readCode();
    if (code == null) return null;
    final res = await _ref
        .read(backupServiceProvider)
        .exportAndShare(
          passphrase: normalizeRecoveryCode(code),
          includeReceipts: (await _prefs()).includeReceipts,
        );
    if (res.completed) {
      await (await _prefs()).markBackedUp(DateTime.now());
    }
    _ref.invalidate(backupStatusProvider);
    return res;
  }

  /// Elegir (o cambiar) la carpeta de respaldos automáticos.
  Future<bool> pickFolder() async {
    final picked =
        await ExternalActivity.run(_ref.read(backupFolderProvider).pick);
    if (picked == null) return false;
    await (await _prefs()).setFolder(picked.uri, picked.name);
    _ref.invalidate(backupStatusProvider);
    return true;
  }

  Future<void> clearFolder() async {
    await (await _prefs()).clearFolder();
    _ref.invalidate(backupStatusProvider);
  }

  /// «Probar restauración» con el último respaldo de la carpeta.
  /// Lanza [NoBackupFoundException] si no hay carpeta o está vacía.
  Future<BackupCheck> testLatestInFolder() async {
    final prefs = await _prefs();
    final code = await _ref.read(recoveryStoreProvider).readCode();
    final uri = prefs.folderUri;
    if (uri == null || code == null) throw const NoBackupFoundException();
    final folder = _ref.read(backupFolderProvider);
    final entries = (await folder.list(uri))
        .where((e) => BackupPolicy.isBackupName(e.name))
        .toList()
      ..sort((a, b) => b.name.compareTo(a.name));
    if (entries.isEmpty) throw const NoBackupFoundException();
    final tmp = await getTemporaryDirectory();
    final local = File(p.join(tmp.path, 'bitacora_probar_${entries.first.name}'));
    try {
      await folder.copyToLocal(entries.first.uri, local.path);
      return await _ref
          .read(backupServiceProvider)
          .checkBackup(local.path, code);
    } finally {
      try {
        if (await local.exists()) await local.delete();
      } catch (_) {}
    }
  }

  Future<BackupCheck> testFile(String path, String code) =>
      _ref.read(backupServiceProvider).checkBackup(path, code);
}

final backupCoordinatorProvider =
    Provider<BackupCoordinator>((ref) => BackupCoordinator(ref));
