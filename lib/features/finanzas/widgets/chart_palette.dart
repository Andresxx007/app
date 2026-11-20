import 'package:flutter/material.dart';

import '../../../app/theme.dart';

class ChartPalette {
  static const bars = <Color>[
    AppColors.teal,
    AppColors.cyan,
    AppColors.royal,
    Color(0xFF5B8DEF),
    Color(0xFF7C5CFF),
    Color(0xFFFF8A5B),
    Color(0xFF2E9E5B),
    Color(0xFFE6B800),
  ];

  static Color at(int i) => bars[i % bars.length];
}
