// 1.10 B4: contraste WCAG de los pares texto/fondo del tema, claro y oscuro.
// Texto normal: mínimo 4,5:1. Cualquier par que baje de ahí hace fallar la
// prueba y la lista de pares sale en el mensaje.
import 'dart:io';
import 'dart:math' as math;

import 'package:bitacora/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _lin(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);

/// Pinta [fg] (con su transparencia) sobre [bg] opaco.
Color _over(Color fg, Color bg) {
  final a = fg.a;
  return Color.from(
    alpha: 1,
    red: fg.r * a + bg.r * (1 - a),
    green: fg.g * a + bg.g * (1 - a),
    blue: fg.b * a + bg.b * (1 - a),
  );
}

double contrast(Color fg, Color bg) {
  final b = bg.a < 1 ? _over(bg, const Color(0xFF000000)) : bg;
  final f = _over(fg, b);
  final l1 = _luminance(f);
  final l2 = _luminance(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

class _Pair {
  const _Pair(this.name, this.fg, this.bg);
  final String name;
  final Color fg;
  final Color bg;
}

List<_Pair> _pairsFor(AppTokens t, {required bool dark}) {
  final mode = dark ? 'oscuro' : 'claro';
  final hint = buildTheme(dark ? Brightness.dark : Brightness.light)
      .inputDecorationTheme
      .hintStyle!
      .color!;
  // Fondo real de una superficie que puede llevar transparencia encima.
  Color solid(Color c, Color under) => _over(c, under);
  final warnOnSurface = solid(t.warningSurface, t.cardSurface);
  return [
    _Pair('$mode · texto sobre fondo de página', t.text, t.pageBackground),
    _Pair('$mode · texto sobre tarjeta', t.text, t.cardSurface),
    _Pair('$mode · texto sobre superficie elevada', t.text, t.elevatedSurface),
    _Pair('$mode · texto sobre campo/chip', t.text, t.chipFill),
    _Pair('$mode · texto secundario sobre página', t.mutedText, t.pageBackground),
    _Pair('$mode · texto secundario sobre tarjeta', t.mutedText, t.cardSurface),
    _Pair('$mode · texto secundario sobre superficie elevada', t.mutedText,
        t.elevatedSurface),
    _Pair('$mode · texto secundario sobre campo/chip', t.mutedText, t.chipFill),
    // El color de la pista sale del tema real, no de una copia.
    _Pair('$mode · pista (hint) sobre campo', hint, t.chipFill),
    _Pair('$mode · acento (enlaces, botón de texto) sobre página', t.accent,
        t.pageBackground),
    _Pair('$mode · acento sobre tarjeta', t.accent, t.cardSurface),
    _Pair('$mode · acento sobre campo/chip', t.accent, t.chipFill),
    _Pair('$mode · texto del botón principal', t.onAccent, t.accent),
    _Pair('$mode · ingreso sobre página', t.income, t.pageBackground),
    _Pair('$mode · ingreso sobre tarjeta', t.income, t.cardSurface),
    _Pair('$mode · ingreso sobre campo/chip', t.income, t.chipFill),
    _Pair('$mode · gasto sobre página', t.expense, t.pageBackground),
    _Pair('$mode · gasto sobre tarjeta', t.expense, t.cardSurface),
    _Pair('$mode · gasto sobre campo/chip', t.expense, t.chipFill),
    _Pair('$mode · aviso sobre su fondo', t.warning, warnOnSurface),
    _Pair('$mode · aviso sobre tarjeta', t.warning, t.cardSurface),
    _Pair('$mode · aviso sobre página', t.warning, t.pageBackground),
    _Pair('$mode · barra inferior: seleccionado', t.accent, t.navBackground),
    _Pair('$mode · barra inferior: no seleccionado', t.mutedText, t.navBackground),
    // Avisos emergentes: fondo = acento (claro) o superficie elevada (oscuro).
    _Pair('$mode · aviso emergente',
        dark ? t.text : t.onAccent, dark ? t.elevatedSurface : t.accent),
    // Tarjetas con degradado azul (iguales en ambos modos).
    for (final g in t.heroGradient) ...[
      _Pair('$mode · texto sobre el degradado de la tarjeta principal',
          AppColors.heroText, g),
      _Pair('$mode · texto atenuado sobre el degradado', AppColors.heroMuted, g),
      _Pair('$mode · aviso sobre el degradado', AppColors.heroWarning, g),
      // La tarjeta de patrimonio usa los colores de noche encima del degradado.
      _Pair('$mode · ingreso (noche) sobre el degradado',
          AppTokens.dark().income, g),
      _Pair('$mode · gasto (noche) sobre el degradado',
          AppTokens.dark().expense, g),
    ],
  ];
}

void main() {
  test('la fórmula de contraste coincide con valores conocidos', () {
    expect(contrast(const Color(0xFF000000), const Color(0xFFFFFFFF)),
        closeTo(21, 0.001));
    expect(contrast(const Color(0xFFFFFFFF), const Color(0xFFFFFFFF)),
        closeTo(1, 0.001));
    // Gris #767676 sobre blanco: 4,54:1 (referencia clásica de WCAG).
    expect(contrast(const Color(0xFF767676), const Color(0xFFFFFFFF)),
        closeTo(4.54, 0.02));
    expect(contrast(const Color(0xFF777777), const Color(0xFFFFFFFF)),
        lessThan(4.5));
  });

  for (final dark in [false, true]) {
    test('tema ${dark ? 'oscuro' : 'claro'}: ningún par baja de 4,5:1', () {
      final tokens = dark ? AppTokens.dark() : AppTokens.light();
      final failing = <String>[];
      for (final p in _pairsFor(tokens, dark: dark)) {
        final c = contrast(p.fg, p.bg);
        // ignore: avoid_print
        print('CONTRASTE ${c.toStringAsFixed(2)}:1  ${p.name}');
        if (c < 4.5) failing.add('${p.name}: ${c.toStringAsFixed(2)}:1');
      }
      expect(failing, isEmpty, reason: 'Pares bajo 4,5:1:\n${failing.join('\n')}');
    });
  }

  test('la búsqueda global usa solo colores del tema', () {
    final src = File('lib/features/search/search_screen.dart').readAsStringSync();
    expect(src.contains('Color(0x'), isFalse);
    expect(src.contains('Colors.'), isFalse);
  });
}
