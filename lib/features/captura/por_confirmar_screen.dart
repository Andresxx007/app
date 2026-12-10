import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/capture/capture_providers.dart';
import '../../core/db/database.dart';
import '../../core/money/bank_yield.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../finanzas/providers.dart';
import 'por_confirmar_providers.dart';

/// Etiqueta que acompaña a todo lo que viene de la captura.
const capturaExperimental = 'Captura experimental';

const porConfirmarVacio = 'No hay pagos por confirmar.';

String _monedaNombre(String c) => c == 'USD' ? 'USD' : 'Bs';

/// Aviso cuando la moneda del pago y la de la cuenta no coinciden; nulo si
/// coinciden o aún no hay cuenta.
String? currencyMismatchWarning(String entryCurrency, String? accountCurrency) {
  if (accountCurrency == null || accountCurrency == entryCurrency) return null;
  return 'El aviso es en ${_monedaNombre(entryCurrency)} y la cuenta es en '
      '${_monedaNombre(accountCurrency)}. Revisa el monto antes de aceptar.';
}

/// Bandeja «Por confirmar»: cada pago que la captura entendió espera aquí a
/// que lo aceptes, lo edites o lo descartes. Nada se registra solo.
class PorConfirmarScreen extends ConsumerWidget {
  const PorConfirmarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final entries = ref.watch(pendingProposalsProvider);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final interest = ref.watch(interestProposalsProvider).asData?.value ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Por confirmar')),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('No se pudo abrir la bandeja. Vuelve a intentarlo.'),
          ),
        ),
        data: (list) => ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, safeBottom(context) + 24),
          children: [
            const _ExperimentalChip(),
            const SizedBox(height: 12),
            if (list.isEmpty && interest.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  porConfirmarVacio,
                  key: const Key('por-confirmar-vacio'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.mutedText, fontSize: 16),
                ),
              ),
            for (final i in interest) _InterestCard(item: i),
            for (final e in list)
              _ProposalCard(
                entry: e,
                account: accounts
                    .where((b) => b.account.id == e.accountId)
                    .map((b) => b.account)
                    .firstOrNull,
              ),
          ],
        ),
      ),
    );
  }
}

