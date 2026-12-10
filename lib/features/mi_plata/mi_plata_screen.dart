import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../core/money/month_plan_math.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/app_form_sheet.dart';
import '../finanzas/budget_providers.dart';
import '../finanzas/data/budget_purchase_repository.dart';
import '../finanzas/providers.dart';
import 'armar_plan_sheet.dart';
import 'chanchito_piggy.dart';
import 'data/month_plan_repository.dart';
import 'mi_plata_providers.dart';
import 'plan_insights.dart';

/// Hub «Mi plata»: Plan del mes + Ahorros.
class MiPlataScreen extends ConsumerStatefulWidget {
  const MiPlataScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<MiPlataScreen> createState() => _MiPlataScreenState();
}

class _MiPlataScreenState extends ConsumerState<MiPlataScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(
        title: const Text('Mi plata'),
        actions: [
          Consumer(
            builder: (context, ref, _) {
              final view = ref.watch(monthPlanProvider).asData?.value;
              if (view == null) return const SizedBox.shrink();
              final simple = view.isSimple;
              return TextButton(
                onPressed: () async {
                  await ref.read(monthPlanRepositoryProvider).setMode(
                        view.plan.id,
                        simple ? 'full' : 'simple',
                      );
                  ref.invalidate(monthPlanProvider);
                },
                child: Text(simple ? 'Ver completo' : 'Ver solo lo esencial'),
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Plan del mes'),
            Tab(text: 'Ahorros'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _PlanTab(),
          _AhorrosTab(),
        ],
      ),
    );
  }
}

// ─────────────────────────── Plan ───────────────────────────

class _PlanTab extends ConsumerWidget {
  const _PlanTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(monthPlanProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text(loadErrorText)),
      data: (view) => _PlanBody(view: view),
    );
  }
}

class _PlanBody extends ConsumerWidget {
  const _PlanBody({required this.view});

