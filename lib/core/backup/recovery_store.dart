import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'recovery_code.dart';

/// Guarda el código de recuperación en el Keystore del teléfono.
///
/// El código es la contraseña de los respaldos: así la app puede respaldar
/// sola. Nunca se escribe en un archivo ni se registra en logs.
class RecoveryStore {
  RecoveryStore({FlutterSecureStorage? storage})
      : _s = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                resetOnError: false,
              ),
            );

  final FlutterSecureStorage _s;

  static const _kCode = 'recovery_code_v1';
  static const _kAcked = 'recovery_code_acked_v1';

  Future<String?> readCode() async {
    final v = await _s.read(key: _kCode);
    if (v == null || v.isEmpty) return null;
    return v;
  }

  Future<bool> hasCode() async => (await readCode()) != null;

  /// El usuario confirmó que lo anotó (escribió los últimos 4 caracteres).
  Future<bool> isAcked() async => (await _s.read(key: _kAcked)) == '1';

  /// Guarda [code] con el formato XXXX-XXXX-… [acked]: ya está anotado
  /// (p. ej. lo escribió el propio usuario al restaurar).
  Future<void> saveCode(String code, {required bool acked}) async {
    await _s.write(
      key: _kCode,
      value: formatRecoveryCode(normalizeRecoveryCode(code)),
    );
    await _s.write(key: _kAcked, value: acked ? '1' : '0');
  }

  Future<void> markAcked() => _s.write(key: _kAcked, value: '1');

  /// ¿Hay un código guardado que el usuario todavía no confirmó?
  Future<bool> isPending() async => (await hasCode()) && !(await isAcked());
}
