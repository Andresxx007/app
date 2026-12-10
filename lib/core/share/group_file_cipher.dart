import 'package:flutter/services.dart';

/// No se pudo abrir el paquete cifrado del grupo.
class GroupFileException implements Exception {
  const GroupFileException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// AES-256-GCM del archivo .btg. La clave (32 bytes) viene del código de
/// invitación: el otro teléfono puede descifrar. Interfaz para pruebas.
abstract class GroupFileCipher {
  Future<Uint8List> encrypt(Uint8List key32, Uint8List plain);

  /// @throws [GroupFileException] si el contenido no es auténtico.
  Future<Uint8List> decrypt(Uint8List key32, Uint8List blob);
}

/// Canal nativo (mismo AES-GCM que los recibos, con clave aportada).
class NativeGroupFileCipher implements GroupFileCipher {
  const NativeGroupFileCipher();

  static const _channel = MethodChannel('bo.jose.bitacora/group_package');

  Future<Uint8List> _call(String method, Uint8List key32, Uint8List bytes) async {
    if (key32.length != 32) {
      throw const GroupFileException('Clave de grupo inválida');
    }
    try {
      final out = await _channel.invokeMethod<Uint8List>(method, {
        'key': key32,
        'bytes': bytes,
      });
      if (out == null) {
        throw const GroupFileException('No se pudo abrir el paquete');
      }
      return out;
    } on PlatformException catch (e) {
      if (e.code == 'group_corrupt') {
        throw const GroupFileException(
          'Este paquete está dañado o el código no es el correcto.',
        );
      }
      throw const GroupFileException('No se pudo abrir el paquete');
    } on MissingPluginException {
      throw const GroupFileException('No se pudo abrir el paquete');
    }
  }

  @override
  Future<Uint8List> encrypt(Uint8List key32, Uint8List plain) =>
      _call('encrypt', key32, plain);

  @override
  Future<Uint8List> decrypt(Uint8List key32, Uint8List blob) =>
      _call('decrypt', key32, blob);
}

/// Solo para pruebas: no es cifrado real; embute la clave y el claro.
class FakeGroupFileCipher implements GroupFileCipher {
  const FakeGroupFileCipher();

  static const _tag = [0x42, 0x54, 0x47, 0x31]; // BTG1

  @override
  Future<Uint8List> encrypt(Uint8List key32, Uint8List plain) async {
    return Uint8List.fromList([..._tag, ...key32, ...plain]);
  }

  @override
  Future<Uint8List> decrypt(Uint8List key32, Uint8List blob) async {
    if (blob.length < 4 + 32) {
      throw const GroupFileException('Paquete incompleto');
    }
    for (var i = 0; i < 4; i++) {
      if (blob[i] != _tag[i]) {
        throw const GroupFileException('Formato desconocido');
      }
    }
    for (var i = 0; i < 32; i++) {
      if (blob[4 + i] != key32[i]) {
        throw const GroupFileException(
          'Este paquete está dañado o el código no es el correcto.',
        );
      }
    }
    return Uint8List.sublistView(blob, 4 + 32);
  }
}
