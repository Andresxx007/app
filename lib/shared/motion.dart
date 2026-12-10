import 'package:flutter/material.dart';

/// Duraciones y curvas de Bitácora. Solo opacity / transform.
class AppMotion {
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const curve = Curves.easeOutCubic;

  /// Respeta «reducir animaciones» del sistema.
  static Duration d(BuildContext context, Duration value) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);
}