class _ExperimentalChip extends StatelessWidget {
  const _ExperimentalChip();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const Key('captura-experimental'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: t.chipFill,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          capturaExperimental,
          style: TextStyle(
            color: t.text,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _ProposalCard extends ConsumerWidget {
  const _ProposalCard({required this.entry, required this.account});

  final PendingEntry entry;
  final Account? account;

  Future<void> _accept(
    BuildContext context,
    WidgetRef ref, {
    required int accountId,
    required String accountCurrency,
    int? amountCents,
    int? categoryId,
    String? note,
  }) async {
    final warning = currencyMismatchWarning(entry.currency, accountCurrency);
    if (warning != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          key: const Key('pc-confirmar-moneda'),
          title: const Text('¿Aceptar igual?'),
          content: Text(
            '$warning\n\nSe anotará el monto tal cual en esa cuenta.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Aceptar igual'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await ref.read(captureInboxProvider).accept(
            entry.id,
            accountId: accountId,
            amountCents: amountCents,
            categoryId: categoryId ?? entry.categoryId,
            note: note,
          );
      ref.invalidate(allTransactionsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Movimiento registrado.')),
        );
      }
    } on StateError {
      // Ya se resolvió desde otro lado: la bandeja se actualiza sola.
    }
  }

  Future<void> _onAccept(BuildContext context, WidgetRef ref) async {
    final acc = account;
    if (acc == null) {
      // Sin cuenta no hay dónde anotarlo: se pide en el editor.
      await _edit(context, ref);
      return;
    }
    await _accept(
      context,
      ref,
      accountId: acc.id,
      accountCurrency: acc.currency,
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final r = await showModalBottomSheet<_EditResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _EditSheet(entry: entry, account: account),
    );
    if (r == null || !context.mounted) return;
    await _accept(
      context,
      ref,
      accountId: r.account.id,
      accountCurrency: r.account.currency,
      amountCents: r.amountCents,
      categoryId: r.categoryId,
      note: r.note,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final income = entry.kind == 'income';
    final color = income ? t.income : t.expense;
    final warning = currencyMismatchWarning(entry.currency, account?.currency);
    final who = entry.counterparty;
    final date = DateFormat('EEE d MMM, HH:mm', 'es_BO')
        .format(entry.occurredAt.toLocal());
    return Container(
      key: Key('pc-card-${entry.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                income
                    ? Icons.south_west_rounded
                    : Icons.north_east_rounded,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  income ? 'Recibiste' : 'Pagaste',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: t.text,
                  ),
                ),
              ),
              Text(
                Money.format(entry.amount, entry.currency),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            who ?? 'Sin concepto (puedes escribirlo en «Editar»)',
            style: TextStyle(color: who == null ? t.mutedText : t.text),
          ),
          const SizedBox(height: 2),
          Text(
            [
              date,
              account == null
                  ? 'Sin cuenta: elígela al aceptar'
                  : 'Cuenta: ${account!.name}',
            ].join(' · '),
            style: TextStyle(color: t.mutedText, fontSize: 12),
          ),
          if (warning != null) ...[
            const SizedBox(height: 8),
            Container(
              key: Key('pc-moneda-${entry.id}'),
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.warningSurface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                warning,
                style: TextStyle(color: t.warning, fontSize: 13),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton(
                key: Key('pc-aceptar-${entry.id}'),
                style: FilledButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => _onAccept(context, ref),
                child: const Text('Aceptar'),
              ),
              TextButton(
                key: Key('pc-editar-${entry.id}'),
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => _edit(context, ref),
                child: const Text('Editar'),
              ),
              TextButton(
                key: Key('pc-descartar-${entry.id}'),
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () =>
                    ref.read(captureInboxProvider).dismiss(entry.id),
                child: const Text('Descartar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EditResult {
  const _EditResult({
    required this.account,
    required this.amountCents,
    required this.categoryId,
    required this.note,
  });
  final Account account;
  final int amountCents;
  final int? categoryId;
  final String note;
}

class _EditSheet extends ConsumerStatefulWidget {
  const _EditSheet({required this.entry, required this.account});
  final PendingEntry entry;
  final Account? account;

  @override
  ConsumerState<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends ConsumerState<_EditSheet> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  int? _accountId;
  int? _categoryId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: Money.formatDecimal(widget.entry.amount / 100),
    );
    _note = TextEditingController(text: widget.entry.counterparty ?? '');
    _accountId = widget.account?.id;
    _categoryId = widget.entry.categoryId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save(List<Account> accounts) {
    final acc = accounts.where((a) => a.id == _accountId).firstOrNull;
    if (acc == null) {
      setState(() => _error = 'Elige la cuenta donde se anota.');
      return;
    }
    int cents;
    try {
      cents = Money.parse(_amount.text);
    } on FormatException {
      cents = 0;
    }
    if (cents <= 0) {
      setState(() => _error = 'El monto debe ser mayor a 0.');
      return;
    }
    Navigator.pop(
      context,
      _EditResult(
        account: acc,
        amountCents: cents,
        categoryId: _categoryId,
        note: _note.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final accounts = (ref.watch(accountsProvider).asData?.value ?? const [])
        .map((b) => b.account)
        .toList();
    final kind = widget.entry.kind;
    final cats = (ref.watch(categoriesProvider(kind)).asData?.value ?? const [])
        .where((c) => !c.archived)
        .toList();
    final catValue = cats.any((c) => c.id == _categoryId) ? _categoryId : null;
    final acc = accounts.where((a) => a.id == _accountId).firstOrNull;
    final warning = currencyMismatchWarning(widget.entry.currency, acc?.currency);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + safeBottom(context) + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Editar antes de aceptar',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: t.text,
              ),
            ),
            const SizedBox(height: 12),
            AmountField(
              key: const Key('pc-monto'),
              controller: _amount,
              label: 'Monto',
              currencyHint: _monedaNombre(widget.entry.currency),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: const Key('pc-cuenta'),
              initialValue: _accountId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Cuenta'),
              items: [
                for (final a in accounts)
                  DropdownMenuItem(
                    value: a.id,
                    child: Text(
                      '${a.name} (${a.currency})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() {
                _accountId = v;
                _error = null;
              }),
            ),
            if (warning != null) ...[
              const SizedBox(height: 8),
              Text(warning, style: TextStyle(color: t.warning, fontSize: 13)),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              key: const Key('pc-categoria'),
              initialValue: catValue,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Sin categoría'),
                ),
                for (final c in cats)
                  DropdownMenuItem<int?>(
                    value: c.id,
                    child: Text(c.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _categoryId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('pc-concepto'),
              controller: _note,
              decoration: const InputDecoration(labelText: 'Concepto'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                key: const Key('pc-error'),
                style: TextStyle(color: t.expense),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: const Key('pc-guardar'),
                    onPressed: () => _save(accounts),
                    child: const Text('Aceptar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjeta de «Hoy»: solo aparece si hay pagos por confirmar.
class PorConfirmarCard extends ConsumerWidget {
  const PorConfirmarCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(porConfirmarCountProvider);
    if (n == 0) return const SizedBox.shrink();
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: t.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: t.cardBorder),
        ),
        child: InkWell(
          key: const Key('hoy-por-confirmar'),
          borderRadius: BorderRadius.circular(20),
          onTap: () => context.push('/por-confirmar'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.inbox_outlined, color: t.accent),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    n == 1
                        ? '1 pago por confirmar'
                        : '$n pagos por confirmar',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: t.text,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: t.mutedText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Interés mensual de una cuenta de banco: usa el registro de interés de
/// siempre (`BankYieldService`); nada entra sin confirmar.
class _InterestCard extends ConsumerWidget {
  const _InterestCard({required this.item});
  final InterestProposal item;

  Future<void> _register(
    BuildContext context,
    WidgetRef ref, {
    int? netCents,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final service = await ref.read(bankYieldServiceProvider.future);
    final p = item.proposal;
    String msg;
    if (netCents != null && netCents != p.netCents) {
      final effective = await service.correctWithActual(
        p: p,
        actualNetCents: netCents,
        account: item.account,
      );
      ref.invalidate(accountsProvider);
      ref.invalidate(allTransactionsProvider);
      ref.invalidate(monthSummaryProvider);
      msg = effective > 0
          ? 'Interés registrado. Tu banco te está pagando ≈ '
              '${BankYield.formatBps(effective)} anual.'
          : 'Interés registrado.';
    } else {
      final ok = await service.register(p);
      if (ok) {
        ref.invalidate(accountsProvider);
        ref.invalidate(allTransactionsProvider);
        ref.invalidate(monthSummaryProvider);
      }
      msg = ok ? 'Interés registrado.' : 'Ese interés ya estaba resuelto.';
    }
    ref.invalidate(interestProposalsProvider);
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController(
      text: Money.formatDecimal(item.proposal.netCents / 100),
    );
    final cents = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Interés que te pagó el banco'),
        content: AmountField(
          key: const Key('pc-interes-monto'),
          controller: ctrl,
          label: 'Monto',
          currencyHint: _monedaNombre(item.account.currency),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              int v;
              try {
                v = Money.parse(ctrl.text);
              } on FormatException {
                v = 0;
              }
              if (v > 0) Navigator.pop(ctx, v);
            },
            child: const Text('Aceptar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (cents == null || !context.mounted) return;
    await _register(context, ref, netCents: cents);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final p = item.proposal;
    final cur = item.account.currency;
    final month = DateFormat('MMMM y', 'es_BO').format(p.periodEnd);
    final id = item.account.id;
    return Container(
      key: Key('pc-interes-$id'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.savings_outlined, color: t.income),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Interés de $month',
                  style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
                ),
              ),
              Text(
                Money.formatSigned(p.netCents, cur, income: true),
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: t.income,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${Money.format(p.grossCents, cur)} de interés − '
            '${Money.format(p.taxCents, cur)} de retención · ${p.days} días',
            style: TextStyle(color: t.mutedText, fontSize: 12),
          ),
          Text(
            'Cuenta: ${item.account.name}',
            style: TextStyle(color: t.mutedText, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton(
                key: Key('pc-interes-aceptar-$id'),
                style: FilledButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => _register(context, ref),
                child: const Text('Aceptar'),
              ),
              TextButton(
                key: Key('pc-interes-editar-$id'),
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => _edit(context, ref),
                child: const Text('Corregir'),
              ),
              TextButton(
                key: Key('pc-interes-descartar-$id'),
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () async {
                  final service = await ref.read(bankYieldServiceProvider.future);
                  await service.ignore(p);
                  ref.invalidate(interestProposalsProvider);
                },
                child: const Text('Descartar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}