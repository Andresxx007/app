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

class ComprasScreen extends ConsumerWidget {
  const ComprasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final purchases = ref.watch(plannedPurchasesProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Compras planificadas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newPurchase(context, ref),
        icon: const Icon(Icons.add_shopping_cart_rounded),
        label: const Text('Meta'),
      ),
      body: purchases.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          if (list.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.savings_outlined,
                        size: 56,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 12),
                    Text(
                      'Metas de ahorro / compras',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Ej. celular, laptop. Ahorras poco a poco y ves el progreso. Actúan como sobres de meta.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => _newPurchase(context, ref),
                      child: const Text('Nueva meta'),
                    ),
                  ],
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final v = list[i];
              return _PurchaseCard(
                view: v,
                dark: dark,
                onSave: () => _addSavings(context, ref, v),
                onBought: () => _markBought(context, ref, v),
                onReserve: (on) => ref
                    .read(budgetPurchaseRepositoryProvider)
                    .setReserved(v.purchase.id, on),
              ).animate().fadeIn(delay: (40 * i).ms);
            },
          );
        },
      ),
    );
  }

  Future<void> _newPurchase(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final price = TextEditingController();
    var currency = 'BOB';
    DateTime? target;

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
                  Text('Nueva compra / meta',
                      style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(
                      labelText: 'Qué quieres comprar',
                      hintText: 'Ej. Celular',
                    ),
                    textCapitalization: TextCapitalization.sentences,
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
                    controller: price,
                    label: 'Precio objetivo',
                    currencyHint: currency == 'USD' ? 'USD' : 'Bs',
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fecha meta (opcional)'),
                    subtitle: Text(
                      target == null
                          ? 'Sin fecha'
                          : DateFormat('d MMM y', 'es_BO').format(target!),
                    ),
                    trailing: const Icon(Icons.event_outlined),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate:
                            DateTime.now().add(const Duration(days: 60)),
                        firstDate: DateTime.now(),
                        lastDate:
                            DateTime.now().add(const Duration(days: 365 * 3)),
                      );
                      if (d != null) setLocal(() => target = d);
                    },
                  ),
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
    if (ok != true || !context.mounted) return;
    if (name.text.trim().isEmpty) return;
    try {
      await ref.read(budgetPurchaseRepositoryProvider).createPurchase(
            name: name.text.trim(),
            currency: currency,
            targetPrice: Money.parse(price.text),
            targetDate: target,
          );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Revisa el precio')),
        );
      }
    }
  }

  Future<void> _addSavings(
    BuildContext context,
    WidgetRef ref,
    PurchaseView view,
  ) async {
    final amount = TextEditingController();
    final accounts = await ref.read(accountsProvider.future);
    final filtered = accounts
        .where((b) => b.account.currency == view.purchase.currency)
        .toList();
    int? accountId = filtered.isEmpty ? null : filtered.first.account.id;
    var touchAccount = filtered.isNotEmpty;
    if (!context.mounted) return;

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
                  Text('Ahorrar para ${view.purchase.name}',
                      style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  AmountField(
                    controller: amount,
                    label: 'Monto a aportar',
                    currencyHint:
                        view.purchase.currency == 'USD' ? 'USD' : 'Bs',
                  ),
                  if (filtered.isNotEmpty) ...[
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: touchAccount,
                      onChanged: (v) => setLocal(() => touchAccount = v),
                      title: const Text('Descontar de una cuenta'),
                    ),
                    if (touchAccount)
                      DropdownButtonFormField<int>(
                        // ignore: deprecated_member_use
                        value: accountId,
                        decoration:
                            const InputDecoration(labelText: 'Cuenta'),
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
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Registrar aporte'),
                  ),
                  const SizedBox(height: 8),
                ],
              );
            },
          ),
        );
      },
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
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Monto inválido')),
        );
      }
    }
  }

  Future<void> _markBought(
    BuildContext context,
    WidgetRef ref,
    PurchaseView view,
  ) async {
    final price = TextEditingController(
      text: (view.purchase.targetPrice / 100)
          .toStringAsFixed(2)
          .replaceAll('.', ','),
    );
    final accounts = await ref.read(accountsProvider.future);
    final filtered = accounts
        .where((b) => b.account.currency == view.purchase.currency)
        .toList();
    int? accountId = filtered.isEmpty ? null : filtered.first.account.id;
    if (!context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Compraste ${view.purchase.name}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AmountField(
              controller: price,
              label: 'Precio real',
              currencyHint: view.purchase.currency == 'USD' ? 'USD' : 'Bs',
            ),
            if (filtered.isNotEmpty) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                // ignore: deprecated_member_use
                value: accountId,
                decoration: const InputDecoration(
                  labelText: 'Cuenta del gasto (opcional)',
                ),
                items: [
                  for (final b in filtered)
                    DropdownMenuItem(
                      value: b.account.id,
                      child: Text(b.account.name),
                    ),
                ],
                onChanged: (v) => accountId = v,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Marcar comprada'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(budgetPurchaseRepositoryProvider).markBought(
            purchaseId: view.purchase.id,
            actualPrice: Money.parse(price.text),
            accountId: accountId,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Compra marcada')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e, fallback: 'No se pudo marcar la compra.'))),
        );
      }
    }
  }
}

class _PurchaseCard extends StatelessWidget {
  const _PurchaseCard({
    required this.view,
    required this.dark,
    required this.onSave,
    required this.onBought,
    required this.onReserve,
  });

  final PurchaseView view;
  final bool dark;
  final VoidCallback onSave;
  final VoidCallback onBought;
  final ValueChanged<bool> onReserve;

  @override
  Widget build(BuildContext context) {
    final p = view.purchase;
    final t = context.tokens;
    final due = p.targetDate?.toLocal();
    final canReserve = p.currency == 'BOB';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: t.cardSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              p.name,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: t.text,
                  ),
            ),
            if (due != null)
              Text(
                'Meta: ${DateFormat('d MMM y', 'es_BO').format(due)}',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: t.mutedText),
              ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: view.progress,
                minHeight: 8,
                color: t.accent,
                backgroundColor: t.chipFill,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${Money.format(p.savedSoFar, p.currency)} de '
              '${Money.format(p.targetPrice, p.currency)}'
              ' · faltan ${Money.format(view.remaining, p.currency)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: t.text,
                  ),
            ),
            if (view.phrase != null) ...[
              const SizedBox(height: 6),
              Text(
                view.phrase!,
                key: const ValueKey('goal-phrase'),
                style: TextStyle(color: t.mutedText),
              ),
            ],
            const SizedBox(height: 4),
            if (canReserve) ...[
              SwitchListTile.adaptive(
                key: const ValueKey('goal-reserve'),
                contentPadding: EdgeInsets.zero,
                value: p.reserved,
                onChanged: onReserve,
                title: const Text('Apartar'),
                subtitle: Text(
                  p.reserved && view.reservedCents > 0
                      ? 'Apartado: ${Money.format(view.reservedCents, p.currency)}. '
                          'Apartar no mueve tu dinero: solo lo descuenta de lo que puedes gastar.'
                      : 'Apartar no mueve tu dinero: solo lo descuenta de lo que puedes gastar.',
                  style: TextStyle(color: t.mutedText),
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'Apartar solo funciona con metas en bolivianos.',
                  style: TextStyle(color: t.mutedText),
                ),
              ),
            Wrap(
              children: [
                TextButton(onPressed: onSave, child: const Text('Ahorrar')),
                TextButton(
                  onPressed: onBought,
                  child: const Text('Ya la compré'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}