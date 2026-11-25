import 'package:flutter/services.dart';

/// Un archivo dentro de la carpeta de respaldos elegida por el usuario.
class BackupFolderEntry {
  const BackupFolderEntry({
    required this.name,
    required this.uri,
    required this.modifiedMs,
  });

  final String name;
  final String uri;
  final int modifiedMs;
}

/// Carpeta de respaldos elegida con el selector de carpetas de Android (SAF).
/// Un `MethodChannel` propio con APIs de la plataforma: sin paquetes de
/// terceros. Si algo falla, el respaldo manual («Respaldar ahora») sigue ahí.
abstract class BackupFolderApi {
  /// Abre el selector. Nulo si el usuario cancela.
  Future<({String uri, String name})?> pick();

  /// ¿Seguimos teniendo permiso de escritura sobre la carpeta?
  Future<bool> canWrite(String treeUri);

  /// Copia el archivo local [sourcePath] a la carpeta con ese [name].
  Future<void> writeFile(String treeUri, String name, String sourcePath);

  Future<List<BackupFolderEntry>> list(String treeUri);

  Future<void> delete(String documentUri);

  /// Copia un archivo de la carpeta a una ruta local (para «Probar restauración»).
  Future<void> copyToLocal(String documentUri, String destPath);
}

class AndroidBackupFolder implements BackupFolderApi {
  const AndroidBackupFolder();

  static const _channel = MethodChannel('bo.jose.bitacora/backup_folder');

  @override
  Future<({String uri, String name})?> pick() async {
    final r = await _channel.invokeMapMethod<String, String>('pickFolder');
    if (r == null) return null;
    final uri = r['uri'];
    if (uri == null || uri.isEmpty) return null;
    return (uri: uri, name: r['name'] ?? 'Carpeta elegida');
  }

  @override
  Future<bool> canWrite(String treeUri) async {
    final ok = await _channel.invokeMethod<bool>('canWrite', {'uri': treeUri});
    return ok ?? false;
  }

  @override
  Future<void> writeFile(String treeUri, String name, String sourcePath) async {
    await _channel.invokeMethod<bool>('writeFile', {
      'uri': treeUri,
      'name': name,
      'source': sourcePath,
    });
  }

  @override
  Future<List<BackupFolderEntry>> list(String treeUri) async {
    final raw = await _channel
        .invokeListMethod<Map<Object?, Object?>>('listFiles', {'uri': treeUri});
    return [
      for (final m in raw ?? const <Map<Object?, Object?>>[])
        BackupFolderEntry(
          name: (m['name'] as String?) ?? '',
          uri: (m['uri'] as String?) ?? '',
          modifiedMs: (m['modified'] as num?)?.toInt() ?? 0,
        ),
    ];
  }

  @override
  Future<void> delete(String documentUri) async {
    await _channel.invokeMethod<bool>('deleteFile', {'uri': documentUri});
  }

  @override
  Future<void> copyToLocal(String documentUri, String destPath) async {
    await _channel.invokeMethod<bool>('copyToLocal', {
      'uri': documentUri,
      'dest': destPath,
    });
  }
}
