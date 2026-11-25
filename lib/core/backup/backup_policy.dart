import 'package:intl/intl.dart';

/// Nivel de la franja «Hace N días que no respaldas» en Resumen.
enum BackupBannerLevel { none, info, warning }

/// Reglas puras del respaldo automático (sin disco ni red).
class BackupPolicy {
  const BackupPolicy._();

  /// Más de 7 días sin respaldo → toca respaldar al abrir la app.
  static const autoAfter = Duration(days: 7);

  /// Más de 14 días → la franja pasa a color de aviso.
  static const warnAfter = Duration(days: 14);

  /// Se conservan los últimos 5 archivos en la carpeta.
  static const keepLast = 5;

  static final _name = RegExp(r'^bitacora_\d{4}-\d{2}-\d{2}_\d{4}\.db$');

  /// Nombre del archivo: ordenable por texto = ordenable por fecha.
  static String fileName(DateTime when) =>
      'bitacora_${DateFormat('yyyy-MM-dd_HHmm').format(when)}.db';

  static bool isBackupName(String name) => _name.hasMatch(name);

  /// ¿Pasaron más de 7 días desde el último respaldo (o nunca hubo)?
  static bool autoBackupDue({required DateTime? last, required DateTime now}) {
    if (last == null) return true;
    return now.difference(last) > autoAfter;
  }

  /// Días enteros desde [last]; nulo si nunca hubo.
  static int? daysSince(DateTime? last, DateTime now) {
    if (last == null) return null;
    final d = now.difference(last).inDays;
    return d < 0 ? 0 : d;
  }

  /// Franja de Resumen.
  ///
  /// [reference]: último respaldo o, si nunca hubo, la fecha en que la app
  /// empezó a vigilarlo. Con carpeta configurada y sin fallos no se muestra:
  /// la app respalda sola al abrir.
  static BackupBannerLevel bannerLevel({
    required DateTime? reference,
    required DateTime now,
    required bool folderConfigured,
    required bool autoFailed,
  }) {
    if (reference == null) return BackupBannerLevel.none;
    if (folderConfigured && !autoFailed) return BackupBannerLevel.none;
    final age = now.difference(reference);
    if (age <= autoAfter) return BackupBannerLevel.none;
    return age > warnAfter ? BackupBannerLevel.warning : BackupBannerLevel.info;
  }

  /// Nombres a borrar para dejar solo los [keep] más recientes.
  /// Ignora cualquier archivo que no sea un respaldo de Bitácora.
  static List<String> namesToDelete(
    Iterable<String> names, {
    int keep = keepLast,
  }) {
    final backups = names.where(isBackupName).toList()
      ..sort((a, b) => b.compareTo(a));
    if (backups.length <= keep) return const [];
    return backups.sublist(keep);
  }
}