  final MonthPlanView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final b = view.breakdown;
    final reduce = MediaQuery.disableAnimationsOf(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: [
        _HeroSummary(view: view)
            .animate(target: reduce ? 0 : 1)
            .fadeIn(duration: 320.ms)
            .slideY(begin: 0.04, end: 0, duration: 320.ms),
        const SizedBox(height: 14),
        if (view.expectedIncomeCents > 0)
          _HintCard(
            icon: Icons.schedule_rounded,
            text:
                'Esperado: ${Money.format(view.expectedIncomeCents, 'BOB')}. '
                'Se suma al plan cuando llegue.',
          ),
        if (b.unassignedCents > 0) ...[
          if (view.expectedIncomeCents > 0) const SizedBox(height: 10),
          _HintCard(
            icon: Icons.pie_chart_outline_rounded,
            text:
                'Por asignar: ${Money.format(b.unassignedCents, 'BOB')}. '
                'Dale trabajo a esa plata en los sobres.',
          ),
        ],
        if (view.gapCents.abs() >= 100) ...[
          const SizedBox(height: 10),
          _CuadreCard(view: view),
        ],
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          onPressed: () async {
            await showArmarPlanSheet(
              context: context,
              ref: ref,
              initial: view,
            );
            ref.invalidate(monthPlanProvider);
          },
          icon: const Icon(Icons.tune_rounded),
          label: const Text('Armar / ajustar plan'),
        ),
        const SizedBox(height: 18),
        if (view.isSimple) ...[
          _SectionLabel('Fijos del mes'),
          for (final e
              in view.envelopes.where((e) => e.kind == EnvelopeKind.fixed))
            _EnvelopeTile(
              view: e,
              onEdit: () => _editEnvelope(context, ref, view, e),
              onTake: e.over
                  ? () => _takeFromOther(context, ref, view, e)
                  : null,
            ),
          const SizedBox(height: 8),
          Text(
            'Para gastar hoy: ${Money.format(b.perDayCents, 'BOB')}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: tokens.text,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Modo esencial. Toca «Ver completo» arriba para sobres, proyección y cierre.',
            style: TextStyle(color: tokens.mutedText, height: 1.35),
          ),
        ] else ...[
          Row(
            children: [
              Text(
                'Sobres',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                  color: tokens.text,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _copyPrevious(context, ref, view),
                child: const Text('Copiar mes pasado'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (view.envelopes.isEmpty)
            _EmptyPlan(onArm: () => _seedHints(context, ref, view))
          else ...[
            _SectionLabel('Fijos'),
            for (final e
                in view.envelopes.where((e) => e.kind == EnvelopeKind.fixed))
              _EnvelopeTile(
                view: e,
                onEdit: () => _editEnvelope(context, ref, view, e),
                onTake: e.over
                    ? () => _takeFromOther(context, ref, view, e)
                    : null,
              ),
            _SectionLabel('Para gastar'),
            for (final e in view.envelopes
                .where((e) => e.kind == EnvelopeKind.variable))
              _EnvelopeTile(
                view: e,
                onEdit: () => _editEnvelope(context, ref, view, e),
                onTake: e.over
                    ? () => _takeFromOther(context, ref, view, e)
                    : null,
              ),
            _SectionLabel('Ahorro y colchón'),
            for (final e in view.envelopes.where(
              (e) =>
                  e.kind == EnvelopeKind.savings ||
                  e.kind == EnvelopeKind.buffer,
            ))
              _EnvelopeTile(
                view: e,
                onEdit: () => _editEnvelope(context, ref, view, e),
                onTake: e.over
                    ? () => _takeFromOther(context, ref, view, e)
                    : null,
              ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _addEnvelope(context, ref, view),
            icon: const Icon(Icons.add),
            label: const Text('Agregar sobre'),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => _editIncome(context, ref, view),
            child: Text(
              'Cobraste ${Money.format(view.plan.incomeReceivedCents, 'BOB')} · tocar para ajustar',
            ),
          ),
          if (view.hasPlan) PlanInsights(view: view),
        ],
      ],
    );
  }

  Future<void> _copyPrevious(
    BuildContext context,
    WidgetRef ref,
    MonthPlanView view,
  ) async {
    await ref.read(monthPlanRepositoryProvider).copyFromPreviousMonth(
          current: view.plan,
          now: DateTime.now(),
        );
    ref.invalidate(monthPlanProvider);
  }

  Future<void> _seedHints(
    BuildContext context,
    WidgetRef ref,
    MonthPlanView view,
  ) async {
    // Si quedó vacío (sin presupuestos ni recurrentes), ofrece sobres típicos.
    final repo = ref.read(monthPlanRepositoryProvider);
    const defaults = [
      (EnvelopeKind.fixed, 'Alquiler', 0),
      (EnvelopeKind.fixed, 'Servicios', 0),
      (EnvelopeKind.variable, 'Comida', 0),
      (EnvelopeKind.variable, 'Pasajes', 0),
      (EnvelopeKind.variable, 'Combustible', 0),
      (EnvelopeKind.savings, 'Chanchito', 0),
      (EnvelopeKind.buffer, 'Colchón', 0),
    ];
    for (final d in defaults) {
      await repo.addEnvelope(
        planId: view.plan.id,
        kind: d.$1,
        name: d.$2,
        plannedCents: d.$3,
      );
    }
    ref.invalidate(monthPlanProvider);
  }

  Future<void> _editIncome(
    BuildContext context,
    WidgetRef ref,
    MonthPlanView view,
  ) async {
    final c = TextEditingController(
      text: (view.plan.incomeReceivedCents / 100)
          .toStringAsFixed(2)
          .replaceAll('.', ','),
    );
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Lo que cobraste',
      subtitle: 'Solo cuenta lo ya recibido este mes (en Bs).',
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Guardar'),
        ),
      ],
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        children: [
          AmountField(controller: c, label: 'Ingresos del mes'),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final cents = Money.parse(c.text);
      await ref
          .read(monthPlanRepositoryProvider)
          .setIncomeReceived(view.plan.id, cents);
      ref.invalidate(monthPlanProvider);
    } catch (_) {}
  }

  Future<void> _editEnvelope(
    BuildContext context,
    WidgetRef ref,
    MonthPlanView plan,
    EnvelopeView env,
  ) async {
    final c = TextEditingController(
      text: (env.plannedCents / 100).toStringAsFixed(2).replaceAll('.', ','),
    );
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: env.row.name,
      subtitle: 'Monto asignado este mes (no mueve tu dinero).',
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Guardar'),
        ),
      ],
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        children: [
          AmountField(controller: c, label: 'Asignado'),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final cents = Money.parse(c.text);
      await ref.read(monthPlanRepositoryProvider).setEnvelopePlanned(
            envelopeId: env.row.id,
            plannedCents: cents,
            month: plan.plan.month,
          );
      ref.invalidate(monthPlanProvider);
      ref.invalidate(currentMonthBudgetsProvider);
    } catch (_) {}
  }

  Future<void> _addEnvelope(
    BuildContext context,
    WidgetRef ref,
    MonthPlanView plan,
  ) async {
    final name = TextEditingController();
    final amount = TextEditingController();
    var kind = EnvelopeKind.variable;
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Nuevo sobre',
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Agregar'),
        ),
      ],
      builder: (ctx, scroll) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<EnvelopeKind>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Tipo'),
                  items: const [
                    DropdownMenuItem(
                      value: EnvelopeKind.fixed,
                      child: Text('Fijo (alquiler, servicios)'),
                    ),
                    DropdownMenuItem(
                      value: EnvelopeKind.variable,
                      child: Text('Para gastar (comida, pasajes…)'),
                    ),
                    DropdownMenuItem(
                      value: EnvelopeKind.savings,
                      child: Text('Ahorro'),
                    ),
                    DropdownMenuItem(
                      value: EnvelopeKind.buffer,
                      child: Text('Colchón'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => kind = v);
                  },
                ),
                const SizedBox(height: 12),
                AmountField(controller: amount, label: 'Monto del mes'),
              ],
            );
          },
        );
      },
    );
    if (ok != true || !context.mounted) return;
    final n = name.text.trim();
    if (n.isEmpty) return;
    try {
      final cents = Money.parse(amount.text);
      await ref.read(monthPlanRepositoryProvider).addEnvelope(
            planId: plan.plan.id,
            kind: kind,
            name: n,
            plannedCents: cents,
          );
      ref.invalidate(monthPlanProvider);
    } catch (_) {}
  }

  Future<void> _takeFromOther(
    BuildContext context,
    WidgetRef ref,
    MonthPlanView plan,
    EnvelopeView over,
  ) async {
    final donors = plan.envelopes
        .where((e) => e.row.id != over.row.id && e.remainingCents > 0)
        .toList();
    if (donors.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay otro sobre con sobrante. Baja un monto o suma ingreso.'),
        ),
      );
      return;
    }
    var fromId = donors.first.row.id;
    final need = over.overByCents;
    final amount = TextEditingController(
      text: (need / 100).toStringAsFixed(2).replaceAll('.', ','),
    );
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Tomar de otro sobre',
      subtitle:
          'Pasaste por ${Money.format(need, 'BOB')} en ${over.row.name}.',
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Mover'),
        ),
      ],
      builder: (ctx, scroll) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
              children: [
                DropdownButtonFormField<int>(
                  initialValue: fromId,
                  decoration: const InputDecoration(labelText: 'Desde'),
                  items: [
                    for (final d in donors)
                      DropdownMenuItem(
                        value: d.row.id,
                        child: Text(
                          '${d.row.name} (queda ${Money.format(d.remainingCents, 'BOB')})',
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => fromId = v);
                  },
                ),
                const SizedBox(height: 12),
                AmountField(controller: amount, label: 'Cuánto mover'),
              ],
            );
          },
        );
      },
    );
    if (ok != true || !context.mounted) return;
    try {
      final cents = Money.parse(amount.text);
      await ref.read(monthPlanRepositoryProvider).takeFromOther(
            fromEnvelopeId: fromId,
            toEnvelopeId: over.row.id,
            cents: cents,
            month: plan.plan.month,
          );
      ref.invalidate(monthPlanProvider);
      ref.invalidate(currentMonthBudgetsProvider);
    } catch (_) {}
  }
}

