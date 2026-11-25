import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 (OWASP / NIST SP 800-132) para contraseñas locales.
class CryptoKdf {
  CryptoKdf._();

  /// Iteraciones recomendadas para dispositivos móviles (2024–2026).
  static const iterations = 120000;
  static const keyLength = 32;
  static const algoId = 'pbkdf2-hmac-sha256-120000';

  static String randomSalt({int bytes = 16}) {
    final r = Random.secure();
    return base64.encode(List<int>.generate(bytes, (_) => r.nextInt(256)));
  }

  static String derive(String password, String saltB64) {
    final salt = base64.decode(saltB64);
    final key = _pbkdf2(
      password: utf8.encode(password),
      salt: salt,
      iterations: iterations,
      length: keyLength,
    );
    return base64.encode(key);
  }

  /// Misma derivación fuera del hilo de UI (T10b).
  static Future<String> deriveAsync(String password, String saltB64) {
    return Isolate.run(() => derive(password, saltB64));
  }

  /// Comparación en tiempo constante (mitiga timing attacks).
  static bool secureEquals(String a, String b) {
    final ba = utf8.encode(a);
    final bb = utf8.encode(b);
    var diff = ba.length ^ bb.length;
    final n = ba.length < bb.length ? ba.length : bb.length;
    for (var i = 0; i < n; i++) {
      diff |= ba[i] ^ bb[i];
    }
    // Trabajo dummy si longitudes difieren.
    for (var i = n; i < ba.length; i++) {
      diff |= ba[i];
    }
    for (var i = n; i < bb.length; i++) {
      diff |= bb[i];
    }
    return diff == 0;
  }

  static Uint8List _pbkdf2({
    required List<int> password,
    required List<int> salt,
    required int iterations,
    required int length,
  }) {
    final hmac = Hmac(sha256, password);
    const blockSize = 32; // SHA-256 digest size
    final blocks = (length / blockSize).ceil();
    final out = BytesBuilder(copy: false);

    for (var block = 1; block <= blocks; block++) {
      final blockBytes = ByteData(4)..setUint32(0, block, Endian.big);
      var u = hmac.convert([...salt, ...blockBytes.buffer.asUint8List()]).bytes;
      final t = List<int>.from(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      out.add(t);
    }
    return Uint8List.fromList(out.toBytes().sublist(0, length));
  }
}

/// Política de contraseña (OWASP ASVS L1 adaptado a app offline).
class PasswordPolicy {
  PasswordPolicy._();

  static String? validate(String password) {
    if (password.length < 8) {
      return 'Mínimo 8 caracteres';
    }
    if (password.length > 128) {
      return 'Máximo 128 caracteres';
    }
    if (!RegExp(r'[A-Za-zÁÉÍÓÚáéíóúÑñ]').hasMatch(password)) {
      return 'Incluye al menos una letra';
    }
    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return 'Incluye al menos un número';
    }
    // Contraseñas triviales frecuentes
    final lower = password.toLowerCase();
    const bad = [
      '12345678',
      'password',
      'contraseña',
      'qwerty12',
      'bitacora1',
      'abcdefgh',
    ];
    if (bad.contains(lower)) {
      return 'Elige una contraseña menos predecible';
    }
    return null;
  }
}
