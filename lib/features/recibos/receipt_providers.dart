import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';

import 'receipt_cipher.dart';
import 'receipt_repository.dart';

final receiptCipherProvider = Provider<ReceiptCipher>(
  (ref) => const NativeReceiptCipher(),
);

final receiptRepositoryProvider = Provider<ReceiptRepository>((ref) {
  return ReceiptRepository(
    ref.watch(databaseProvider),
    cipher: ref.watch(receiptCipherProvider),
    baseDir: getApplicationSupportDirectory,
  );
});

/// Recibos de un movimiento.
final receiptsOfProvider = StreamProvider.family<List<Attachment>, int>(
  (ref, txId) => ref.watch(receiptRepositoryProvider).watch(txId),
);

/// Movimientos que tienen recibo (para mostrar el clip en la lista).
final transactionsWithReceiptsProvider = StreamProvider<Set<int>>(
  (ref) =>
      ref.watch(receiptRepositoryProvider).watchTransactionIdsWithReceipts(),
);

/// Carpeta base de los recibos, expuesta para tests.
typedef ReceiptBaseDir = Future<Directory> Function();
