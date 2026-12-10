import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../app/theme.dart';
import '../motion.dart';
import 'action_tile.dart';

/// Tarjeta de superficie unificada (borde + sombra de tokens).
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.radius = 20,
    this.color,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radiusGeom = BorderRadius.circular(radius);
    final body = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: color ?? tokens.cardSurface,
        borderRadius: radiusGeom,
        border: Border.all(color: tokens.cardBorder),
        boxShadow: tokens.cardShadows,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          borderRadius: radiusGeom,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    if (onTap == null) return body;
    return PressScale(child: body);
  }
}

/// Ícono en pastilla de color (listas, hub, filas).
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    this.color,
    this.size = 48,
    this.iconSize = 24,
  });

  final IconData icon;
  final Color? color;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tint = color ?? tokens.accent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: tint, size: iconSize),
    );
  }
}

/// Aparición breve al entrar (máx. 8 ítems).
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.maxStagger = 8,
  });

  final Widget child;
  final int index;
  final int maxStagger;

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduced(context) || index >= maxStagger) return child;
    return child
        .animate()
        .fadeIn(
          duration: AppMotion.base,
          delay: Duration(milliseconds: 40 * index),
          curve: AppMotion.curve,
        )
        .slideY(
          begin: 0.06,
          end: 0,
          duration: AppMotion.base,
          delay: Duration(milliseconds: 40 * index),
          curve: AppMotion.curve,
        );
  }
}
