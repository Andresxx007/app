import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../core/money/month_plan_math.dart';
import '../../shared/widgets/app_form_sheet.dart';
import 'data/month_plan_repository.dart';
import 'mi_plata_providers.dart';
import 'payday_settings.dart';

/// Wizard corto: ajustar sobres con +/− hasta dejar «Por asignar» razonable.
Future<bool> showArmarPlanSheet({
  required BuildContext context,
  required WidgetRef ref,
  required MonthPlanView initial,
}) async {
  var view = initial;
  final repo = ref.read(monthPlanRepositoryProvider);

  // Primero copia mes pasado si no hay montos; luego sugerencias.
  final assigned =
      view.envelopes.fold<int>(0, (s, e) => s + e.plannedCents);
  if (assigned <= 0) {
    await repo.copyFromPreviousMonth(current: view.plan, now: DateTime.now());
    view = await repo.loadOrCreate();
  }
  await repo.applyPaydaySuggestions(view);
  view = await repo.loadOrCreate();

  if (!context.mounted) return false;

  final ok = await showAppFormSheet<bool>(
    context: context,
    title: 'Plan de ${view.monthLabel}',
    subtitle: view.plan.incomeReceivedCents > 0
        ? 'Llegó tu sueldo: ${Money.format(view.plan.incomeReceivedCents, 'BOB')}. '
            'Ajusta los sobres.'
        : 'Arma el plan con lo que esperas cobrar.',
    initialChildSize: 0.88,
    maxChildSize: 0.96,
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context, true),
        child: const Text('Listo'),
      ),
    ],
    builder: (ctx, scroll) {
      return _ArmarPlanBody(
        scroll: scroll,
        initial: view,
        onChanged: () {},
      );
    },
  );

  if (ok == true) {
    await PaydaySettings.markArmed(view.plan.month);
    // Al armar, pasa a modo completo.
    await repo.setMode(view.plan.id, 'full');
    ref.invalidate(monthPlanProvider);
    return true;
  }
  return false;
}

class _ArmarPlanBody extends ConsumerStatefulWidget {
  const _ArmarPlanBody({
    required this.scroll,
    required this.initial,
    required this.onChanged,
  });

  final ScrollController scroll;
  final MonthPlanView initial;
  final VoidCallback onChanged;

  @override
  ConsumerState<_ArmarPlanBody> createState() => _ArmarPlanBodyState();
}

class _ArmarPlanBodyState extends ConsumerState<_ArmarPlanBody> {
  late MonthPlanView _view;
  static const step = 1000; // Bs 10

  @override
  void initState() {
    super.initState();
    _view = widget.initial;
  }

  Future<void> _reload() async {
    final v = await ref.read(monthPlanRepositoryProvider).loadOrCreate();
    if (mounted) setState(() => _view = v);
  }

  Future<void> _bump(EnvelopeView e, int delta) async {
    final next = e.plannedCents + delta;
    if (next < 0) return;
    await ref.read(monthPlanRepositoryProvider).setEnvelopePlanned(
          envelopeId: e.row.id,
          plannedCents: next,
          month: _view.plan.month,
        );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final b = _view.breakdown;
    final unassigned = b.unassignedCents;

    return ListView(
      controller: widget.scroll,
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.chipFill,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Por asignar',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: tokens.text,
                  ),
                ),
              ),
              Text(
                Money.format(unassigned < 0 ? 0 : unassigned, 'BOB'),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: unassigned < 0 ? tokens.expense : tokens.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        if (unassigned < 0) ...[
          const SizedBox(height: 8),
          Text(
            'Te pasaste por ${Money.format(-unassigned, 'BOB')}. Baja algún sobre.',
            style: TextStyle(color: tokens.expense, fontWeight: FontWeight.w600),
          ),
        ],
        const SizedBox(height: 14),
        for (final section in [
          ('Fijos', EnvelopeKind.fixed),
          ('Para gastar', EnvelopeKind.variable),
          ('Ahorro y colchón', null),
        ]) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(
              section.$1,
              style: TextStyle(
                color: tokens.mutedText,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          for (final e in _view.envelopes.where((x) {
            if (section.$2 != null) return x.kind == section.$2;
            return x.kind == EnvelopeKind.savings ||
                x.kind == EnvelopeKind.buffer;
          }))
            _AdjustRow(
              name: e.row.name,
              cents: e.plannedCents,
              onMinus: () => _bump(e, -step),
              onPlus: () => _bump(e, step),
            ),
        ],
        const SizedBox(height: 8),
        TextButton(
          onPressed: () async {
            await ref.read(monthPlanRepositoryProvider).copyFromPreviousMonth(
                  current: _view.plan,
                  now: DateTime.now(),
                );
            await _reload();
          },
          child: const Text('Copiar mes pasado'),
        ),
      ],
    );
  }
}

class _AdjustRow extends StatelessWidget {
  const _AdjustRow({
    required this.name,
    required this.cents,
    required this.onMinus,
    required this.onPlus,
  });

  final String name;
  final int cents;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: TextStyle(fontWeight: FontWeight.w700, color: tokens.text),
            ),
          ),
          IconButton(
            onPressed: onMinus,
            icon: const Icon(Icons.remove_circle_outline),
            tooltip: 'Bajar Bs 10',
          ),
          SizedBox(
            width: 96,
            child: Text(
              Money.format(cents, 'BOB'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: tokens.text,
              ),
            ),
          ),
          IconButton(
            onPressed: onPlus,
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'Subir Bs 10',
          ),
        ],
      ),
    );
  }
}
