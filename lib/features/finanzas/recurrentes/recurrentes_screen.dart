import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/db/database.dart';
import '../../../core/money/money.dart';
import '../../../shared/widgets/safe_bottom.dart';
import '../data/finance_repository.dart';
import '../data/recurring_repository.dart';
import '../providers.dart';
import 'recurring_labels.dart';
import 'recurring_providers.dart';
import 'recurring_respond_sheet.dart';

class RecurrentesScreen extends ConsumerWidget {
  const RecurrentesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(recurringRulesProvider);
    final accounts = ref.watch(accountsProvider);
    final currencyOf = {
      for (final b in accounts.asData?.value ?? <AccountBalance>[])
        b.account.id: b.account.currency,
    };
    final today = DateTime.now();

    return Scaffold(
      appBar: AppBar(title: const Text('Pagos recurrentes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/recurrentes/nuevo'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo'),
      ),
      body: rules.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(
          child: Text('No se pudieron cargar los pagos recurrentes.'),
        ),
        data: (list) {
          if (list.isEmpty) return const _Empty();
          final pending =
              list.where((r) => recurringIsPending(r, today)).toList();
          final active = list
              .where((r) => r.active && !recurringIsPending(r, today))
              .toList();
          final inactive = list.where((r) => !r.active).toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, safeBottom(context) + 96),
            children: [
              if (pending.isNotEmpty) ...[
                const _Header('Esperan tu respuesta'),
                for (final r in pending)
                  _RuleTile(
                    rule: r,
                    currency: currencyOf[r.accountId] ?? 'BOB',
                    today: today,
                    pending: true,
                  ),
              ],
              if (active.isNotEmpty) ...[
                const _Header('Activos'),
                for (final r in active)
                  _RuleTile(
                    rule: r,
                    currency: currencyOf[r.accountId] ?? 'BOB',
                    today: today,
                  ),
              ],
              if (inactive.isNotEmpty) ...[
                const _Header('Pausados o terminados'),
                for (final r in inactive)
                  _RuleTile(
                    rule: r,
                    currency: currencyOf[r.accountId] ?? 'BOB',
                    today: today,
                  ),
              ],
              const SizedBox(height: 8),
              Text(
                'Nada se registra solo: cuando llega la fecha, tú decides.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.event_repeat_rounded, size: 48, color: tokens.accent),
            const SizedBox(height: 12),
            Text(
              'Aún no tienes pagos recurrentes',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Agrega el alquiler, el sueldo o el internet. Cuando llegue la '
              'fecha, Bitácora te pregunta si ya lo pagaste o cobraste. No '
              'registra nada por su cuenta.',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => context.push('/recurrentes/nuevo'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Agregar el primero'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(
          text,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
      );
}

enum _Menu { edit, pause, resume, end, delete }

class _RuleTile extends ConsumerWidget {
  const _RuleTile({
    required this.rule,
    required this.currency,
    required this.today,
    this.pending = false,
  });

  final RecurringRule rule;
  final String currency;
  final DateTime today;
  final bool pending;

  Future<void> _onMenu(BuildContext context, WidgetRef ref, _Menu m) async {
    final repo = ref.read(recurringRepositoryProvider);
    switch (m) {
      case _Menu.edit:
        context.push('/recurrentes/${rule.id}');
      case _Menu.pause:
        await repo.setActive(rule.id, false);
      case _Menu.resume:
        await repo.setActive(rule.id, true);
      case _Menu.end:
        final ok = await _confirm(
          context,
          title: '¿Terminar «${rule.title}»?',
          body: 'No volverá a vencer. Los movimientos ya registrados se '
              'quedan como están.',
          action: 'Terminar',
        );
        if (ok) await repo.end(rule.id, DateTime.now());
      case _Menu.delete:
        final ok = await _confirm(
          context,
          title: '¿Eliminar «${rule.title}»?',
          body: 'Se borra la regla. Los movimientos ya registrados se '
              'quedan como están.',
          action: 'Eliminar',
        );
        if (ok) await repo.delete(rule.id);
    }
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String action,
  }) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final income = rule.kind == 'income';
    final amountText = Money.formatSigned(rule.amount, currency, income: income);
    final dueText = rule.active
        ? recurringDueLabel(rule.nextDue, today)
        : (rule.endDate != null ? 'Terminado' : 'En pausa');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: pending ? tokens.warning : tokens.cardBorder,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push('/recurrentes/${rule.id}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      income
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded,
                      color: income ? tokens.income : tokens.expense,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rule.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            recurringScheduleLabel(rule),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            dueText,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: pending ? tokens.warning : tokens.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      amountText,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: income ? tokens.income : tokens.expense,
                      ).tabular,
                    ),
                    PopupMenuButton<_Menu>(
                      tooltip: 'Más opciones',
                      onSelected: (m) => _onMenu(context, ref, m),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: _Menu.edit,
                          child: Text('Editar'),
                        ),
                        if (rule.active)
                          const PopupMenuItem(
                            value: _Menu.pause,
                            child: Text('Pausar'),
                          )
                        else
                          const PopupMenuItem(
                            value: _Menu.resume,
                            child: Text('Reanudar'),
                          ),
                        if (rule.active)
                          const PopupMenuItem(
                            value: _Menu.end,
                            child: Text('Terminar'),
                          ),
                        const PopupMenuItem(
                          value: _Menu.delete,
                          child: Text('Eliminar'),
                        ),
                      ],
                    ),
                  ],
                ),
                if (pending)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, right: 10),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => showRecurringRespondSheet(
                          context,
                          ref,
                          ruleId: rule.id,
                        ),
                        child: Text(income ? 'Ya cobré' : 'Ya pagué'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
