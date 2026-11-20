import 'dart:convert';
import 'dart:math';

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

  Future<bool> hasKey() async {
    final v = await _s.read(key: _kKey);
    return v != null && v.isNotEmpty;
  }

  Future<String?> readKey() async {
    final v = await _s.read(key: _kKey);
    if (v == null || v.isEmpty) return null;
    return v;
  }

  /// Devuelve la clave existente o genera una nueva (base64, 32 bytes).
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
    return key;
  }

  /// Escapa comillas para `PRAGMA key = '...'`.
  static String escapeSqlString(String source) =>
      source.replaceAll("'", "''");
}
