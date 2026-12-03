import 'package:bitacora/app/accent_palette.dart';
import 'package:bitacora/app/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accentById vuelve a Bitácora si el id no existe', () {
    expect(accentById(null).id, 'bitacora');
    expect(accentById('no-existe').id, 'bitacora');
    expect(accentById('esmeralda').id, 'esmeralda');
  });

  test('cada paleta arma un tema claro y oscuro con acento propio', () {
    for (final p in accentPresets) {
      final light = AppTokens.light(p);
      final dark = AppTokens.dark(p);
      expect(light.accent, p.dayAccent, reason: p.id);
      expect(dark.accent, p.nightAccent, reason: p.id);
      expect(light.heroGradient.first, p.heroGradient.first, reason: p.id);
      expect(buildTheme(Brightness.light, accent: p).colorScheme.primary,
          p.dayAccent);
      expect(buildTheme(Brightness.dark, accent: p).colorScheme.primary,
          p.nightAccent);
    }
  });

  test('hay al menos 5 paletas con etiquetas en español', () {
    expect(accentPresets.length, greaterThanOrEqualTo(5));
    for (final p in accentPresets) {
      expect(p.label.trim(), isNotEmpty);
      expect(RegExp(r'[A-ZÁÉÍÓÚÑ]').hasMatch(p.label), isTrue);
    }
  });
}
