import 'package:flutter/material.dart';

import 'theme.dart';

/// Paletas de acento elegibles en «Personalizar».
/// Día y noche se eligen por separado para que no haya malas combinaciones.
/// Los colores viven aquí (y en [AppColors]); las pantallas usan tokens.
class AccentPreset {
  const AccentPreset({
    required this.id,
    required this.label,
    required this.swatch,
    required this.dayAccent,
    required this.dayOnAccent,
    required this.nightAccent,
    required this.nightOnAccent,
    required this.heroGradient,
    required this.nightHeroGradient,
  });

  final String id;
  final String label;
  final Color swatch;
  final Color dayAccent;
  final Color dayOnAccent;
  final Color nightAccent;
  final Color nightOnAccent;
  /// Degradado de tarjetas hero en modo día.
  final List<Color> heroGradient;
  /// Degradado hero en modo noche (más suave, con brillo del acento).
  final List<Color> nightHeroGradient;
}

/// Bitácora (navy + cian), el look por defecto de día.
const accentBitacora = AccentPreset(
  id: 'bitacora',
  label: 'Bitácora',
  swatch: AppColors.royal,
  dayAccent: AppColors.dayAccent,
  dayOnAccent: Color(0xFFFFFFFF),
  nightAccent: AppColors.nightAccent,
  nightOnAccent: Color(0xFF04213F),
  heroGradient: [
    AppColors.heroA,
    AppColors.heroB,
    AppColors.heroC,
  ],
  nightHeroGradient: [
    Color(0xFF0C2748),
    Color(0xFF0A1D38),
    Color(0xFF061226),
  ],
);

/// Por defecto de noche: cian suave sobre navy (combina con el día Bitácora).
const accentLuna = AccentPreset(
  id: 'luna',
  label: 'Luna',
  swatch: AppColors.cyan,
  dayAccent: Color(0xFF0A6B8A),
  dayOnAccent: Color(0xFFFFFFFF),
  nightAccent: Color(0xFF6EE7F0),
  nightOnAccent: Color(0xFF04202A),
  heroGradient: [Color(0xFF0B4F6C), Color(0xFF083A52)],
  nightHeroGradient: [
    Color(0xFF0E3A4A),
    Color(0xFF0A2433),
    Color(0xFF061820),
  ],
);

const accentPresets = <AccentPreset>[
  accentBitacora,
  accentLuna,
  AccentPreset(
    id: 'esmeralda',
    label: 'Esmeralda',
    swatch: AppColors.teal,
    dayAccent: AppColors.tealDark,
    dayOnAccent: Color(0xFFFFFFFF),
    nightAccent: Color(0xFF5AD6C8),
    nightOnAccent: Color(0xFF04221F),
    heroGradient: [Color(0xFF0A5C58), Color(0xFF063E3B)],
    nightHeroGradient: [
      Color(0xFF0C3D3A),
      Color(0xFF082B29),
      Color(0xFF041C1B),
    ],
  ),
  AccentPreset(
    id: 'uva',
    label: 'Uva',
    swatch: Color(0xFF6A1B9A),
    dayAccent: Color(0xFF5E35B1),
    dayOnAccent: Color(0xFFFFFFFF),
    nightAccent: Color(0xFFCE93D8),
    nightOnAccent: Color(0xFF2A0A3D),
    heroGradient: [Color(0xFF4A148C), Color(0xFF2E0854)],
    nightHeroGradient: [
      Color(0xFF3A1A55),
      Color(0xFF2A1040),
      Color(0xFF1A0A2A),
    ],
  ),
  AccentPreset(
    id: 'rubi',
    label: 'Rubí',
    swatch: Color(0xFFC62828),
    dayAccent: Color(0xFFB71C1C),
    dayOnAccent: Color(0xFFFFFFFF),
    nightAccent: Color(0xFFFF8A80),
    nightOnAccent: Color(0xFF3B0A0A),
    heroGradient: [Color(0xFF8B1E1E), Color(0xFF4A0F0F)],
    nightHeroGradient: [
      Color(0xFF4A1818),
      Color(0xFF321010),
      Color(0xFF1E0A0A),
    ],
  ),
  AccentPreset(
    id: 'ambar',
    label: 'Ámbar',
    swatch: Color(0xFFE65100),
    dayAccent: Color(0xFFBF360C),
    dayOnAccent: Color(0xFFFFFFFF),
    nightAccent: Color(0xFFFFB74D),
    nightOnAccent: Color(0xFF3A1A00),
    heroGradient: [Color(0xFF9A3412), Color(0xFF5C1D07)],
    nightHeroGradient: [
      Color(0xFF4A2810),
      Color(0xFF321A08),
      Color(0xFF1E1004),
    ],
  ),
  AccentPreset(
    id: 'onix',
    label: 'Ónix',
    swatch: Color(0xFF455A64),
    dayAccent: Color(0xFF37474F),
    dayOnAccent: Color(0xFFFFFFFF),
    nightAccent: Color(0xFF90A4AE),
    nightOnAccent: Color(0xFF1A2428),
    heroGradient: [Color(0xFF263238), Color(0xFF101820)],
    nightHeroGradient: [
      Color(0xFF1E2A32),
      Color(0xFF141C22),
      Color(0xFF0A1014),
    ],
  ),
  AccentPreset(
    id: 'lago',
    label: 'Lago',
    swatch: Color(0xFF1565C0),
    dayAccent: Color(0xFF0D47A1),
    dayOnAccent: Color(0xFFFFFFFF),
    nightAccent: Color(0xFF64B5F6),
    nightOnAccent: Color(0xFF041E3A),
    heroGradient: [Color(0xFF0D47A1), Color(0xFF062A5C)],
    nightHeroGradient: [
      Color(0xFF0E2F5C),
      Color(0xFF0A2040),
      Color(0xFF061428),
    ],
  ),
  AccentPreset(
    id: 'altiplano',
    label: 'Altiplano',
    swatch: Color(0xFF6D4C41),
    dayAccent: Color(0xFF5D4037),
    dayOnAccent: Color(0xFFFFFFFF),
    nightAccent: Color(0xFFBCAAA4),
    nightOnAccent: Color(0xFF2A1810),
    heroGradient: [Color(0xFF4E342E), Color(0xFF3E2723)],
    nightHeroGradient: [
      Color(0xFF3A2822),
      Color(0xFF281C18),
      Color(0xFF18100C),
    ],
  ),
];

AccentPreset accentById(String? id) {
  for (final p in accentPresets) {
    if (p.id == id) return p;
  }
  return accentBitacora;
}
