import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import 'budget_providers.dart';
import 'data/budget_purchase_repository.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class PresupuestosScreen extends ConsumerWidget {
  const PresupuestosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = BudgetPurchaseRepository.monthKey();
    final budgets = ref.watch(currentMonthBudgetsProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final label = DateFormat('MMMM yyyy', 'es_BO').format(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: const Text('Presupuestos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Límite'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          Text(
            'Límites por categoría · ${label[0].toUpperCase()}${label.substring(1)}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          budgets.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(loadErrorText),
            data: (list) {
              if (list.isEmpty) {
                return _Empty(
                  onAdd: () => _openForm(context, ref),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < list.length; i++)
                    _BudgetCard(
                      item: list[i],
                      dark: dark,
                      onEdit: () => _openForm(context, ref, existing: list[i]),
                      onDelete: () async {
                        await ref
                            .read(budgetPurchaseRepositoryProvider)
                            .deleteBudget(list[i].budget.id);
                      },
                    ).animate().fadeIn(delay: (40 * i).ms),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Mes: $month. Al 80% se marca en ámbar; al 100% en rojo.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref, {
    BudgetProgress? existing,
  }) async {
    final cats = await ref.read(categoriesProvider('expense').future);
    if (!context.mounted || cats.isEmpty) return;

    var categoryId = existing?.category.id ?? cats.first.id;
    var currency = existing?.budget.currency ?? 'BOB';
    final amount = TextEditingController(
      text: existing == null
          ? ''
          : (existing.budget.limitAmount / 100)
              .toStringAsFixed(2)
              .replaceAll('.', ','),
    );

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: StatefulBuilder(
            builder: (ctx, setLocal) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? 'Nuevo límite' : 'Editar límite',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    // ignore: deprecated_member_use
                    value: categoryId,
                    decoration: const InputDecoration(labelText: 'Categoría'),
                    items: [
                      for (final c in cats)
                        DropdownMenuItem(value: c.id, child: Text(c.name)),
                    ],
                    onChanged: (v) => setLocal(() => categoryId = v!),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'BOB', label: Text('Bs')),
                      ButtonSegment(value: 'USD', label: Text('USD')),
                    ],
                    selected: {currency},
                    onSelectionChanged: (s) =>
                        setLocal(() => currency = s.first),
                  ),
                  const SizedBox(height: 10),
                  AmountField(
                    controller: amount,
                    label: 'Límite del mes',
                    currencyHint: currency == 'USD' ? 'USD' : 'Bs',
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Guardar'),
                  ),
                  const SizedBox(height: 8),
                ],
              );
            },
          ),
        );
      },
    );

    if (ok != true) return;
    try {
      final cents = Money.parse(amount.text);
      await ref.read(budgetPurchaseRepositoryProvider).upsertBudget(
            id: existing?.budget.id,
            categoryId: categoryId,
            month: BudgetPurchaseRepository.monthKey(),
            currency: currency,
            limitAmount: cents,
          );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Monto inválido')),
        );
      }
    }
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({
    required this.item,
    required this.dark,
    required this.onEdit,
    required this.onDelete,
  });

  final BudgetProgress item;
  final bool dark;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = item.over
        ? tokens.expense
        : item.warn80
            ? tokens.warning
            : tokens.accent;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onEdit,
          onLongPress: onDelete,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.category.name,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    Text(
                      '${Money.format(item.spent, item.budget.currency)} / '
                      '${Money.format(item.budget.limitAmount, item.budget.currency)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: item.ratio.clamp(0, 1),
                    minHeight: 8,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.over
                      ? 'Te pasaste del límite'
                      : item.warn80
                          ? 'Vas por el ${ (item.ratio * 100).round() }%'
                          : '${(item.ratio * 100).round()}% usado',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        children: [
          const Text(
            'Define un límite mensual por categoría (ej. Alimentación Bs 1.500).',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: onAdd, child: const Text('Crear límite')),
        ],
      ),
    );
  }
}
