import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/accent_palette.dart';
import '../../app/accent_provider.dart';
import '../../app/theme.dart';
import '../../app/theme_mode.dart';

/// Diseño de la app: tema, color de acento y vista previa.
class PersonalizarScreen extends ConsumerWidget {
  const PersonalizarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final accent = ref.watch(accentProvider);

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(title: const Text('Personalizar')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'Apariencia',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: tokens.text,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Elige si la app sigue al sistema o queda fija en día o noche.',
            style: TextStyle(color: tokens.mutedText, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          const AppearanceSelector(),
          const SizedBox(height: 28),
          Text(
            'Color de acento',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: tokens.text,
                ),
          ),
          const SizedBox(height: 6),
          Text(
            'Botones, enlaces y la tarjeta de saldo total toman este color.',
            style: TextStyle(color: tokens.mutedText, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final p in accentPresets)
                _AccentChip(
                  preset: p,
                  selected: accent.id == p.id,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(accentProvider.notifier).setPreset(p);
                  },
                ),
            ],
          ),
          const SizedBox(height: 28),
          Text(
            'Vista previa',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: tokens.text,
                ),
          ),
          const SizedBox(height: 12),
          const _PreviewCard()
              .animate()
              .fadeIn(duration: 240.ms)
              .slideY(begin: 0.04, end: 0),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.chipFill,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tokens.cardBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, color: tokens.accent, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Las tarjetas de cada banco o billetera en Resumen '
                    'siguen los colores de esa cuenta. Aquí solo cambia el '
                    'color general de la app.',
                    style: TextStyle(
                      color: tokens.mutedText,
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccentChip extends StatelessWidget {
  const _AccentChip({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final AccentPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.cardSurface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: 104,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? tokens.accent : tokens.cardBorder,
              width: selected ? 2 : 1,
            ),
            boxShadow: selected ? tokens.cardShadows : null,
          ),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: preset.heroGradient,
                  ),
                  border: Border.all(color: tokens.cardBorder),
                ),
                child: selected
                    ? Icon(Icons.check_rounded, color: AppColors.heroText, size: 20)
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                preset.label,
                textAlign: TextAlign.center,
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

class _PreviewCard extends StatelessWidget {
  const _PreviewCard();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: tokens.heroGradient,
            ),
            boxShadow: [
              BoxShadow(
                color: tokens.heroGradient.first.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Todas tus cuentas',
                style: TextStyle(
                  color: AppColors.heroText.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Bs 1.250,00',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      color: AppColors.heroText,
                      fontSize: 30,
                    ).tabular,
              ),
              const SizedBox(height: 10),
              Text(
                'Así se ve el saldo total con tu color',
                style: TextStyle(
                  color: AppColors.heroMuted,
                  fontWeight: FontWeight.w500,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () {},
                child: const Text('Botón principal'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: () {},
                child: const Text('Secundario'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () {},
            child: const Text('Enlace de acento'),
          ),
        ),
      ],
    );
  }
}
