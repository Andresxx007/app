import 'dart:io';
import 'dart:math';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../core/backup/receipt_backup.dart';
import '../../core/db/database.dart';
import 'receipt_cipher.dart';
import 'receipt_image.dart';

/// Máximo de recibos por movimiento.
const maxReceiptsPerTransaction = 3;

/// Recibos (fotos) de los movimientos. Cada foto se reduce, se cifra y se
/// guarda en la carpeta privada de la app; en la base solo queda la ruta.
///
/// Nada de aquí usa la red, y nada sale del teléfono sin que el usuario lo pida.
class ReceiptRepository implements ReceiptBackupBridge {
  ReceiptRepository(
    this._db, {
    required ReceiptCipher cipher,
    required Future<Directory> Function() baseDir,
  }) : _cipher = cipher,
       _baseDir = baseDir;

  final AppDatabase _db;
  final ReceiptCipher _cipher;
  final Future<Directory> Function() _baseDir;

  static const folder = 'receipts';
  static const thumbSuffix = '.thumb';
  static final _random = Random.secure();

  String _newName() {
    final b = List<int>.generate(12, (_) => _random.nextInt(256));
    return b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<File> _file(String relativePath) async {
    final base = await _baseDir();
    return File(p.join(base.path, relativePath));
  }

  /// Ruta de la miniatura de un recibo.
  static String thumbPathOf(String relativePath) => '$relativePath$thumbSuffix';

  Stream<List<Attachment>> watch(int transactionId) {
    return (_db.select(_db.attachments)
          ..where((a) => a.transactionId.equals(transactionId))
          ..orderBy([(a) => OrderingTerm.asc(a.id)]))
        .watch();
  }

  Future<List<Attachment>> list(int transactionId) {
    return (_db.select(_db.attachments)
          ..where((a) => a.transactionId.equals(transactionId))
          ..orderBy([(a) => OrderingTerm.asc(a.id)]))
        .get();
  }

  /// Ids de movimientos que tienen al menos un recibo (para el clip en la lista).
  Stream<Set<int>> watchTransactionIdsWithReceipts() {
    return _db
        .select(_db.attachments)
        .watch()
        .map((rows) => {for (final r in rows) r.transactionId});
  }

  /// Reduce, cifra y guarda una foto como recibo del movimiento.
  Future<Attachment> attach(int transactionId, Uint8List original) async {
    final existing = await list(transactionId);
    if (existing.length >= maxReceiptsPerTransaction) {
      throw const ReceiptException(
        'Este movimiento ya tiene 3 recibos. Elimina uno para agregar otro.',
      );
    }
    final ProcessedReceipt processed;
    try {
      processed = await processReceiptImage(original);
    } on ReceiptImageException {
      throw const ReceiptException('No se pudo leer esa imagen.');
    }
    final encrypted = await _cipher.encrypt(processed.jpeg);
    final encryptedThumb = await _cipher.encrypt(processed.thumb);

    final rel = p.posix.join(folder, '${_newName()}.bin');
    final file = await _file(rel);
    final thumbFile = await _file(thumbPathOf(rel));
    await file.parent.create(recursive: true);
    try {
      await file.writeAsBytes(encrypted, flush: true);
      await thumbFile.writeAsBytes(encryptedThumb, flush: true);
      final id = await _db
          .into(_db.attachments)
          .insert(
            AttachmentsCompanion.insert(
              transactionId: transactionId,
              relativePath: rel,
              bytes: encrypted.length + encryptedThumb.length,
              createdAt: DateTime.now().toUtc(),
            ),
          );
      return await (_db.select(
        _db.attachments,
      )..where((a) => a.id.equals(id))).getSingle();
    } catch (_) {
      await _deleteFiles(rel);
      rethrow;
    }
  }

  Future<Uint8List> _readDecrypted(String relativePath) async {
    final file = await _file(relativePath);
    final Uint8List blob;
    try {
      blob = await file.readAsBytes();
    } on FileSystemException {
      throw const ReceiptException(
        'No se encontró el archivo de este recibo.',
      );
    }
    return _cipher.decrypt(blob);
  }

  /// La foto completa, ya descifrada.
  Future<Uint8List> readImage(Attachment a) => _readDecrypted(a.relativePath);

  /// La miniatura, ya descifrada.
  Future<Uint8List> readThumb(Attachment a) =>
      _readDecrypted(thumbPathOf(a.relativePath));

  Future<void> _deleteFiles(String relativePath) async {
    for (final rel in [relativePath, thumbPathOf(relativePath)]) {
      try {
        final f = await _file(rel);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  /// Quita el recibo: la fila y los archivos.
  Future<void> delete(Attachment a) async {
    await (_db.delete(_db.attachments)..where((r) => r.id.equals(a.id))).go();
    await _deleteFiles(a.relativePath);
  }

  /// Borra archivos que ya no tienen fila (por ejemplo, de un movimiento
  /// eliminado cuyo «Deshacer» ya venció). Devuelve cuántos archivos quitó.
  Future<int> purgeOrphans() async {
    final base = await _baseDir();
    final dir = Directory(p.join(base.path, folder));
    if (!await dir.exists()) return 0;
    final rows = await _db.select(_db.attachments).get();
    final keep = <String>{};
    for (final r in rows) {
      keep.add(p.normalize(p.join(base.path, r.relativePath)));
      keep.add(p.normalize(p.join(base.path, thumbPathOf(r.relativePath))));
    }
    var removed = 0;
    await for (final e in dir.list()) {
      if (e is! File) continue;
      if (keep.contains(p.normalize(e.path))) continue;
      try {
        await e.delete();
        removed++;
      } catch (_) {}
    }
    return removed;
  }

  @override
  Future<ReceiptBlob?> readPlain(String relativePath) async {
    try {
      return ReceiptBlob(
        relativePath: relativePath,
        jpeg: await _readDecrypted(relativePath),
        thumb: await _readDecrypted(thumbPathOf(relativePath)),
      );
    } on ReceiptException {
      return null;
    }
  }

  /// Vuelve a guardar un recibo que viene de un respaldo, cifrado con la clave
  /// de este teléfono.
  @override
  Future<bool> restore(ReceiptBlob blob) async {
    try {
      final file = await _file(blob.relativePath);
      final thumbFile = await _file(thumbPathOf(blob.relativePath));
      await file.parent.create(recursive: true);
      await file.writeAsBytes(await _cipher.encrypt(blob.jpeg), flush: true);
      await thumbFile.writeAsBytes(
        await _cipher.encrypt(blob.thumb),
        flush: true,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Lo que ocupan hoy los recibos (cifrados), en bytes.
  Future<int> totalBytes() async {
    final rows = await _db.select(_db.attachments).get();
    return rows.fold<int>(0, (s, r) => s + r.bytes);
  }

  Future<int> count() async {
    final c = _db.attachments.id.count();
    final row = await (_db.selectOnly(_db.attachments)..addColumns([c]))
        .getSingle();
    return row.read(c) ?? 0;
  }

  /// Filas de recibos de unos movimientos (para poder deshacer un borrado).
  Future<List<Attachment>> rowsFor(List<int> transactionIds) {
    return (_db.select(
      _db.attachments,
    )..where((a) => a.transactionId.isIn(transactionIds))).get();
  }

  /// Devuelve las filas (los archivos siguen en disco hasta que se limpie).
  Future<void> restoreRows(List<Attachment> rows) async {
    for (final r in rows) {
      final file = await _file(r.relativePath);
      if (!await file.exists()) continue;
      await _db
          .into(_db.attachments)
          .insert(
            AttachmentsCompanion.insert(
              id: Value(r.id),
              transactionId: r.transactionId,
              relativePath: r.relativePath,
              bytes: r.bytes,
              createdAt: r.createdAt,
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }
}
