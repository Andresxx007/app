import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

/// Un recibo ya descifrado, listo para ir dentro (o salir de) un respaldo.
class ReceiptBlob {
  const ReceiptBlob({
    required this.relativePath,
    required this.jpeg,
    required this.thumb,
  });

  final String relativePath;
  final Uint8List jpeg;
  final Uint8List thumb;
}

/// Puente entre el respaldo y los recibos. El respaldo no sabe de cifrado de
/// fotos ni de carpetas: solo pide recibos descifrados y devuelve los que debe
/// volver a guardar.
abstract class ReceiptBackupBridge {
  /// El recibo descifrado, o nulo si no se puede leer (falta o está dañado).
  Future<ReceiptBlob?> readPlain(String relativePath);

  /// Vuelve a cifrar con la clave de este teléfono y guarda el recibo.
  /// Devuelve `false` si no se pudo.
  Future<bool> restore(ReceiptBlob blob);
}

/// Tabla temporal que vive solo dentro del archivo de respaldo.
const receiptBlobsTable = 'receipt_blobs';

/// Se llama con la base de respaldo ya copiada y adjunta como `backup`.
///
/// Con [include] en falso, el respaldo no lleva recibos ni filas de recibos.
Future<void> writeReceiptsIntoBackup(
  Database db, {
  required bool include,
  ReceiptBackupBridge? bridge,
}) async {
  if (!include || bridge == null) {
    db.execute('DELETE FROM backup.attachments');
    return;
  }
  db.execute(
    'CREATE TABLE backup.$receiptBlobsTable('
    'relative_path TEXT PRIMARY KEY, jpeg BLOB NOT NULL, thumb BLOB NOT NULL)',
  );
  final paths = [
    for (final r in db.select('SELECT relative_path FROM backup.attachments'))
      r['relative_path'] as String,
  ];
  final insert = db.prepare(
    'INSERT OR REPLACE INTO backup.$receiptBlobsTable VALUES (?, ?, ?)',
  );
  try {
    for (final path in paths) {
      final blob = await bridge.readPlain(path);
      if (blob == null) continue;
      insert.execute([path, blob.jpeg, blob.thumb]);
    }
  } finally {
    insert.dispose();
  }
  // Una fila sin foto no sirve de nada en el respaldo.
  db.execute(
    'DELETE FROM backup.attachments WHERE relative_path NOT IN '
    '(SELECT relative_path FROM backup.$receiptBlobsTable)',
  );
}

/// Al restaurar: saca las fotos del respaldo (`main.receipt_blobs`) y las
/// vuelve a guardar cifradas. Devuelve las rutas que sí se pudieron guardar.
Future<Set<String>> restoreReceiptsFromBackup(
  Database src,
  ReceiptBackupBridge? bridge,
) async {
  final restored = <String>{};
  if (bridge == null) return restored;
  final has = src
      .select(
        "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",
        [receiptBlobsTable],
      )
      .isNotEmpty;
  if (!has) return restored;
  final stmt = src.prepare(
    'SELECT relative_path, jpeg, thumb FROM $receiptBlobsTable',
  );
  try {
    final cursor = stmt.selectCursor();
    while (cursor.moveNext()) {
      final row = cursor.current;
      final blob = ReceiptBlob(
        relativePath: row['relative_path'] as String,
        jpeg: row['jpeg'] as Uint8List,
        thumb: row['thumb'] as Uint8List,
      );
      if (await bridge.restore(blob)) restored.add(blob.relativePath);
    }
  } finally {
    stmt.dispose();
  }
  return restored;
}

/// Ya copiado todo a `staging`: quita la tabla de fotos (no es parte de la base
/// viva) y las filas de recibos cuya foto no se pudo guardar.
void cleanReceiptsInStaging(Database src, Set<String> restored) {
  src.execute('DROP TABLE IF EXISTS staging.$receiptBlobsTable');
  final rows = src.select('SELECT id, relative_path FROM staging.attachments');
  for (final r in rows) {
    if (!restored.contains(r['relative_path'] as String)) {
      src.execute('DELETE FROM staging.attachments WHERE id = ?', [r['id']]);
    }
  }
}
