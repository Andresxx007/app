import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/recibos/receipt_cipher.dart';
import 'package:bitacora/features/recibos/receipt_repository.dart';

import 'helpers/receipt_fakes.dart';

void main() {
  late AppDatabase db;
  late Directory dir;
  late ReceiptRepository repo;
  late int txId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dir = await Directory.systemTemp.createTemp('recibos_test');
    repo = ReceiptRepository(
      db,
      cipher: FakeCipher(),
      baseDir: () async => dir,
    );
    final acc = await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: 'Banco',
            currency: 'BOB',
            type: 'bank',
            initialBalance: const Value(100000),
          ),
        );
    txId = await FinanceRepository(db).addTransaction(
      accountId: acc,
      kind: 'expense',
      amount: 5000,
      date: DateTime(2026, 11, 25),
    );
  });

  tearDown(() async {
    await db.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('una foto de más de 4 MB queda en menos de 400 KB', () async {
    final photo = bigPhoto();
    expect(photo.length, greaterThan(4 * 1024 * 1024));
    final a = await repo.attach(txId, photo);
    final file = File(p.join(dir.path, a.relativePath));
    expect(await file.length(), lessThan(400 * 1024));
    expect(a.bytes, lessThan(450 * 1024));
  });

  test('al abrirla se descifra la misma imagen (1280 px)', () async {
    final photo = bigPhoto();
    final a = await repo.attach(txId, photo);
    final shown = await repo.readImage(a);
    final decoded = img.decodeJpg(shown)!;
    expect(decoded.width, 1280);
    expect(decoded.height, 960);
    // Lo guardado en disco no es una imagen legible.
    final raw = await File(p.join(dir.path, a.relativePath)).readAsBytes();
    expect(raw.sublist(0, 2), isNot([0xff, 0xd8])); // no empieza como JPEG
    final thumb = img.decodeJpg(await repo.readThumb(a))!;
    expect(thumb.width, lessThanOrEqualTo(200));
  });

  test('un archivo manipulado falla con un error claro, sin romper', () async {
    final a = await repo.attach(txId, bigPhoto());
    final file = File(p.join(dir.path, a.relativePath));
    final bytes = await file.readAsBytes();
    bytes[bytes.length ~/ 2] ^= 0xff;
    await file.writeAsBytes(bytes);
    await expectLater(
      repo.readImage(a),
      throwsA(
        isA<ReceiptException>().having(
          (e) => e.message,
          'mensaje',
          contains('dañado'),
        ),
      ),
    );
  });

  test('un archivo que falta da un error claro', () async {
    final a = await repo.attach(txId, bigPhoto());
    await File(p.join(dir.path, a.relativePath)).delete();
    await expectLater(repo.readImage(a), throwsA(isA<ReceiptException>()));
  });

  test('no se puede guardar algo que no es una imagen', () async {
    await expectLater(
      repo.attach(txId, Uint8List.fromList([1, 2, 3])),
      throwsA(isA<ReceiptException>()),
    );
    expect(await repo.count(), 0);
    expect(Directory(p.join(dir.path, 'receipts')).existsSync() ? 
        Directory(p.join(dir.path, 'receipts')).listSync() : [], isEmpty);
  });

  test('máximo 3 recibos por movimiento', () async {
    final small = Uint8List.fromList(
      img.encodeJpg(img.Image(width: 50, height: 50)),
    );
    for (var i = 0; i < 3; i++) {
      await repo.attach(txId, small);
    }
    await expectLater(
      repo.attach(txId, small),
      throwsA(
        isA<ReceiptException>().having(
          (e) => e.message,
          'mensaje',
          contains('3 recibos'),
        ),
      ),
    );
    expect(await repo.count(), 3);
  });

  test('eliminar un recibo quita la fila y los archivos', () async {
    final small = Uint8List.fromList(
      img.encodeJpg(img.Image(width: 50, height: 50)),
    );
    final a = await repo.attach(txId, small);
    await repo.delete(a);
    expect(await repo.count(), 0);
    expect(File(p.join(dir.path, a.relativePath)).existsSync(), isFalse);
    expect(
      File(
        p.join(dir.path, ReceiptRepository.thumbPathOf(a.relativePath)),
      ).existsSync(),
      isFalse,
    );
  });

  test('borrar el movimiento deja huérfanos que purgeOrphans limpia', () async {
    final small = Uint8List.fromList(
      img.encodeJpg(img.Image(width: 50, height: 50)),
    );
    final a = await repo.attach(txId, small);
    await FinanceRepository(db).deleteTransactionSmart(txId);
    expect(await repo.count(), 0);
    expect(File(p.join(dir.path, a.relativePath)).existsSync(), isTrue);
    expect(await repo.purgeOrphans(), 2);
    expect(File(p.join(dir.path, a.relativePath)).existsSync(), isFalse);
  });

  test('deshacer el borrado devuelve el recibo', () async {
    final small = Uint8List.fromList(
      img.encodeJpg(img.Image(width: 50, height: 50)),
    );
    final a = await repo.attach(txId, small);
    final fin = FinanceRepository(db);
    final bundle = await fin.deleteTransactionSmart(txId);
    expect(bundle!.attachments, hasLength(1));
    await fin.restoreDeleted(bundle);
    final back = await repo.list(txId);
    expect(back, hasLength(1));
    expect(back.single.id, a.id);
    expect(await repo.readImage(back.single), isNotEmpty);
  });

  test('purgeOrphans no toca los recibos vigentes', () async {
    final small = Uint8List.fromList(
      img.encodeJpg(img.Image(width: 50, height: 50)),
    );
    final a = await repo.attach(txId, small);
    expect(await repo.purgeOrphans(), 0);
    expect(File(p.join(dir.path, a.relativePath)).existsSync(), isTrue);
  });
}