class _HeroSummary extends StatelessWidget {
  const _HeroSummary({required this.view});

  final MonthPlanView view;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final b = view.breakdown;
    final income = b.incomeReceivedCents;
    final committedShare =
        income <= 0 ? 0.0 : (b.committedCents / income).clamp(0.0, 1.0);
    final spendShare =
        income <= 0 ? 0.0 : (b.toSpendCents / income).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: tokens.heroGradient,
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: tokens.heroGradient.first.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tokens.onAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.account_balance_wallet_rounded,
                  color: tokens.onAccent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Plan · ${view.monthLabel}',
                      style: TextStyle(
                        color: tokens.onAccent.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'Tu sueldo, repartido',
                      style: TextStyle(
                        color: tokens.onAccent.withValues(alpha: 0.7),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Cobraste',
            style: TextStyle(
              color: tokens.onAccent.withValues(alpha: 0.75),
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            Money.format(income, 'BOB'),
            style: TextStyle(
              color: tokens.onAccent,
              fontWeight: FontWeight.w800,
              fontSize: 28,
              height: 1.1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (income > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    Expanded(
                      flex: (committedShare * 1000).round().clamp(1, 1000),
                      child: ColoredBox(
                        color: tokens.onAccent.withValues(alpha: 0.55),
                      ),
                    ),
                    Expanded(
                      flex: (spendShare * 1000).round().clamp(1, 1000),
                      child: ColoredBox(
                        color: tokens.onAccent.withValues(alpha: 0.9),
                      ),
                    ),
                    Expanded(
                      flex: ((1 - committedShare - spendShare) * 1000)
                          .round()
                          .clamp(1, 1000),
                      child: ColoredBox(
                        color: tokens.onAccent.withValues(alpha: 0.22),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _HeroStat(
                  label: 'Comprometido',
                  value: Money.format(b.committedCents, 'BOB'),
                ),
              ),
              Expanded(
                child: _HeroStat(
                  label: 'Para gastar',
                  value: Money.format(b.toSpendCents, 'BOB'),
                  emphasize: true,
                ),
              ),
              Expanded(
                child: _HeroStat(
                  label: 'Por asignar',
                  value: Money.format(
                    b.unassignedCents < 0 ? 0 : b.unassignedCents,
                    'BOB',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: tokens.onAccent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.today_rounded,
                  size: 18,
                  color: tokens.onAccent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    b.daysLeft <= 0
                        ? 'Sin días restantes este mes'
                        : 'Hoy puedes gastar ${Money.format(b.perDayCents, 'BOB')} '
                            '· quedan ${b.daysLeft} días',
                    style: TextStyle(
                      color: tokens.onAccent,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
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

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final on = context.tokens.onAccent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: on.withValues(alpha: 0.75),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: on,
            fontWeight: emphasize ? FontWeight.w800 : FontWeight.w700,
            fontSize: emphasize ? 15 : 13,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: tokens.accent, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: tokens.text,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CuadreCard extends ConsumerWidget {
  const _CuadreCard({required this.view});
  final MonthPlanView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final gap = view.gapCents;
    final text = gap > 0
        ? 'Hay ${Money.format(gap, 'BOB')} que el plan no explica. '
            'Puede ser un gasto sin anotar.'
        : 'El plan supera tu saldo líquido por '
            '${Money.format(-gap, 'BOB')}.';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.warningSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.warning.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.balance_rounded, color: tokens.warning, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: () => context.push('/movimientos/nuevo?kind=expense'),
                child: const Text('Registrar un gasto'),
              ),
              OutlinedButton(
                onPressed: () async {
                  // Ajusta el ingreso del plan al líquido explicable.
                  final explained = view.breakdown.toSpendCents +
                      view.breakdown.committedCents +
                      (view.breakdown.unassignedCents < 0
                          ? 0
                          : view.breakdown.unassignedCents);
                  final targetIncome = view.plan.incomeReceivedCents +
                      (view.liquidBalanceCents - explained);
                  if (targetIncome < 0) return;
                  await ref
                      .read(monthPlanRepositoryProvider)
                      .setIncomeReceived(view.plan.id, targetIncome);
                  ref.invalidate(monthPlanProvider);
                },
                child: const Text('Ajustar el saldo'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          color: context.tokens.mutedText,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }
}

class _EnvelopeTile extends StatelessWidget {
  const _EnvelopeTile({
    required this.view,
    required this.onEdit,
    this.onTake,
  });

  final EnvelopeView view;
  final VoidCallback onEdit;
  final VoidCallback? onTake;

  IconData get _icon => switch (view.kind) {
        EnvelopeKind.fixed => Icons.home_work_outlined,
        EnvelopeKind.variable => Icons.shopping_bag_outlined,
        EnvelopeKind.savings => Icons.savings_outlined,
        EnvelopeKind.buffer => Icons.shield_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final rem = view.remainingCents;
    final bar = view.ratio.clamp(0.0, 1.0);
    final over = view.over;
    final tint = over
        ? tokens.expense
        : switch (view.kind) {
            EnvelopeKind.fixed => tokens.accent,
            EnvelopeKind.variable => tokens.income,
            EnvelopeKind.savings => tokens.warning,
            EnvelopeKind.buffer => tokens.accent,
          };

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: tokens.cardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: over
                ? tokens.expense.withValues(alpha: 0.35)
                : tokens.cardBorder,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(_icon, color: tint, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        view.row.name,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: tokens.text,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Text(
                      Money.format(view.plannedCents, 'BOB'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: tokens.text,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: bar,
                    minHeight: 8,
                    backgroundColor: tokens.chipFill,
                    color: over ? tokens.expense : tint,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  over
                      ? 'Pasaste por ${Money.format(view.overByCents, 'BOB')}'
                      : 'Gastado ${Money.format(view.spentCents, 'BOB')} · '
                          'queda ${Money.format(rem, 'BOB')}',
                  style: TextStyle(
                    color: over ? tokens.expense : tokens.mutedText,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (onTake != null) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: onTake,
                    child: const Text('Tomar de otro sobre'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyPlan extends StatelessWidget {
  const _EmptyPlan({required this.onArm});
  final VoidCallback onArm;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Column(
        children: [
          Icon(Icons.pie_chart_outline_rounded,
              size: 48, color: tokens.accent),
          const SizedBox(height: 12),
          Text(
            'Arma el plan del mes',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              color: tokens.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Cuando cobras, reparte: fijos (alquiler, servicios), '
            'para gastar (comida, pasajes) y ahorro. '
            'Así sabes cuánto te queda hoy.',
            textAlign: TextAlign.center,
            style: TextStyle(color: tokens.mutedText, height: 1.4),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onArm,
            child: const Text('Empezar con sobres típicos'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Ahorros ───────────────────────────

class _AhorrosTab extends ConsumerWidget {
  const _AhorrosTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final piggies = ref.watch(piggyPocketsProvider);
    final deposits = ref.watch(termDepositsProvider);
    final cushion = ref.watch(cushionProvider);
    final tokens = context.tokens;
    final reduce = MediaQuery.disableAnimationsOf(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 120),
      children: [
        _AhorrosHero()
            .animate(target: reduce ? 0 : 1)
            .fadeIn(duration: 280.ms)
            .slideY(begin: 0.04, end: 0),
        const SizedBox(height: 14),
        cushion.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (c) {
            if (c.avgSpendCents <= 0 && c.savingsCents <= 0) {
              return const SizedBox.shrink();
            }
            final months = c.months.isFinite ? c.months : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _HintCard(
                icon: Icons.shield_moon_outlined,
                text:
                    'Tu colchón (chanchitos apartados) cubre '
                    '${Money.formatDecimal(months, digits: 1)} meses de gastos.',
              ),
            );
          },
        ),
        Text(
          'Tus chanchitos',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: tokens.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Alcancías por meta. Depositar anota lo que le metes; '
          'Apartar no mueve cuentas, solo baja lo que puedes gastar.',
          style: TextStyle(color: tokens.mutedText, fontSize: 13, height: 1.35),
        ),
        const SizedBox(height: 12),
        piggies.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Text(loadErrorText),
          data: (list) {
            if (list.isEmpty) {
              return _AhorroEmpty(
                title: 'Sin chanchitos todavía',
                body:
                    'Crea una alcancía (viaje, emergencia, moto) y anota cada depósito.',
                action: 'Nuevo chanchito',
                onTap: () => _newChanchito(context, ref),
              );
            }
            return Column(
              children: [
                for (var i = 0; i < list.length; i++)
                  _ChanchitoCard(
                    view: list[i],
                    onDeposit: () => _depositChanchito(context, ref, list[i]),
                    onWithdraw: () => _withdrawChanchito(context, ref, list[i]),
                    onToggleApartar: list[i].purchase.currency == 'BOB'
                        ? (on) => ref
                            .read(budgetPurchaseRepositoryProvider)
                            .setReserved(list[i].purchase.id, on)
                        : null,
                  )
                      .animate(target: reduce ? 0 : 1)
                      .fadeIn(delay: (60 * i).ms, duration: 280.ms)
                      .slideY(begin: 0.05, end: 0),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _newChanchito(context, ref),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Nuevo chanchito'),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                'Plazos fijos',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: tokens.text,
                ),
              ),
            ),
            TextButton(
              onPressed: () => _newTermDeposit(context, ref),
              child: const Text('Agregar DPF'),
            ),
          ],
        ),
        Text(
          'Opcional. Si tienes un plazo fijo del banco, anótalo aquí.',
          style: TextStyle(color: tokens.mutedText, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        deposits.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (list) {
            if (list.isEmpty) {
              return Text(
                'Ningún plazo fijo anotado.',
                style: TextStyle(color: tokens.mutedText),
              );
            }
            return Column(
              children: [
                for (final t in list)
                  _TermCard(
                    deposit: t,
                    onRenew: () async {
                      await ref
                          .read(monthPlanRepositoryProvider)
                          .renewTermDeposit(t.id);
                      ref.invalidate(termDepositsProvider);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Plazo renovado desde hoy.'),
                          ),
                        );
                      }
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _newChanchito(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final target = TextEditingController();
    var currency = 'BOB';
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Nuevo chanchito',
      subtitle: 'Alcancía para anotar lo que le metes. El objetivo es opcional.',
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Crear'),
        ),
      ],
      builder: (ctx, scroll) => StatefulBuilder(
        builder: (ctx, setLocal) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                hintText: 'Ej. Emergencia, viaje',
              ),
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'BOB', label: Text('Bs')),
                ButtonSegment(value: 'USD', label: Text('USD')),
              ],
              selected: {currency},
              onSelectionChanged: (s) => setLocal(() => currency = s.first),
            ),
            const SizedBox(height: 12),
            AmountField(
              controller: target,
              label: 'Objetivo (opcional)',
              currencyHint: currency == 'USD' ? 'USD' : 'Bs',
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final n = name.text.trim();
    if (n.isEmpty) return;
    try {
      var targetCents = 0;
      if (target.text.trim().isNotEmpty) {
        targetCents = Money.parse(target.text);
      }
      await ref.read(budgetPurchaseRepositoryProvider).createPiggy(
            name: n,
            currency: currency,
            targetCents: targetCents,
          );
      ref.invalidate(piggyPocketsProvider);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Revisa los datos')),
        );
      }
    }
  }

  Future<void> _depositChanchito(
    BuildContext context,
    WidgetRef ref,
    PurchaseView view,
  ) async {
    final amount = TextEditingController();
    final accounts = await ref.read(accountsProvider.future);
    final filtered = accounts
        .where((b) =>
            !b.account.archived &&
            b.account.currency == view.purchase.currency)
        .toList();
    int? accountId = filtered.isEmpty ? null : filtered.first.account.id;
    var touchAccount = false;
    if (!context.mounted) return;

    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Depositar en ${view.purchase.name}',
      subtitle:
          'Solo anotar en la alcancía no mueve cuentas. '
          'Si descontas de una cuenta, sí se registra el gasto.',
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Depositar'),
        ),
      ],
      builder: (ctx, scroll) => StatefulBuilder(
        builder: (ctx, setLocal) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
          children: [
            AmountField(
              controller: amount,
              label: 'Cuánto le metes',
              currencyHint: view.purchase.currency == 'USD' ? 'USD' : 'Bs',
            ),
            if (filtered.isNotEmpty) ...[
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: touchAccount,
                onChanged: (v) => setLocal(() => touchAccount = v),
                title: const Text('Descontar de una cuenta'),
                subtitle: const Text(
                  'Si no, solo anotas en la alcancía (no mueve tu dinero).',
                ),
              ),
              if (touchAccount)
                DropdownButtonFormField<int>(
                  // ignore: deprecated_member_use
                  value: accountId,
                  decoration: const InputDecoration(labelText: 'Cuenta'),
                  items: [
                    for (final b in filtered)
                      DropdownMenuItem(
                        value: b.account.id,
                        child: Text(b.account.name),
                      ),
                  ],
                  onChanged: (v) => setLocal(() => accountId = v),
                ),
            ],
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final cents = Money.parse(amount.text);
      if (cents <= 0) return;
      await ref.read(budgetPurchaseRepositoryProvider).addSavings(
            purchaseId: view.purchase.id,
            amount: cents,
            accountId: touchAccount ? accountId : null,
          );
      if (!context.mounted) return;
      await HapticFeedback.lightImpact();
      if (!context.mounted) return;
      final next = view.purchase.savedSoFar + cents;
      final progress = _piggyProgress(next, view.purchase.targetPrice);
      await showChanchitoCelebration(
        context,
        name: view.purchase.name,
        progress: progress,
        amountLabel: Money.format(cents, view.purchase.currency),
      );
      ref.invalidate(piggyPocketsProvider);
      ref.invalidate(cushionProvider);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Monto inválido')),
        );
      }
    }
  }

  Future<void> _withdrawChanchito(
    BuildContext context,
    WidgetRef ref,
    PurchaseView view,
  ) async {
    if (view.purchase.savedSoFar <= 0) return;
    final amount = TextEditingController();
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Sacar de ${view.purchase.name}',
      subtitle: 'Sin sermón. Queda anotado en el historial de la alcancía.',
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Sacar'),
        ),
      ],
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        children: [
          Text(
            'Hay ${Money.format(view.purchase.savedSoFar, view.purchase.currency)}',
            style: TextStyle(color: context.tokens.mutedText),
          ),
          const SizedBox(height: 12),
          AmountField(
            controller: amount,
            label: 'Monto a sacar',
            currencyHint: view.purchase.currency == 'USD' ? 'USD' : 'Bs',
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final cents = Money.parse(amount.text);
      if (cents <= 0) return;
      await ref.read(budgetPurchaseRepositoryProvider).withdrawPiggy(
            purchaseId: view.purchase.id,
            amount: cents,
          );
      ref.invalidate(piggyPocketsProvider);
      ref.invalidate(cushionProvider);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo sacar ese monto')),
        );
      }
    }
  }

  static double _piggyProgress(int saved, int target) {
    if (target > 0) return (saved / target).clamp(0.0, 1.0);
    if (saved <= 0) return 0;
    return 0.55;
  }

  Future<void> _newTermDeposit(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController(text: 'Plazo fijo');
    final capital = TextEditingController();
    final rate = TextEditingController(text: '2,00');
    final days = TextEditingController(text: '180');
    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Nuevo plazo fijo',
      subtitle: 'La tasa la pones tú; Bitácora no trae tasas de internet.',
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Guardar'),
        ),
      ],
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Nombre'),
          ),
          const SizedBox(height: 12),
          AmountField(controller: capital, label: 'Capital'),
          const SizedBox(height: 12),
          TextField(
            controller: rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Tasa anual %',
              hintText: '2,00',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: days,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Plazo en días'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final cap = Money.parse(capital.text);
      final rateE2 = Money.parse(rate.text); // "2,00" → 200 centavos de %
      final rateBps = rateE2; // 2,00 % → 200 bps si parseamos como dinero*1
      // Money.parse("2,00") = 200 centavos = 2.00 → usamos eso como bps*1? 
      // 2% = 200 bps. Money.parse("2,00") = 200. Perfect.
      final d = int.parse(days.text.trim());
      await ref.read(monthPlanRepositoryProvider).addTermDeposit(
            name: name.text.trim().isEmpty ? 'Plazo fijo' : name.text.trim(),
            capitalCents: cap,
            rateBps: rateBps,
            days: d,
            startDate: DateTime.now(),
          );
      ref.invalidate(termDepositsProvider);
    } catch (_) {}
  }
}

class _AhorrosHero extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tokens.income.withValues(alpha: 0.16),
            tokens.warning.withValues(alpha: 0.12),
            tokens.cardSurface,
          ],
        ),
        border: Border.all(color: tokens.income.withValues(alpha: 0.22)),
        boxShadow: tokens.cardShadows,
      ),
      child: Row(
        children: [
          const ChanchitoPiggy(progress: 0.55, size: 72),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ahorros con chanchito',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    color: tokens.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Cada chanchito es una meta. Mete monedas, míralo llenarse '
                  'y aparta sin tocar tus cuentas.',
                  style: TextStyle(
                    color: tokens.mutedText,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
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

class _AhorroEmpty extends StatelessWidget {
  const _AhorroEmpty({
    required this.title,
    required this.body,
    required this.action,
    required this.onTap,
  });

  final String title;
  final String body;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(fontWeight: FontWeight.w800, color: tokens.text)),
          const SizedBox(height: 6),
          Text(body, style: TextStyle(color: tokens.mutedText, height: 1.35)),
          const SizedBox(height: 10),
          TextButton(onPressed: onTap, child: Text(action)),
        ],
      ),
    );
  }
}

class _ChanchitoCard extends StatelessWidget {
  const _ChanchitoCard({
    required this.view,
    required this.onDeposit,
    required this.onWithdraw,
    this.onToggleApartar,
  });

  final PurchaseView view;
  final VoidCallback onDeposit;
  final VoidCallback onWithdraw;
  final ValueChanged<bool>? onToggleApartar;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final p = view.purchase;
    final ratio = _AhorrosTab._piggyProgress(p.savedSoFar, p.targetPrice);
    final amountLine = p.targetPrice > 0
        ? '${Money.format(p.savedSoFar, p.currency)} / '
            '${Money.format(p.targetPrice, p.currency)}'
        : Money.format(p.savedSoFar, p.currency);
    final pct = p.targetPrice > 0 ? (ratio * 100).round() : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: tokens.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: tokens.income.withValues(alpha: 0.2)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tokens.income.withValues(alpha: 0.08),
                tokens.cardSurface,
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ChanchitoPiggy(progress: ratio, size: 76),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                              color: tokens.text,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            amountLine,
                            style: TextStyle(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: tokens.income,
                            ),
                          ),
                          if (pct != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              '$pct % de la meta',
                              style: TextStyle(
                                color: tokens.mutedText,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                          if (view.phrase != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              view.phrase!,
                              style: TextStyle(
                                color: tokens.mutedText,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (onToggleApartar != null)
                  SwitchListTile.adaptive(
                    key: const ValueKey('piggy-reserve'),
                    contentPadding: EdgeInsets.zero,
                    value: p.reserved,
                    onChanged: onToggleApartar,
                    title: const Text('Apartar'),
                    subtitle: Text(
                      p.reserved && view.reservedCents > 0
                          ? 'Apartado: ${Money.format(view.reservedCents, p.currency)}. '
                              'No mueve cuentas: solo baja lo que puedes gastar.'
                          : 'No mueve cuentas: solo baja lo que puedes gastar.',
                      style: TextStyle(
                        color: tokens.mutedText,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: onDeposit,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Depositar'),
                      ),
                    ),
                    if (p.savedSoFar > 0) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onWithdraw,
                          child: const Text('Sacar'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TermCard extends StatelessWidget {
  const _TermCard({required this.deposit, required this.onRenew});
  final TermDeposit deposit;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final interest = termDepositInterestCents(
      capitalCents: deposit.capitalCents,
      rateBps: deposit.rateBps,
      days: deposit.days,
    );
    final end =
        deposit.startDate.toLocal().add(Duration(days: deposit.days));
    final endLabel =
        '${end.day.toString().padLeft(2, '0')}/${end.month.toString().padLeft(2, '0')}/${end.year}';
    final total = deposit.capitalCents + interest;
    final today = DateTime.now();
    final matured = !end.isAfter(DateTime(today.year, today.month, today.day));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: tokens.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tokens.cardBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.event_available_rounded, color: tokens.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      deposit.name,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: tokens.text,
                      ),
                    ),
                  ),
                  Text(
                    Money.format(deposit.capitalCents, deposit.currency),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: tokens.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                matured
                    ? 'Venció el $endLabel · recibirás ≈ ${Money.format(total, deposit.currency)}'
                    : 'Vence el $endLabel · recibirás ≈ ${Money.format(total, deposit.currency)}',
                style: TextStyle(color: tokens.mutedText, height: 1.35),
              ),
              if (matured)
                TextButton(
                  onPressed: onRenew,
                  child: const Text('Renovar'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
