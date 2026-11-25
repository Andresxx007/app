import 'dart:io';

import 'package:bitacora/core/backup/auto_backup.dart';
import 'package:bitacora/core/backup/backup_folder.dart';
import 'package:bitacora/core/backup/backup_policy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFolder implements BackupFolderApi {
  bool writable = true;
  bool failWrite = false;
  final files = <String, String>{}; // nombre -> contenido

  @override
  Future<bool> canWrite(String treeUri) async => writable;

  @override
  Future<void> copyToLocal(String documentUri, String destPath) async {}

  @override
  Future<void> delete(String documentUri) async {
    files.remove(documentUri);
  }

  @override
  Future<List<BackupFolderEntry>> list(String treeUri) async => [
        for (final n in files.keys)
          BackupFolderEntry(name: n, uri: n, modifiedMs: 0),
      ];

  @override
  Future<({String uri, String name})?> pick() async => null;

  @override
  Future<void> writeFile(String treeUri, String name, String sourcePath) async {
    if (failWrite) throw StateError('sin espacio');
    files[name] = await File(sourcePath).readAsString();
  }
}

void main() {
  late Directory dir;
  late SharedPreferences sp;
  late BackupPrefs prefs;
  late _FakeFolder folder;
  String? code = 'ABCD-EFGH-JKLM-NPQR-STUV-WXYZ';
  final passphrasesUsed = <String>[];
  final now = DateTime(2026, 11, 24, 10);

  AutoBackupRunner runner() => AutoBackupRunner(
        prefs: prefs,
        folder: folder,
        readCode: () async => code,
        createBackup: (pass, at) async {
          passphrasesUsed.add(pass);
          final f = File('${dir.path}/tmp_${at.millisecondsSinceEpoch}.db');
          await f.writeAsString('respaldo ${at.toIso8601String()}');
          return f;
        },
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('auto_backup_test');
    SharedPreferences.setMockInitialValues({});
    sp = await SharedPreferences.getInstance();
    prefs = BackupPrefs(sp);
    folder = _FakeFolder();
    code = 'ABCD-EFGH-JKLM-NPQR-STUV-WXYZ';
    passphrasesUsed.clear();
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('sin carpeta no hace nada', () async {
    final r = await runner().runIfDue(now);
    expect(r, AutoBackupOutcome.noFolder);
    expect(folder.files, isEmpty);
  });

  test('sin código de recuperación no respalda', () async {
    await prefs.setFolder('content://tree', 'Respaldos');
    code = null;
    expect(await runner().runIfDue(now), AutoBackupOutcome.noCode);
  });

  test('más de 7 días: crea un archivo nuevo y marca el respaldo', () async {
    await prefs.setFolder('content://tree', 'Respaldos');
    await prefs.markBackedUp(now.subtract(const Duration(days: 8)));

    final r = await runner().runIfDue(now);
    expect(r, AutoBackupOutcome.done);
    expect(folder.files.keys, [BackupPolicy.fileName(now)]);
    expect(prefs.lastBackupAt!.difference(now).inSeconds.abs() < 2, isTrue);
    // La contraseña del respaldo es el código de recuperación.
    expect(passphrasesUsed, [code]);
  });

  test('menos de 7 días: no crea nada', () async {
    await prefs.setFolder('content://tree', 'Respaldos');
    await prefs.markBackedUp(now.subtract(const Duration(days: 3)));
    expect(await runner().runIfDue(now), AutoBackupOutcome.notDue);
    expect(folder.files, isEmpty);
  });

  test('conserva solo los últimos 5 respaldos', () async {
    await prefs.setFolder('content://tree', 'Respaldos');
    for (var d = 1; d <= 6; d++) {
      folder.files['bitacora_2026-10-${d.toString().padLeft(2, '0')}_0900.db'] =
          'x';
    }
    folder.files['mis_fotos.zip'] = 'no tocar';
    await prefs.markBackedUp(now.subtract(const Duration(days: 20)));

    expect(await runner().runIfDue(now), AutoBackupOutcome.done);
    final backups =
        folder.files.keys.where(BackupPolicy.isBackupName).toList()..sort();
    expect(backups.length, 5);
    expect(backups.last, BackupPolicy.fileName(now));
    expect(backups.contains('bitacora_2026-10-01_0900.db'), isFalse);
    expect(backups.contains('bitacora_2026-10-02_0900.db'), isFalse);
    expect(folder.files.containsKey('mis_fotos.zip'), isTrue);
  });

  test('si falla la escritura, lo marca para mostrar la franja', () async {
    await prefs.setFolder('content://tree', 'Respaldos');
    folder.failWrite = true;
    expect(await runner().runIfDue(now), AutoBackupOutcome.failed);
    expect(prefs.autoFailed, isTrue);
    // El archivo temporal no se queda en el teléfono.
    expect(
      dir.listSync().whereType<File>().where((f) => f.path.endsWith('.db')),
      isEmpty,
    );
  });

  test('sin permiso sobre la carpeta falla sin escribir', () async {
    await prefs.setFolder('content://tree', 'Respaldos');
    folder.writable = false;
    expect(await runner().runIfDue(now), AutoBackupOutcome.failed);
    expect(prefs.autoFailed, isTrue);
  });

  test('elegir otra carpeta limpia el fallo anterior', () async {
    await prefs.setFolder('content://a', 'A');
    await prefs.setAutoFailed(true);
    await prefs.setFolder('content://b', 'B');
    expect(prefs.autoFailed, isFalse);
    expect(prefs.folderName, 'B');
  });
}
