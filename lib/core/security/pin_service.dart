import 'dart:convert';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'crypto_kdf.dart';

/// PIN local (4–8 dígitos) con PBKDF2 y lockout.
class PinService {
  PinService({FlutterSecureStorage? storage})
      : _s = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                resetOnError: false,
              ),
            );

  final FlutterSecureStorage _s;

  static const _kHash = 'pin_hash';
  static const _kSalt = 'pin_salt';
  static const _kAlgo = 'pin_algo';
  static const _kFails = 'pin_fails';
  static const _kLockUntil = 'pin_lock_until';
  static const _kBiometric = 'biometric_enabled';
  static const _legacyAlgo = 'sha256-iter-10000';

  Future<bool> hasPin() async => (await _s.read(key: _kHash)) != null;

  Future<String> _derive(String pin, String salt, String? algo) async {
    if (algo == _legacyAlgo) {
      return Isolate.run(() => _legacyHash(pin, salt));
    }
    return CryptoKdf.deriveAsync(pin, salt);
  }

  static String _legacyHash(String pin, String salt) {
    List<int> bytes = utf8.encode('$salt:$pin');
    for (var i = 0; i < 10000; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return base64.encode(bytes);
  }

  Future<void> setPin(String pin) async {
    final clean = pin.trim();
    if (clean.length < 4 || clean.length > 8 || int.tryParse(clean) == null) {
      throw ArgumentError('PIN inválido');
    }
    final salt = CryptoKdf.randomSalt();
    await _s.write(key: _kSalt, value: salt);
    await _s.write(key: _kAlgo, value: CryptoKdf.algoId);
    await _s.write(key: _kHash, value: await CryptoKdf.deriveAsync(clean, salt));
    await _s.write(key: _kFails, value: '0');
    await _s.delete(key: _kLockUntil);
  }

  /// null = correcto; 0 = incorrecto; >0 = segundos de espera.
  Future<int?> verify(String pin) async {
    final until = int.tryParse(await _s.read(key: _kLockUntil) ?? '') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now < until) return ((until - now) / 1000).ceil();

    final salt = await _s.read(key: _kSalt);
    final saved = await _s.read(key: _kHash);
    final algo = await _s.read(key: _kAlgo) ?? _legacyAlgo;
    final saltForWork = salt ?? CryptoKdf.randomSalt();
    final computed = await _derive(pin.trim(), saltForWork, algo);
    final ok = salt != null &&
        saved != null &&
        CryptoKdf.secureEquals(saved, computed);

    if (ok) {
      await _s.write(key: _kFails, value: '0');
      if (algo != CryptoKdf.algoId) {
        final newSalt = CryptoKdf.randomSalt();
        await _s.write(key: _kSalt, value: newSalt);
        await _s.write(key: _kAlgo, value: CryptoKdf.algoId);
        await _s.write(
          key: _kHash,
          value: await CryptoKdf.deriveAsync(pin.trim(), newSalt),
        );
      }
      return null;
    }

    final fails = (int.tryParse(await _s.read(key: _kFails) ?? '0') ?? 0) + 1;
    await _s.write(key: _kFails, value: '$fails');
    if (fails >= 5) {
      final wait = [30, 60, 300, 900, 1800][(fails - 5).clamp(0, 4)];
      await _s.write(key: _kLockUntil, value: '${now + wait * 1000}');
      return wait;
    }
    return 0;
  }

  Future<bool> isBiometricEnabled() async =>
      (await _s.read(key: _kBiometric)) == '1';

  Future<void> setBiometricEnabled(bool enabled) async {
    await _s.write(key: _kBiometric, value: enabled ? '1' : '0');
  }
}
