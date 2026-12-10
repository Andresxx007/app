import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/friendly_empty.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../../shared/widgets/surface_card.dart';
import '../compartir/collection_sheet.dart';
import '../finanzas/recurrentes/recurring_labels.dart';
import '../finanzas/recurrentes/recurring_respond_sheet.dart';
import '../mi_plata/payday_banner.dart';
import 'hoy_banners.dart';
import 'hoy_providers.dart';
import 'hoy_repository.dart';

String hoyHeader(DateTime day) =>
    'Hoy · ${DateFormat("EEEE d 'de' MMMM", 'es_BO').format(day).toLowerCase()}';

class HoyScreen extends ConsumerWidget {
  const HoyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hoy = ref.watch(hoyProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Hoy')),
      body: hoy.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No se pudo armar «Hoy». Cierra y vuelve a abrir la app.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (d) => _HoyBody(data: d),
      ),
    );
  }
}

class _HoyBody extends ConsumerWidget {
  const _HoyBody({required this.data});
  final HoyData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, safeBottom(context) + 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Text(
            hoyHeader(data.today),
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const NotificationsOffStrip(),
        const PaydayBanner(),
        const AprietoBanner(),
        const CloseDayAskCard(),
        const FiadosPorCerrarBanner(),
        const VenceEstaSemanaBanner(),
        if (data.isEmpty)
          const FriendlyEmpty(
            title: 'Día tranquilo',
            message: 'No tienes nada pendiente para hoy. '
                'Cuando haya agenda o pagos, aparecen acá.',
            asset: 'assets/illustrations/empty_hoy.jpg',
            icon: Icons.wb_sunny_outlined,
          ),
        if (data.agenda.isNotEmpty)
          FadeSlideIn(
            index: 0,
            child: HoySection(
              title: 'Agenda',
              children: [
                for (final e in data.agenda)
                  _Row(
                    icon: e.type == 'task'
                        ? Icons.check_circle_outline_rounded
                        : Icons.event_rounded,
                    title: e.title,
                    subtitle: e.allDay
                        ? 'Todo el día'
                        : DateFormat.Hm('es_BO').format(e.start.toLocal()),
                    onTap: () => context.push('/agenda/${e.id}'),
                  ),
              ],
            ),
          ),
        if (data.dues.isNotEmpty)
          FadeSlideIn(
            index: 1,
            child: HoySection(
              title: 'Dinero que vence',
              children: [
                for (final d in data.dues)
                  HoyDueRow(due: d, today: data.today),
              ],
            ),
          ),
        if (data.budget != null)
          FadeSlideIn(
            index: 2,
            child: _BudgetSection(budget: data.budget!, day: data.today),
          ),
        if (data.phrases.isNotEmpty)
          FadeSlideIn(
            index: 3,
            child: HoySection(
              title: 'En palabras',
              children: [
                for (final p in data.phrases)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(p, style: theme.textTheme.bodyLarge),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class HoySection extends StatelessWidget {
  const HoySection({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        decoration: BoxDecoration(
          color: tokens.cardSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: tokens.cardBorder),
          boxShadow: tokens.cardShadows,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
    this.warn = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Icon(icon, color: warn ? tokens.warning : tokens.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: warn ? FontWeight.w700 : FontWeight.w500,
                        color: warn ? tokens.warning : tokens.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class HoyDueRow extends ConsumerWidget {
  const HoyDueRow({super.key, required this.due, required this.today});
  final HoyDue due;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amount = Money.format(due.cents, due.currency);
    final when = recurringDueLabel(due.date, today);
    final overdue = due.overdue;

    switch (due.kind) {
      case HoyDueKind.loanLent:
        return _Row(
          icon: Icons.south_west_rounded,
          title: '${due.title} te debe $amount',
          subtitle: when,
          warn: overdue,
          onTap: () => context.push('/prestamos/${due.refId}'),
          trailing: overdue
              ? OutlinedButton(
                  key: const ValueKey('hoy-recordar'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () => remindLoanById(context, ref, due.refId),
                  child: const Text('Recordar'),
                )
              : null,
        );
      case HoyDueKind.loanBorrowed:
        return _Row(
          icon: Icons.north_east_rounded,
          title: 'Debes $amount a ${due.title}',
          subtitle: when,
          warn: overdue,
          onTap: () => context.push('/prestamos/${due.refId}'),
        );
      case HoyDueKind.recurringExpense:
      case HoyDueKind.recurringIncome:
        final income = due.kind == HoyDueKind.recurringIncome;
        final pending = due.date.compareTo(today) <= 0;
        return _Row(
          icon: Icons.event_repeat_rounded,
          title: '${due.title} · $amount',
          subtitle: when,
          warn: overdue,
          onTap: pending
              ? () => showRecurringRespondSheet(context, ref, ruleId: due.refId)
              : () => context.push('/recurrentes/${due.refId}'),
          trailing: pending
              ? FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  onPressed: () =>
                      showRecurringRespondSheet(context, ref, ruleId: due.refId),
                  child: Text(income ? 'Ya cobré' : 'Ya pagué'),
                )
              : null,
        );
    }
  }
}

class _BudgetSection extends StatelessWidget {
  const _BudgetSection({required this.budget, required this.day});
  final HoyBudget budget;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final month = DateFormat('MMMM', 'es_BO').format(day).toLowerCase();
    final theme = Theme.of(context);
    return HoySection(
      title: 'Presupuesto de $month',
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: budget.ratio,
            minHeight: 10,
            backgroundColor: tokens.chipFill,
            color: budget.over ? tokens.expense : tokens.accent,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Gastaste ${Money.format(budget.spentCents, 'BOB')} de '
          '${Money.format(budget.limitCents, 'BOB')}',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Hoy puedes gastar ${Money.format(budget.allowanceCents, 'BOB')}',
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (budget.reservedCents > 0) ...[
          const SizedBox(height: 4),
          Text(
            'Ya se restó lo apartado para tus metas: '
            '${Money.format(budget.reservedCents, 'BOB')}. '
            'Apartar no mueve tu dinero.',
            key: const ValueKey('hoy-reserved'),
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.mutedText),
          ),
        ],
        const SizedBox(height: 6),
        Text(
          'No incluye gastos de categorías sin presupuesto.',
          style: theme.textTheme.bodySmall?.copyWith(color: tokens.mutedText),
        ),
      ],
    );
  }
}
