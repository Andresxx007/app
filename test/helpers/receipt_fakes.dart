import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'package:bitacora/features/recibos/receipt_cipher.dart';

/// Cifrado de mentira para probar sin el Keystore: voltea los bytes y agrega una
/// suma de control, así que cualquier cambio al archivo se detecta.
class FakeCipher implements ReceiptCipher {
  FakeCipher({this.mask = 0x5a});

  /// Cambiar la máscara simula otra clave de Keystore (otro teléfono).
  final int mask;

  int _sum(Uint8List b, int to) {
    var s = 17 + mask;
    for (var i = 0; i < to; i++) {
      s = (s * 31 + b[i]) & 0x7fffffff;
    }
    return s;
  }

  @override
  Future<Uint8List> encrypt(Uint8List plain) async {
    final body = Uint8List.fromList([for (final b in plain) b ^ mask]);
    final out = BytesBuilder()
      ..addByte(1)
      ..add(body);
    final tmp = out.toBytes();
    final s = _sum(tmp, tmp.length);
    return Uint8List.fromList([
      ...tmp,
      s >> 24 & 255,
      s >> 16 & 255,
      s >> 8 & 255,
      s & 255,
    ]);
  }

  @override
  Future<Uint8List> decrypt(Uint8List blob) async {
    const bad = ReceiptException('Este recibo está dañado o fue modificado.');
    if (blob.length < 5 || blob[0] != 1) throw bad;
    final s = _sum(blob, blob.length - 4);
    final stored =
        blob[blob.length - 4] << 24 |
        blob[blob.length - 3] << 16 |
        blob[blob.length - 2] << 8 |
        blob[blob.length - 1];
    if (s != stored) throw bad;
    return Uint8List.fromList([
      for (var i = 1; i < blob.length - 4; i++) blob[i] ^ mask,
    ]);
  }
}

/// Una «foto» grande: degradado con ruido suave, como una foto real de celular.
Uint8List bigPhoto() {
  final rnd = Random(7);
  final image = img.Image(width: 3264, height: 2448);
  for (final px in image) {
    final n = rnd.nextInt(60);
    px
      ..r = ((px.x * 255 ~/ 3264) + n) % 256
      ..g = ((px.y * 255 ~/ 2448) + n) % 256
      ..b = (((px.x + px.y) * 255 ~/ 5712) + n) % 256;
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 98));
}
