import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/accent_palette.dart';
import '../../app/accent_provider.dart';
import '../../app/comfort_provider.dart';
import '../../app/quick_actions_provider.dart';
import '../../app/theme.dart';
import '../../app/theme_mode.dart';
import '../../app/theme_mode_provider.dart';
import '../../core/providers.dart';
import 'module_settings.dart';

/// Diseño de la app: tema, colores día/noche, acciones rápidas y lectura.
class PersonalizarScreen extends ConsumerWidget {
  const PersonalizarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final dayAccent = ref.watch(dayAccentProvider);
    final nightAccent = ref.watch(nightAccentProvider);
    final comfort = ref.watch(comfortProvider);
    final quick = ref.watch(quickActionsProvider);
    final hide = ref.watch(hideBalancesProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final libretaOn = ref.watch(libretaModuleEnabledProvider).value ?? true;
    final garajeOn = ref.watch(garajeModuleEnabledProvider).value ?? true;

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(
        title: const Text('Personalizar'),
        actions: [
          TextButton(
            onPressed: () async {
              HapticFeedback.mediumImpact();
              await ref.read(dayAccentProvider.notifier).reset();
              await ref.read(nightAccentProvider.notifier).reset();
              await ref.read(comfortProvider.notifier).setSize(ComfortSize.normal);
              await ref.read(quickActionsProvider.notifier).reset();
              await ref.read(themeModeProvider.notifier).setMode(ThemeMode.system);
              if (hide) await ref.read(hideBalancesProvider.notifier).setValue(false);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Se restableció la apariencia.')),
                );
              }
            },
            child: const Text('Restablecer'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _Section(
            title: 'Apariencia',
            subtitle:
                'Sistema sigue el teléfono. Día y noche tienen cada uno su color.',
            child: const AppearanceSelector(),
          ),
          const SizedBox(height: 28),
          _Section(
            title: 'Color de día',
            subtitle:
                'Por defecto Bitácora (azul). Se usa con modo día o cuando el teléfono está claro.',
            child: _AccentGrid(
              selectedId: dayAccent.id,
              previewNight: false,
              onSelect: (p) {
                HapticFeedback.selectionClick();
                ref.read(dayAccentProvider.notifier).setPreset(p);
              },
            ),
          ),
          const SizedBox(height: 28),
          _Section(
            title: 'Color de noche',
            subtitle:
                'Por defecto Luna (cian). Se usa con modo noche o cuando el teléfono está oscuro.',
            child: _AccentGrid(
              selectedId: nightAccent.id,
              previewNight: true,
              onSelect: (p) {
                HapticFeedback.selectionClick();
                ref.read(nightAccentProvider.notifier).setPreset(p);
              },
            ),
          ),
          const SizedBox(height: 28),
          _Section(
            title: 'Acciones rápidas',
            subtitle:
                'Elegí qué atajos aparecen en Resumen. Gasto e Ingreso siempre quedan.',
            child: _QuickActionsEditor(
              enabled: quick,
              showLibreta: libretaOn,
              showGaraje: garajeOn,
            ),
          ),
          const SizedBox(height: 28),
          _Section(
            title: 'Lectura cómoda',
            subtitle:
                'Si se te hace chico el texto, súbelo. Solo afecta Bitácora.',
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: tokens.chipFill,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  for (final size in ComfortSize.values)
                    Expanded(
                      child: _ComfortChip(
                        size: size,
                        selected: comfort == size,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref.read(comfortProvider.notifier).setSize(size);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          _Section(
            title: 'Privacidad en pantalla',
            subtitle:
                'Ocultá los montos al abrir Resumen y Cuentas. Podés revelarlos con el ojito.',
            child: Material(
              color: tokens.cardSurface,
              borderRadius: BorderRadius.circular(16),
              child: SwitchListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: tokens.cardBorder),
                ),
                secondary: Icon(
                  hide
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: tokens.accent,
                ),
                title: Text(
                  'Ocultar saldos',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: tokens.text,
                  ),
                ),
                subtitle: Text(
                  hide ? 'Los montos se ven como ••••' : 'Los montos se muestran',
                  style: TextStyle(color: tokens.mutedText),
                ),
                value: hide,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  ref.read(hideBalancesProvider.notifier).setValue(v);
                },
              ),
            ),
          ),
          const SizedBox(height: 28),
          _Section(
            title: 'Así se ve',
            subtitle: isDark
                ? 'Vista previa con el color de noche actual.'
                : 'Vista previa con el color de día actual. Cambiá a Noche arriba para ver el otro.',
            child: const _LivePreview()
                .animate()
                .fadeIn(duration: 240.ms)
                .slideY(begin: 0.04, end: 0),
          ),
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
                    'Las tarjetas de banco en Resumen siguen el color de '
                    'cada cuenta. Acá cambia el look general: botones, '
                    'navegación y la tarjeta de saldo total.',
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

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: tokens.text,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: TextStyle(
            color: tokens.mutedText,
            fontWeight: FontWeight.w500,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 14),
        child,
      ],
    );
  }
}

class _AccentGrid extends StatelessWidget {
  const _AccentGrid({
    required this.selectedId,
    required this.previewNight,
    required this.onSelect,
  });

