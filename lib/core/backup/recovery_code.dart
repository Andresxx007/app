import 'dart:math';

/// Alfabeto de 32 símbolos (sin 0, O, 1, I para no confundir al anotarlo).
const recoveryAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// 24 caracteres de un alfabeto de 32: 120 bits.
/// Formato visible: `XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`.
String generateRecoveryCode([Random? random]) {
  final r = random ?? Random.secure();
  final raw = List.generate(
    24,
    (_) => recoveryAlphabet[r.nextInt(recoveryAlphabet.length)],
  ).join();
  return formatRecoveryCode(raw);
}

/// Agrupa de 4 en 4 con guiones.
String formatRecoveryCode(String normalized) {
  return [
    for (var i = 0; i < normalized.length; i += 4)
      normalized.substring(i, (i + 4).clamp(0, normalized.length)),
  ].join('-');
}

/// Para comparar y derivar la clave: sin guiones, espacios ni minúsculas.
String normalizeRecoveryCode(String input) =>
    input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// ¿Tiene la forma de un código de recuperación (24 símbolos del alfabeto)?
bool isValidRecoveryCode(String input) {
  final n = normalizeRecoveryCode(input);
  if (n.length != 24) return false;
  return n.split('').every(recoveryAlphabet.contains);
}

/// Últimos 4 caracteres (sin guiones), para confirmar que se anotó.
String recoveryCodeLastFour(String code) {
  final n = normalizeRecoveryCode(code);
  return n.length <= 4 ? n : n.substring(n.length - 4);
}

/// ¿Lo que escribió el usuario coincide con los últimos 4 del código?
bool confirmsRecoveryCode(String code, String typed) {
  final t = normalizeRecoveryCode(typed);
  return t.length == 4 && t == recoveryCodeLastFour(code);
}
