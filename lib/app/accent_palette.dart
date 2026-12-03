import 'package:flutter/material.dart';

import 'theme.dart';

/// Paletas de acento elegibles en «Personalizar».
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
  });

  final String id;
  final String label;
  final Color swatch;
  final Color dayAccent;
  final Color dayOnAccent;
  final Color nightAccent;
  final Color nightOnAccent;
  final List<Color> heroGradient;
}

/// Bitácora (navy + cian), el look por defecto.
const accentBitacora = AccentPreset(
  id: 'bitacora',
  label: 'Bitácora',
  swatch: AppColors.royal,
  dayAccent: AppColors.dayAccent,
  dayOnAccent: Color(0xFFFFFFFF),
  nightAccent: AppColors.nightAccent,
  nightOnAccent: Color(0xFF04213F),
  heroGradient: [AppColors.heroA, AppColors.heroC],
);

const accentPresets = <AccentPreset>[
  accentBitacora,
  AccentPreset(
    id: 'esmeralda',
    label: 'Esmeralda',
    swatch: AppColors.teal,
    dayAccent: AppColors.tealDark,
    dayOnAccent: Color(0xFFFFFFFF),
    nightAccent: Color(0xFF5AD6C8),
    nightOnAccent: Color(0xFF04221F),
    heroGradient: [Color(0xFF0A5C58), Color(0xFF063E3B)],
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
  ),
];

AccentPreset accentById(String? id) {
  for (final p in accentPresets) {
    if (p.id == id) return p;
  }
  return accentBitacora;
}
