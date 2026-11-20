import 'package:flutter/material.dart';

/// Márgenes y ancho máximo para que se vea bien en pantallas chicas y grandes.
class ScreenPad extends StatelessWidget {
  const ScreenPad({
    super.key,
    required this.child,
    this.top = 8,
    this.bottom = 32,
  });

  final Widget child;
  final double top;
  final double bottom;

  static EdgeInsets paddingOf(
    BuildContext context, {
    double top = 8,
    double bottom = 32,
  }) {
    final w = MediaQuery.sizeOf(context).width;
    final horizontal = w < 360 ? 14.0 : (w > 600 ? 28.0 : 20.0);
    return EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom);
  }

  static double contentMaxWidth(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 900) return 720;
    if (w >= 600) return 560;
    return w;
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: contentMaxWidth(context)),
        child: Padding(
          padding: paddingOf(context, top: top, bottom: bottom),
          child: child,
        ),
      ),
    );
  }
}
