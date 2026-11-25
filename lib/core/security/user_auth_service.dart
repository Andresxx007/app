import 'dart:convert';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'crypto_kdf.dart';

/// Perfil local + credenciales (offline, cifrado en el dispositivo).
///
/// Estándares: Android Keystore, PBKDF2-HMAC-SHA256 (NIST/OWASP),
/// lockout progresivo y comparación en tiempo constante.
class UserAuthService {
  UserAuthService({FlutterSecureStorage? storage})
      : _s = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                // false: no borrar credenciales ante corrupción; se recupera con
                // respaldo + nueva contraseña en vez de reset silencioso.
                resetOnError: false,
              ),
            );

  final FlutterSecureStorage _s;

  static const _kUser = 'auth_username';
  static const _kName = 'auth_display_name';
  static const _kHash = 'auth_pw_hash';
  static const _kSalt = 'auth_pw_salt';
  static const _kAlgo = 'auth_pw_algo';
  static const _kFails = 'auth_pw_fails';
  static const _kLockUntil = 'auth_pw_lock_until';
  static const _kBiometric = 'biometric_enabled';
  static const _kHideBalances = 'hide_balances';

  /// Cuentas antiguas (SHA256×12000) se migran a PBKDF2 al primer login ok.
  static const _legacyAlgo = 'sha256-iter-12000';

  Future<bool> hasAccount() async => (await _s.read(key: _kHash)) != null;

  Future<String?> username() => _s.read(key: _kUser);

  Future<String?> displayName() => _s.read(key: _kName);

  Future<void> setDisplayName(String name) async {
    await _s.write(key: _kName, value: name.trim());
  }

  Future<String> _derive(String password, String salt, String? algo) async {
    if (algo == _legacyAlgo) {
      return Isolate.run(() => _legacyHash(password, salt));
    }
    return CryptoKdf.deriveAsync(password, salt);
  }

  static String _legacyHash(String password, String salt) {
    List<int> bytes = utf8.encode('$salt:$password');
    for (var i = 0; i < 12000; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return base64.encode(bytes);
  }

  Future<String?> register({
    required String displayName,
    required String username,
    required String password,
  }) async {
    final name = displayName.trim();
    final user = username.trim().toLowerCase();
    if (name.length < 2) return 'Escribe tu nombre';
    if (user.length < 3) return 'El usuario debe tener al menos 3 caracteres';
    if (!RegExp(r'^[a-z0-9._]+$').hasMatch(user)) {
      return 'Usuario: solo letras, números, punto o guión bajo';
    }
    final policy = PasswordPolicy.validate(password);
    if (policy != null) return policy;

    final salt = CryptoKdf.randomSalt();
    await _s.write(key: _kName, value: name);
    await _s.write(key: _kUser, value: user);
    await _s.write(key: _kSalt, value: salt);
    await _s.write(key: _kAlgo, value: CryptoKdf.algoId);
    await _s.write(
      key: _kHash,
      value: await CryptoKdf.deriveAsync(password, salt),
    );
    await _s.write(key: _kFails, value: '0');
    await _s.delete(key: _kLockUntil);
    return null;
  }

  /// Segundos restantes de bloqueo por fuerza bruta, o null si no hay.
  Future<int?> passwordLockSecondsRemaining() async {
    final until = int.tryParse(await _s.read(key: _kLockUntil) ?? '') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now >= until) return null;
    return ((until - now) / 1000).ceil();
  }

  Future<DateTime?> passwordLockUntil() async {
    final until = int.tryParse(await _s.read(key: _kLockUntil) ?? '') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now >= until) return null;
    return DateTime.fromMillisecondsSinceEpoch(until);
  }

  /// null = ok; >0 = segundos de espera; 0 = incorrecto.
  Future<int?> verifyPassword({
    required String username,
    required String password,
  }) async {
    final locked = await passwordLockSecondsRemaining();
    if (locked != null) return locked;
    final now = DateTime.now().millisecondsSinceEpoch;

    final savedUser = (await _s.read(key: _kUser) ?? '').toLowerCase();
    final salt = await _s.read(key: _kSalt);
    final saved = await _s.read(key: _kHash);
    final algo = await _s.read(key: _kAlgo) ?? _legacyAlgo;

    final saltForWork = salt ?? CryptoKdf.randomSalt();
    final computed = await _derive(password, saltForWork, algo);
    final userOk = username.trim().toLowerCase() == savedUser;
    final passOk =
        salt != null && saved != null && CryptoKdf.secureEquals(saved, computed);

    if (userOk && passOk) {
      await _s.write(key: _kFails, value: '0');
      if (algo != CryptoKdf.algoId) {
        final newSalt = CryptoKdf.randomSalt();
        await _s.write(key: _kSalt, value: newSalt);
        await _s.write(key: _kAlgo, value: CryptoKdf.algoId);
        await _s.write(
          key: _kHash,
          value: await CryptoKdf.deriveAsync(password, newSalt),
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

  Future<String?> changePassword({
    required String current,
    required String next,
  }) async {
    final user = await username();
    if (user == null) return 'Sin cuenta';
    final check = await verifyPassword(username: user, password: current);
    if (check != null) {
      if (check > 0) return 'Demasiados intentos. Espera $check s.';
      return 'Contraseña actual incorrecta';
    }
    final policy = PasswordPolicy.validate(next);
    if (policy != null) return policy;
    final salt = CryptoKdf.randomSalt();
    await _s.write(key: _kSalt, value: salt);
    await _s.write(key: _kAlgo, value: CryptoKdf.algoId);
    await _s.write(key: _kHash, value: await CryptoKdf.deriveAsync(next, salt));
    return null;
  }

  Future<bool> isBiometricEnabled() async =>
      (await _s.read(key: _kBiometric)) == '1';

  Future<void> setBiometricEnabled(bool enabled) async {
    await _s.write(key: _kBiometric, value: enabled ? '1' : '0');
  }

  Future<bool> hideBalances() async =>
      (await _s.read(key: _kHideBalances)) == '1';

  Future<void> setHideBalances(bool hide) async {
    await _s.write(key: _kHideBalances, value: hide ? '1' : '0');
  }

  Future<Map<String, String>> securitySnapshot() async {
    final algo = await _s.read(key: _kAlgo) ?? _legacyAlgo;
    final bio = await isBiometricEnabled();
    return {
      'hash': algo == CryptoKdf.algoId
          ? 'PBKDF2-HMAC-SHA256 (120k)'
          : 'Legacy (se actualiza al entrar)',
      'storage': 'Android Keystore / EncryptedSharedPreferences',
      'biometric': bio ? 'Activada' : 'Desactivada',
      'lockout': 'Sí (escalonado tras 5 fallos)',
    };
  }
}
