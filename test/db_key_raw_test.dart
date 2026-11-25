import 'dart:convert';

import 'package:bitacora/core/security/crypto_kdf.dart';
import 'package:bitacora/core/security/db_key_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keyHex es 64 chars hex de 32 bytes', () {
    final bytes = List<int>.generate(32, (i) => i);
    final key = base64UrlEncode(bytes);
    final hex = DbKeyService.keyHex(key);
    expect(hex.length, 64);
    expect(RegExp(r'^[0-9a-f]+$').hasMatch(hex), isTrue);
    expect(DbKeyService.keyBytes(key), bytes);
  });

  test('deriveAsync coincide con derive', () async {
    final salt = CryptoKdf.randomSalt();
    final a = CryptoKdf.derive('Secreta1', salt);
    final b = await CryptoKdf.deriveAsync('Secreta1', salt);
    expect(b, a);
  });
}
