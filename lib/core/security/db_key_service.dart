import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Clave de cifrado de la base (256 bits) en Android Keystore.
///
/// No es la contraseña del usuario: es una clave aleatoria del dispositivo.
/// Protege el archivo SQLite ante extracción (root, backup crudo, forense).
class DbKeyService {
  DbKeyService({FlutterSecureStorage? storage})
      : _s = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                resetOnError: false,
              ),
            );

  final FlutterSecureStorage _s;
  static const _kKey = 'db_cipher_key_v1';
  /// Tras migrar a `PRAGMA key = "x'<hex>'"` (sin PBKDF2 en cada apertura).
  static const _kRaw = 'db_cipher_raw_v1';

  Future<bool> hasKey() async {
    final v = await _s.read(key: _kKey);
    return v != null && v.isNotEmpty;
  }

  Future<String?> readKey() async {
    final v = await _s.read(key: _kKey);
    if (v == null || v.isEmpty) return null;
    return v;
  }

  Future<bool> usesRawKeyFormat() async {
    return (await _s.read(key: _kRaw)) == '1';
  }

  Future<void> markRawKeyFormat() async {
    await _s.write(key: _kRaw, value: '1');
  }

  /// Devuelve la clave existente o genera una nueva (base64url, 32 bytes).
  ///
  /// [allowCreate]: false si ya hay DB cifrada sin clave (evitar datos huérfanos).
  Future<String> getOrCreateKey({bool allowCreate = true}) async {
    final existing = await readKey();
    if (existing != null) return existing;
    if (!allowCreate) {
      throw StateError(
        'Se perdió la clave de cifrado del Keystore. Restaura un respaldo '
        'portable o reinstala la app.',
      );
    }

    final r = Random.secure();
    final bytes = List<int>.generate(32, (_) => r.nextInt(256));
    final key = base64UrlEncode(bytes);
    await _s.write(key: _kKey, value: key);
    // Instalaciones nuevas: clave cruda desde el primer archivo.
    await markRawKeyFormat();
    return key;
  }

  /// 32 bytes de la clave almacenada (base64url).
  static Uint8List keyBytes(String keyB64) {
    var s = keyB64.trim();
    // base64Url puede omitir padding.
    final pad = s.length % 4;
    if (pad > 0) s = s.padRight(s.length + (4 - pad), '=');
    return Uint8List.fromList(base64Url.decode(s));
  }

  /// Hex lowercase de 64 caracteres para `PRAGMA key = "x'…'"`.
  static String keyHex(String keyB64) {
    final bytes = keyBytes(keyB64);
    final buf = StringBuffer();
    for (final b in bytes) {
      buf.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  /// Escapa comillas para `PRAGMA key = '...'` (passphrase / legado).
  static String escapeSqlString(String source) =>
      source.replaceAll("'", "''");
}