  final String selectedId;
  final bool previewNight;
  final ValueChanged<AccentPreset> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < accentPresets.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _AccentTile(
                  preset: accentPresets[i],
                  selected: selectedId == accentPresets[i].id,
                  previewNight: previewNight,
                  onTap: () => onSelect(accentPresets[i]),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: i + 1 < accentPresets.length
                    ? _AccentTile(
                        preset: accentPresets[i + 1],
                        selected: selectedId == accentPresets[i + 1].id,
                        previewNight: previewNight,
                        onTap: () => onSelect(accentPresets[i + 1]),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _QuickActionsEditor extends ConsumerWidget {
  const _QuickActionsEditor({
    required this.enabled,
    required this.showLibreta,
    required this.showGaraje,
  });

  final Set<QuickActionId> enabled;
  final bool showLibreta;
  final bool showGaraje;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final visible = [
      for (final id in QuickActionId.values)
        if (id != QuickActionId.libreta || showLibreta)
          if (id != QuickActionId.garaje || showGaraje) id,
    ];

    return Container(
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.cardBorder),
        boxShadow: tokens.cardShadows,
      ),
      child: Column(
        children: [
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) Divider(height: 1, color: tokens.cardBorder),
            _QuickActionRow(
              id: visible[i],
              on: enabled.contains(visible[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickActionRow extends ConsumerWidget {
  const _QuickActionRow({required this.id, required this.on});

  final QuickActionId id;
  final bool on;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final locked = id.lockedOn;
    return SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      secondary: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: tokens.chipFill,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(id.icon, color: tokens.accent, size: 20),
      ),
      title: Text(
        id.label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: tokens.text,
        ),
      ),
      subtitle: locked
          ? Text(
              'Siempre visible',
              style: TextStyle(color: tokens.mutedText, fontSize: 12),
            )
          : null,
      value: on,
      onChanged: locked
          ? null
          : (v) {
              HapticFeedback.selectionClick();
              ref.read(quickActionsProvider.notifier).setEnabled(id, v);
            },
    );
  }
}

class _ComfortChip extends StatelessWidget {
  const _ComfortChip({
    required this.size,
    required this.selected,
    required this.onTap,
  });

  final ComfortSize size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: selected
          ? tokens.cardSurface
          : tokens.chipFill.withValues(alpha: 0),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? tokens.cardBorder
                  : tokens.chipFill.withValues(alpha: 0),
            ),
            boxShadow: selected ? tokens.cardShadows : null,
          ),
          child: Text(
            size.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected ? tokens.text : tokens.mutedText,
            ),
          ),
        ),
      ),
    );
  }
}

class _AccentTile extends StatelessWidget {
  const _AccentTile({
    required this.preset,
    required this.selected,
    required this.previewNight,
    required this.onTap,
  });

  final AccentPreset preset;
  final bool selected;
  final bool previewNight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final gradient =
        previewNight ? preset.nightHeroGradient : preset.heroGradient;
    final accentDot = previewNight ? preset.nightAccent : preset.dayAccent;
    return Material(
      color: tokens.cardSurface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? tokens.accent : tokens.cardBorder,
              width: selected ? 2 : 1,
            ),
            boxShadow: selected ? tokens.cardShadows : null,
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradient,
                  ),
                  border: Border.all(color: accentDot.withValues(alpha: 0.5)),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        color: AppColors.heroText,
                        size: 22,
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.label,
                      style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: tokens.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 18,
                      height: 6,
                      decoration: BoxDecoration(
                        color: accentDot,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LivePreview extends ConsumerWidget {
  const _LivePreview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final quick = ref.watch(quickActionsProvider);
    final previewActions = [
      if (quick.contains(QuickActionId.expense))
        (Icons.south_west_rounded, 'Gasto', tokens.expense),
      if (quick.contains(QuickActionId.income))
        (Icons.north_east_rounded, 'Ingreso', tokens.income),
      if (quick.contains(QuickActionId.transfer))
        (Icons.swap_horiz_rounded, 'Transferir', tokens.accent),
    ].take(3).toList();

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: tokens.heroGradient,
            ),
            boxShadow: [
              BoxShadow(
                color: tokens.heroGradient.first.withValues(alpha: 0.32),
                blurRadius: 22,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/brand/logo.jpg',
                      width: 36,
                      height: 36,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.menu_book_rounded,
                        color: AppColors.heroText.withValues(alpha: 0.9),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Hola',
                      style: TextStyle(
                        color: AppColors.heroText.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Icon(
                    Theme.of(context).brightness == Brightness.dark
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                    color: AppColors.heroText.withValues(alpha: 0.85),
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Todas tus cuentas',
                style: TextStyle(
                  color: AppColors.heroText.withValues(alpha: 0.8),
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
              const SizedBox(height: 8),
              Text(
                'Así se ve tu saldo con el color elegido',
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
        if (previewActions.isNotEmpty)
          Row(
            children: [
              for (var i = 0; i < previewActions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _MiniAction(
                    icon: previewActions[i].$1,
                    label: previewActions[i].$2,
                    color: previewActions[i].$3,
                  ),
                ),
              ],
            ],
          ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () {},
            child: const Text('Botón principal'),
          ),
        ),
      ],
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: tokens.text,
            ),
          ),
        ],
      ),
    );
  }
}
