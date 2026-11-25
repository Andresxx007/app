import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Colores de series de gráficos: parten de los tokens del tema (legibles en
/// claro/oscuro) y completan con tonos categóricos neutros.
class ChartPalette {
  static List<Color> of(BuildContext context) {
    final t = context.tokens;
    final dark = context.isDark;
    return <Color>[
      t.accent,
      t.income,
      t.warning,
      t.expense,
      dark ? const Color(0xFF8FB4FF) : const Color(0xFF2F5FD0),
      dark ? const Color(0xFFB59CFF) : const Color(0xFF6B47E0),
      dark ? const Color(0xFFFFA98A) : const Color(0xFFC4572A),
      t.mutedText,
    ];
  }

  static Color at(BuildContext context, int i) {
    final colors = of(context);
    return colors[i % colors.length];
  }
}
