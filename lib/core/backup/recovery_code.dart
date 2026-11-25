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

/// Letras o números escritos que nunca aparecen en un código (O, 0, I, 1),
/// sin repetir y en el orden en que aparecen.
List<String> invalidRecoveryChars(String input) {
  final out = <String>[];
  for (final c in normalizeRecoveryCode(input).split('')) {
    if (!recoveryAlphabet.contains(c) && !out.contains(c)) out.add(c);
  }
  return out;
}

/// Grupos de 4 (empezando en 1) en los que [typed] no coincide con [saved].
List<int> mismatchedRecoveryGroups(String saved, String typed) {
  final s = normalizeRecoveryCode(saved);
  final t = normalizeRecoveryCode(typed);
  final groups = (s.length / 4).ceil();
  return [
    for (var g = 0; g < groups; g++)
      if (_group(s, g) != _group(t, g)) g + 1,
  ];
}

String _group(String n, int g) {
  final start = g * 4;
  if (start >= n.length) return '';
  return n.substring(start, (start + 4).clamp(0, n.length));
}

/// Confusiones típicas al copiar a mano. Las letras que no existen en el
/// alfabeto (O, 0, I, 1) solo apuntan a letras que sí existen.
const recoverySimilarChars = <String, List<String>>{
  '5': ['S'],
  'S': ['5'],
  '2': ['Z'],
  'Z': ['2'],
  '8': ['B'],
  'B': ['8'],
  '6': ['G'],
  'G': ['6'],
  'U': ['V'],
  'V': ['U'],
  'D': ['Q'],
  'Q': ['D'],
  'M': ['N'],
  'N': ['M'],
  'T': ['7'],
  '7': ['T'],
  'O': ['D', 'Q'],
  '0': ['D', 'Q'],
  'I': ['L', 'J', 'T'],
  '1': ['L', 'J', 'T', '7'],
};

/// Códigos parecidos a [typed]: cambia letras inválidas por las parecidas y,
/// además, prueba cambiar **una** letra válida por su parecida. Solo devuelve
/// códigos válidos y como mucho [max].
List<String> similarRecoveryCodes(String typed, {int max = 120}) {
  final n = normalizeRecoveryCode(typed);
  if (n.length != 24) return const [];

  // Primero se arreglan las letras que no pueden estar en un código.
  var bases = <String>[''];
  for (final c in n.split('')) {
    final options = recoveryAlphabet.contains(c)
        ? [c]
        : (recoverySimilarChars[c] ?? const <String>[]);
    if (options.isEmpty) return const [];
    bases = [
      for (final b in bases)
        for (final o in options) '$b$o',
    ];
    if (bases.length > max) bases = bases.sublist(0, max);
  }

  final out = <String>[];
  void add(String code) {
    if (out.length < max && code != n && !out.contains(code)) out.add(code);
  }

  for (final b in bases) {
    add(b);
  }
  for (final b in bases) {
    for (var i = 0; i < b.length; i++) {
      for (final alt in recoverySimilarChars[b[i]] ?? const <String>[]) {
        if (!recoveryAlphabet.contains(alt)) continue;
        add(b.replaceRange(i, i + 1, alt));
      }
    }
  }
  return out;
}

/// Mientras se escribe: mayúsculas, solo letras y números, guion cada 4 y
/// como mucho 24 símbolos. El cursor se queda donde estaba.
class RecoveryCodeFormatter {
  const RecoveryCodeFormatter._();

  static ({String text, int cursor}) format(String text, int cursor) {
    final n = normalizeRecoveryCode(text);
    final clipped = n.length > 24 ? n.substring(0, 24) : n;
    final formatted = formatRecoveryCode(clipped);
    final safeCursor = cursor.clamp(0, text.length);
    final before = normalizeRecoveryCode(text.substring(0, safeCursor))
        .length
        .clamp(0, clipped.length);
    final pos = before == 0 ? 0 : before + (before - 1) ~/ 4;
    return (text: formatted, cursor: pos.clamp(0, formatted.length));
  }
}
