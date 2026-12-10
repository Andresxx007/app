import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../app/theme.dart';
import '../motion.dart';
import 'action_tile.dart';

/// Fondo con manchas suaves (login / heroes).
///
/// [expand] = true solo en pantallas a pantalla completa (p. ej. login).
/// En headers dentro de scroll debe ser false: el alto lo marca [child].
class SoftAmbientBackground extends StatelessWidget {
  const SoftAmbientBackground({
    super.key,
    required this.colors,
    this.child,
    this.expand = false,
  });

  final List<Color> colors;
  final Widget? child;

  /// Si es true, llena el padre (Scaffold). Si es false, se ajusta al hijo.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final gradient = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors.length >= 2
            ? colors
            : [colors.first, colors.first],
      ),
    );

    if (expand) {
      return Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          DecoratedBox(decoration: gradient),
          Positioned(
            top: -90,
            right: -50,
            child: _blob(220, AppColors.heroText.withValues(alpha: 0.08)),
          ),
          Positioned(
            top: 120,
            left: -60,
            child: _blob(180, AppColors.cyan.withValues(alpha: 0.10)),
          ),
          Positioned(
            bottom: 80,
            right: -40,
            child: _blob(140, AppColors.heroText.withValues(alpha: 0.05)),
          ),
          ?child,
        ],
      );
    }

    // En listas/headers: el hijo define el tamaño; el degradado lo rellena.
    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: gradient,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: -70,
              right: -40,
              child: _blob(160, AppColors.heroText.withValues(alpha: 0.08)),
            ),
            Positioned(
              bottom: -30,
              left: -50,
              child: _blob(140, AppColors.cyan.withValues(alpha: 0.10)),
            ),
            ?child,
          ],
        ),
      ),
    );
  }

  Widget _blob(double size, Color color) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
      );
}

/// Botón primario con degradado suave del acento.
class SoftPrimaryButton extends StatelessWidget {
  const SoftPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = onPressed != null && !busy;
    final gradient = tokens.heroGradient.length >= 2
        ? tokens.heroGradient
        : [tokens.accent, tokens.accent];

    const onHero = AppColors.heroText;
    return PressScale(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(20),
          child: Ink(
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: enabled
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: gradient,
                    )
                  : null,
              color: enabled ? null : tokens.accent.withValues(alpha: 0.35),
              boxShadow: enabled
                  ? [
                      BoxShadow(
                        color: tokens.accent.withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            child: Center(
              child: busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: onHero,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(
                            fontFamily: 'Manrope',
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: onHero,
                          ),
                        ),
                        if (icon != null) ...[
                          const SizedBox(width: 8),
                          Icon(icon, color: onHero, size: 20),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Título de sección discreto.
class SoftSectionLabel extends StatelessWidget {
  const SoftSectionLabel(this.text, {super.key, this.subtitle});

  final String text;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text.toUpperCase(),
            style: TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w800,
              fontSize: 12,
              letterSpacing: 0.8,
              color: tokens.mutedText,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: TextStyle(
                color: tokens.mutedText,
                fontWeight: FontWeight.w500,
                fontSize: 12.5,
                height: 1.3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Chip de estadística (Mi cuenta).
class SoftStatChip extends StatelessWidget {
  const SoftStatChip({
    super.key,
    required this.value,
    required this.label,
  });

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: tokens.cardSurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tokens.cardBorder),
          boxShadow: tokens.cardShadows,
        ),
        child: Column(
          children: [
            Text(
              value,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: tokens.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w600,
                fontSize: 11,
                color: tokens.mutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Entrada con animación corta al aparecer.
Widget softEnter(Widget child, {int delayMs = 0}) {
  return Builder(
    builder: (context) {
      if (AppMotion.reduced(context)) return child;
      return child
          .animate()
          .fadeIn(delay: delayMs.ms, duration: 420.ms)
          .slideY(begin: 0.04, end: 0, curve: Curves.easeOutCubic);
    },
  );
}
