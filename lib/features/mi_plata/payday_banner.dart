import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import 'armar_plan_sheet.dart';
import 'mi_plata_providers.dart';
import 'payday_settings.dart';

/// Oferta de armar el plan el día que cobras (o cuando hay mucho por asignar).
class PaydayBanner extends ConsumerWidget {
  const PaydayBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(monthPlanProvider);
    final view = async.asData?.value;
    if (view == null) return const SizedBox.shrink();

    return FutureBuilder<(bool, bool)>(
      future: () async {
        final d = await PaydaySettings.isDismissed(view.plan.month);
        final a = await PaydaySettings.isArmed(view.plan.month);
        return (d, a);
      }(),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final (dismissed, armed) = snap.data!;
        final show = PaydaySettings.shouldOffer(
          view: view,
          dismissed: dismissed,
          armed: armed,
          pendingIncomeCents: view.expectedIncomeCents,
        );
        if (!show) return const SizedBox.shrink();

        final tokens = context.tokens;
        final monto = view.plan.incomeReceivedCents > 0
            ? view.plan.incomeReceivedCents
            : view.expectedIncomeCents;
        return Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            color: tokens.chipFill,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.accent.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                monto > 0
                    ? 'Llegó tu sueldo: ${Money.format(monto, 'BOB')}. ¿Armamos el plan del mes?'
                    : '¿Armamos el plan del mes?',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: tokens.text,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  FilledButton(
                    onPressed: () async {
                      final ok = await showArmarPlanSheet(
                        context: context,
                        ref: ref,
                        initial: view,
                      );
                      if (ok && context.mounted) {
                        context.push('/mi-plata');
                      }
                      ref.invalidate(monthPlanProvider);
                    },
                    child: const Text('Armar plan'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () async {
                      await PaydaySettings.dismiss(view.plan.month);
                      ref.invalidate(monthPlanProvider);
                    },
                    child: const Text('Ahora no'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Aviso corto en Hoy si la proyección marca aprieto.
class AprietoBanner extends ConsumerWidget {
  const AprietoBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(monthPlanProvider);
    final view = async.asData?.value;
    if (view == null || !view.hasPlan || view.isSimple) {
      return const SizedBox.shrink();
    }
    return FutureBuilder(
      future: ref.read(monthPlanRepositoryProvider).projectMonth(view),
      builder: (context, snap) {
        final p = snap.data;
        if (p == null || !p.hasSqueeze) return const SizedBox.shrink();
        final tokens = context.tokens;
        return Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            color: tokens.warningSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.warning.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: tokens.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Se viene un día de aprieto el día ${p.squeezeDay!.day}. '
                  'Basado en lo que anotaste.',
                  style: TextStyle(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => context.push('/mi-plata'),
                child: const Text('Ver'),
              ),
            ],
          ),
        );
      },
    );
  }
}
