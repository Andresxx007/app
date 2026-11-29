import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/money.dart';
import '../../core/providers.dart';
import '../../shared/widgets/bank_card.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

/// Lista de cuentas/tarjetas: crear, abrir, archivar.
class CuentasListScreen extends ConsumerWidget {
  const CuentasListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final hide = ref.watch(hideBalancesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cuentas y tarjetas'),
        actions: [
          IconButton(
            tooltip: hide ? 'Mostrar saldos' : 'Ocultar saldos',
            onPressed: () => ref.read(hideBalancesProvider.notifier).toggle(),
            icon: Icon(
              hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/cuentas/nueva'),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva cuenta'),
      ),
      body: accounts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          if (list.isEmpty) {
            return Padding(
              padding: EdgeInsets.fromLTRB(24, 24, 24, safeBottom(context)),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 56,
                    color: context.tokens.mutedText.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Aún no tienes cuentas',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: context.tokens.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Agrega tu banco, billetera móvil o efectivo para llevar el control.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.tokens.mutedText),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => context.push('/cuentas/nueva'),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Crear primera cuenta'),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: EdgeInsets.fromLTRB(16, 12, 16, safeBottom(context, extra: 88)),
            itemCount: list.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, i) {
              final b = list[i];
              final a = b.account;
              final t = templateForAccount(
                type: a.type,
                bankCode: a.bankCode,
                accountName: a.name,
                cardColor: a.cardColor,
              );
              final typeLabel = switch (a.type) {
                'wallet' => 'Billetera móvil',
                'cash' => 'Efectivo',
                _ => 'Banco / tarjeta',
              };
              return Dismissible(
                key: ValueKey('acc-${a.id}'),
                direction: DismissDirection.endToStart,
                confirmDismiss: (_) => _confirmArchive(context, a.name),
                onDismissed: (_) async {
                  await ref.read(financeRepositoryProvider).patchAccount(
                        id: a.id,
                        archived: true,
                      );
                  ref.invalidate(accountsProvider);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('“${a.name}” archivada')),
                    );
                  }
                },
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: context.tokens.expense.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child:
                      Icon(Icons.delete_outline, color: context.tokens.expense),
                ),
                child: Material(
                  color: context.tokens.cardSurface,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => context.push('/cuentas/${a.id}'),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 92,
                            height: 60,
                            child: BankCardVisual(
                              template: t,
                              name: a.name,
                              lastFour: a.lastFour,
                              currency: a.currency,
                              compact: true,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: context.tokens.text,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$typeLabel · ${a.currency == 'USD' ? 'USD' : 'Bs'}',
                                  style: TextStyle(
                                    color: context.tokens.mutedText,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  hide
                                      ? '••••••'
                                      : Money.format(b.balance, a.currency),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: context.tokens.text,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'open') {
                                context.push('/cuentas/${a.id}');
                              } else if (v == 'archive') {
                                final ok =
                                    await _confirmArchive(context, a.name);
                                if (ok != true) return;
                                await ref
                                    .read(financeRepositoryProvider)
                                    .patchAccount(id: a.id, archived: true);
                                ref.invalidate(accountsProvider);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'open',
                                child: Text('Ver / editar'),
                              ),
                              PopupMenuItem(
                                value: 'archive',
                                child: Text('Eliminar (archivar)'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<bool?> _confirmArchive(BuildContext context, String name) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar cuenta'),
        content: Text(
          '¿Archivar “$name”? Dejará de aparecer en el resumen. '
          'El historial se conserva en el dispositivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
  }
}
