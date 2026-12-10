import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/bank_card.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'data/finance_repository.dart';
import 'data/movement_query.dart';
import 'interes_card.dart';
import 'movement_detail_sheet.dart';
import 'movement_filters.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class CuentaDetailScreen extends ConsumerStatefulWidget {
  const CuentaDetailScreen({super.key, required this.accountId});

  final int accountId;

  @override
  ConsumerState<CuentaDetailScreen> createState() => _CuentaDetailScreenState();
}

class _CuentaDetailScreenState extends ConsumerState<CuentaDetailScreen> {
  String _query = '';
  DateTime? _from;
  DateTime? _to;

  /// Movimientos que se piden a la base por página.
  static const _pageSize = 100;
  int _limit = _pageSize;

  /// Cambia el filtro y vuelve a la primera página.
  void _setFilter(VoidCallback change) {
    setState(() {
      change();
      _limit = _pageSize;
    });
  }

  Future<void> _pickDate({required bool from}) async {
    final now = DateTime.now();
    final initial = (from ? _from : _to) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: from ? 'Desde' : 'Hasta',
      locale: const Locale('es', 'BO'),
    );
    if (picked == null) return;
    _setFilter(() {
      final day = DateTime(picked.year, picked.month, picked.day);
      if (from) {
        _from = day;
        if (_to != null && _to!.isBefore(day)) _to = day;
      } else {
        _to = day;
        if (_from != null && _from!.isAfter(day)) _from = day;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final accountId = widget.accountId;
    final detail = ref.watch(accountDetailProvider(accountId));
    final page = ref.watch(
      movementPageProvider((
        query: MovementQuery(
          accountId: accountId,
          text: _query,
          from: _from,
          to: _to,
        ),
        limit: _limit,
      )),
    );
    final tokens = context.tokens;
    final accent = tokens.accent;

    return detail.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text(loadErrorText))),
      data: (bal) {
        if (bal == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Cuenta no encontrada')),
          );
        }
        final a = bal.account;
        final diff = a.declaredBalance == null
            ? null
            : bal.balance - a.declaredBalance!;

        return Scaffold(
          appBar: AppBar(
            title: Text(a.name),
            actions: [
              IconButton(
                tooltip: 'Conciliar saldo',
                onPressed: () => _reconcile(context, ref, bal),
                icon: const Icon(Icons.fact_check_outlined),
              ),
              IconButton(
                tooltip: 'Renombrar',
                onPressed: () => _rename(context, ref, a),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Eliminar',
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Eliminar cuenta'),
                      content: Text(
                        '¿Archivar “${a.name}”? Dejará de verse en el resumen.',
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
                  if (ok != true) return;
                  await ref.read(financeRepositoryProvider).patchAccount(
                        id: a.id,
                        archived: true,
                      );
                  if (context.mounted) context.pop();
                },
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: () => context.push(
              '/movimientos/nuevo?kind=expense&accountId=${a.id}',
            ),
            child: const Icon(Icons.add),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context, extra: 88)),
            children: [
              BankCardVisual(
                template: templateForAccount(
                  type: a.type,
                  bankCode: a.bankCode,
                  accountName: a.name,
                  cardColor: a.cardColor,
                ),
                name: a.name,
                lastFour: a.lastFour,
                currency: a.currency,
                balanceLabel: Money.format(bal.balance, a.currency),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: tokens.cardSurface,
                  border: Border.all(color: tokens.cardBorder),
                  boxShadow: tokens.cardShadows,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          iconForAccount(type: a.type, bankCode: a.bankCode),
                          color: accent,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          a.currency == 'USD' ? 'USD' : 'Bolivianos',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('Saldo en Bitácora',
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 2),
                    MoneyText(
                      bal.balance,
                      currency: a.currency,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: tokens.text,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    if (a.declaredBalance != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Según el banco: ${Money.format(a.declaredBalance!, a.currency)}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      if (diff != null && diff != 0)
                        Text(
                          'Diferencia: ${Money.formatSigned(diff.abs(), a.currency, income: diff > 0)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: diff > 0
                                ? tokens.income
                                : tokens.expense,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              if (a.type == 'bank') ...[
                const SizedBox(height: 14),
                InteresCard(account: a),
              ],
              const SizedBox(height: 20),
              Text('Movimientos',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Buscar por nombre o monto',
                  prefixIcon: Icon(Icons.search_rounded),
                  isDense: true,
                ),
                onChanged: (v) => _setFilter(() => _query = v),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  InputChip(
                    label: Text(
                      _from == null
                          ? 'Desde'
                          : 'Desde ${DateFormat('d MMM', 'es_BO').format(_from!)}',
                    ),
                    selected: _from != null,
                    onPressed: () => _pickDate(from: true),
                    onDeleted: _from == null ? null : () => _setFilter(() => _from = null),
                  ),
                  InputChip(
                    label: Text(
                      _to == null
                          ? 'Hasta'
                          : 'Hasta ${DateFormat('d MMM', 'es_BO').format(_to!)}',
                    ),
                    selected: _to != null,
                    onPressed: () => _pickDate(from: false),
                    onDeleted: _to == null ? null : () => _setFilter(() => _to = null),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              page.when(
                skipLoadingOnReload: true,
                loading: () => const CircularProgressIndicator(),
                error: (e, _) => Text(
                  'No se pudieron cargar los movimientos.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                data: (result) {
                  // La base ya entregó solo lo que coincide con el filtro.
                  final shown = result.rows;
                  final filtering = _query.trim().isNotEmpty ||
                      _from != null ||
                      _to != null;
                  if (shown.isEmpty && !filtering) {
                    return Text(
                      'Sin movimientos aún.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    );
                  }
                  if (shown.isEmpty) {
                    return Text(
                      'Ningún movimiento con ese filtro.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    );
                  }
                  return Column(
                    children: [
                      for (final t in shown)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: tokens.cardSurface,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => showMovementDetail(
                                context,
                                tx: t,
                                accountName: a.name,
                                currency: a.currency,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: tokens.chipFill,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        isIncomeKind(t.kind)
                                            ? Icons.south_west_rounded
                                            : Icons.north_east_rounded,
                                        size: 18,
                                        color: isIncomeKind(t.kind)
                                            ? tokens.income
                                            : tokens.expense,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            t.note?.trim().isNotEmpty == true
                                                ? t.note!.trim()
                                                : movementKindLabel(t.kind),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: tokens.text,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${movementKindLabel(t.kind)} · ${DateFormat('d MMM y · HH:mm', 'es_BO').format(t.date.toLocal())}',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    MoneyText(
                                      t.amount,
                                      currency: a.currency,
                                      signed: true,
                                      income: isIncomeKind(t.kind),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (result.hasMore)
                        TextButton(
                          key: const Key('cuenta-ver-mas'),
                          onPressed: () =>
                              setState(() => _limit += _pageSize),
                          child: const Text('Ver más'),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    final ctrl = TextEditingController(text: account.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;
        return AlertDialog(
          title: const Text('Nombre de la cuenta'),
          content: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: inset),
            child: TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                helperText: 'Así se verá en el resumen y en la tarjeta',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );
    if (ok != true || !context.mounted) return;
    final name = ctrl.text.trim();
    ctrl.dispose();
    if (name.isEmpty) return;
    try {
      await ref.read(financeRepositoryProvider).patchAccount(
            id: account.id,
            name: name,
          );
      ref.invalidate(accountsProvider);
      ref.invalidate(accountDetailProvider(account.id));
    } on DuplicateAccountException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    }
  }

  Future<void> _reconcile(
    BuildContext context,
    WidgetRef ref,
    AccountBalance bal,
  ) async {
    final controller = TextEditingController(
      text: bal.account.declaredBalance != null
          ? (bal.account.declaredBalance! / 100).toStringAsFixed(2).replaceAll('.', ',')
          : '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Saldo según el banco'),
        content: AmountField(
          controller: controller,
          label: 'Lo que ves en la app del banco',
          currencyHint: bal.account.currency == 'USD' ? 'USD' : 'Bs',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      final cents = Money.parse(controller.text);
      await ref.read(financeRepositoryProvider).patchAccount(
            id: bal.account.id,
            declaredBalance: cents,
          );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Monto inválido')),
      );
    }
  }
}
