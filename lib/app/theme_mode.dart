import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'theme.dart';
import 'theme_mode_provider.dart';

/// Botón sol/luna para el encabezado. Alterna entre día y noche
/// (si está en Sistema, salta al opuesto del brillo actual).
class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key, this.lightIcons = false});

  /// Íconos claros (para poner sobre el hero navy).
  final bool lightIcons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(themeModeProvider); // rebuild si cambia el modo guardado
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tokens = context.tokens;
    final icon = isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded;
    final color = lightIcons ? AppColors.heroText : tokens.text;

    return IconButton(
      tooltip: isDark ? 'Modo día' : 'Modo noche',
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: color,
      ),
      onPressed: () {
        HapticFeedback.selectionClick();
        // Fija día/noche (sale de «Sistema») al opuesto del brillo actual.
        ref.read(themeModeProvider.notifier).setMode(
              isDark ? ThemeMode.light : ThemeMode.dark,
            );
      },
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) => RotationTransition(
          turns: Tween(begin: 0.75, end: 1.0).animate(anim),
          child: FadeTransition(opacity: anim, child: child),
        ),
        child: Icon(icon, key: ValueKey(icon), color: color),
      ),
    );
  }
}

/// Selector Sistema / Día / Noche para Ajustes.
class AppearanceSelector extends ConsumerWidget {
  const AppearanceSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final tokens = context.tokens;

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (final entry in const [
            (ThemeMode.system, 'Sistema', Icons.brightness_auto_rounded),
            (ThemeMode.light, 'Día', Icons.light_mode_rounded),
            (ThemeMode.dark, 'Noche', Icons.dark_mode_rounded),
          ])
            Expanded(
              child: _Segment(
                selected: mode == entry.$1,
                label: entry.$2,
                icon: entry.$3,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref.read(themeModeProvider.notifier).setMode(entry.$1);
                },
              ),
            ),
        ],
      ),
    ).animate().fadeIn(duration: 220.ms).slideY(begin: 0.04, end: 0);
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.selected,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final bool selected;
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: selected ? tokens.cardSurface : tokens.chipFill.withValues(alpha: 0),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected ? tokens.cardShadows : null,
            border: Border.all(
              color: selected ? tokens.cardBorder : tokens.chipFill.withValues(alpha: 0),
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? tokens.accent : tokens.mutedText,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? tokens.text : tokens.mutedText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
