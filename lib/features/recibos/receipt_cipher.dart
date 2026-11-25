import 'package:flutter/services.dart';

/// El recibo no se pudo abrir: el archivo falta, está dañado o fue modificado.
class ReceiptException implements Exception {
  const ReceiptException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Cifra y descifra los bytes de un recibo. Es una interfaz para poder probar
/// todo lo demás sin el Keystore de Android (que solo existe en el teléfono).
abstract class ReceiptCipher {
  Future<Uint8List> encrypt(Uint8List plain);

  /// @throws ReceiptException si el contenido no es auténtico.
  Future<Uint8List> decrypt(Uint8List blob);
}

/// AES-256-GCM con clave del Keystore, vía el puente nativo.
class NativeReceiptCipher implements ReceiptCipher {
  const NativeReceiptCipher();

  static const _channel = MethodChannel('bo.jose.bitacora/receipts');

  Future<Uint8List> _call(String method, Uint8List bytes) async {
    try {
      final out = await _channel.invokeMethod<Uint8List>(method, {
        'bytes': bytes,
      });
      if (out == null) throw const ReceiptException('No se pudo abrir el recibo');
      return out;
    } on PlatformException catch (e) {
      if (e.code == 'receipt_corrupt') {
        throw const ReceiptException(
          'Este recibo está dañado o fue modificado. No se puede abrir.',
        );
      }
      throw const ReceiptException('No se pudo abrir el recibo');
    } on MissingPluginException {
      throw const ReceiptException('No se pudo abrir el recibo');
    }
  }

  @override
  Future<Uint8List> encrypt(Uint8List plain) => _call('encrypt', plain);

  @override
  Future<Uint8List> decrypt(Uint8List blob) => _call('decrypt', blob);
}
