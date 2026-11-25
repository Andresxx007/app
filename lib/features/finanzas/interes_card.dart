import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/bank_yield.dart';
import '../../core/money/money.dart';
import 'data/bank_yield_service.dart';
import 'providers.dart';

/// Interés opcional de una cuenta de banco: activar, ver la fórmula y las
/// tasas, y decidir cada mes si se registra. Nada se inserta solo.
class InteresCard extends ConsumerStatefulWidget {
  const InteresCard({super.key, required this.account});

  final Account account;

  @override
  ConsumerState<InteresCard> createState() => _InteresCardState();
}

class _InteresCardState extends ConsumerState<InteresCard> {
  var _busy = false;
  var _noticeDismissed = false;

  Account get a => widget.account;

  Future<void> _editRates({required bool activating}) async {
    final rate = TextEditingController(
      text: _pct(BankYieldService.rateBpsFor(a)),
    );
    final tax = TextEditingController(
      text: _pct(a.yieldEnabled ? a.yieldTaxBps : BankYield.referenceTaxBps),
    );
    String? error;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(activating ? 'Activar interés' : 'Tasas de la cuenta'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Valores de referencia, sin verificar. '
                  'Pregunta a tu banco cuáles son los tuyos.',
                  style: TextStyle(color: ctx.tokens.mutedText),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: rate,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Tasa anual',
                    suffixText: '%',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: tax,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Retención sobre el interés',
                    suffixText: '%',
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    error!,
                    style: TextStyle(
                      color: ctx.tokens.expense,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final r = BankYield.parsePercentToBps(rate.text);
                final t = BankYield.parsePercentToBps(tax.text);
                if (r == null || t == null) {
                  setLocal(() => error = 'Escribe porcentajes válidos, ej. 2,5');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(activating ? 'Activar' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
    final r = BankYield.parsePercentToBps(rate.text);
    final t = BankYield.parsePercentToBps(tax.text);
    rate.dispose();
    tax.dispose();
    if (ok != true || r == null || t == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(financeRepositoryProvider).patchAccount(
            id: a.id,
            yieldEnabled: true,
            yieldRateBps: r,
            yieldTaxBps: t,
          );
      final service = await ref.read(bankYieldServiceProvider.future);
      if (activating) {
        await service.startTracking(a.id, DateTime.now());
        await service.ackNotice(a.id);
      }
      ref.invalidate(accountsProvider);
      ref.invalidate(yieldProposalProvider(a.id));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disable() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desactivar interés'),
        content: const Text(
          'Dejarás de recibir propuestas de interés en esta cuenta. '
          'Los intereses ya registrados se quedan como están.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desactivar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(financeRepositoryProvider)
          .patchAccount(id: a.id, yieldEnabled: false);
      ref.invalidate(accountsProvider);
      ref.invalidate(yieldProposalProvider(a.id));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ackNotice() async {
    final service = await ref.read(bankYieldServiceProvider.future);
    await service.ackNotice(a.id);
    if (mounted) setState(() => _noticeDismissed = true);
  }

  Future<void> _decide(YieldProposal p, {required bool register}) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final service = await ref.read(bankYieldServiceProvider.future);
      if (register) {
        final ok = await service.register(p);
        if (ok) {
          ref.invalidate(accountsProvider);
          ref.invalidate(allTransactionsProvider);
          ref.invalidate(monthSummaryProvider);
        }
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              ok ? 'Interés registrado' : 'Ese interés ya estaba resuelto',
            ),
          ),
        );
      } else {
        await service.ignore(p);
        messenger.showSnackBar(
          const SnackBar(content: Text('Interés ignorado')),
        );
      }
      ref.invalidate(yieldProposalProvider(a.id));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final service = ref.watch(bankYieldServiceProvider).asData?.value;

    Widget shell(List<Widget> children) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: tokens.cardSurface,
            border: Border.all(color: tokens.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        );

    if (!a.yieldEnabled) {
      return shell([
        Row(
          children: [
            Icon(Icons.savings_outlined, color: tokens.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Interés de esta cuenta',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Opcional. Si tu banco te paga interés, Bitácora lo calcula cada mes '
          'y te lo propone. Nada se registra sin que lo confirmes.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
          onPressed: _busy ? null : () => _editRates(activating: true),
          child: const Text('Activar interés'),
        ),
      ]);
    }

    final rate = BankYieldService.rateBpsFor(a);
    final isReference = rate == BankYield.referenceRateBps(a.currency) &&
        a.yieldTaxBps == BankYield.referenceTaxBps;
    final showNotice =
        !_noticeDismissed && service != null && !service.noticeSeen(a.id);
    final proposal = ref.watch(yieldProposalProvider(a.id)).asData?.value;

    return shell([
      Row(
        children: [
          Icon(Icons.savings_outlined, color: tokens.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Interés de esta cuenta',
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      if (showNotice) ...[
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: tokens.warningSurface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bitácora calcula interés en esta cuenta con estas tasas. '
                'Revísalas con tu banco.',
                style: TextStyle(
                  color: tokens.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                  onPressed: _ackNotice,
                  child: const Text('Entendido'),
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 10),
      Text(
        'Tasa anual ${BankYield.formatBps(rate)} · '
        'Retención ${BankYield.formatBps(a.yieldTaxBps)}',
        style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 2),
      Text(
        isReference
            ? 'Valores de referencia, sin verificar'
            : 'Tasas que escribiste tú',
        style: TextStyle(
          color: isReference ? tokens.warning : tokens.mutedText,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Cómo se calcula: el saldo con que cierra cada día × tasa anual ÷ 360 '
        'días, menos la retención. Al cerrar el mes te lo propongo; tú decides.',
        style: text.bodySmall,
      ),
      if (proposal != null) ...[
        const SizedBox(height: 14),
        _ProposalBox(
          proposal: proposal,
          currency: a.currency,
          busy: _busy,
          onRegister: () => _decide(proposal, register: true),
          onIgnore: () => _decide(proposal, register: false),
        ),
      ],
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        children: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            onPressed: _busy ? null : () => _editRates(activating: false),
            child: const Text('Editar tasas'),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            onPressed: _busy ? null : _disable,
            child: const Text('Desactivar'),
          ),
        ],
      ),
    ]);
  }

  static String _pct(int bps) =>
      BankYield.formatBps(bps).replaceAll(' %', '');
}

class _ProposalBox extends StatelessWidget {
  const _ProposalBox({
    required this.proposal,
    required this.currency,
    required this.busy,
    required this.onRegister,
    required this.onIgnore,
  });

  final YieldProposal proposal;
  final String currency;
  final bool busy;
  final VoidCallback onRegister;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final month = DateFormat('MMMM y', 'es_BO').format(proposal.periodEnd);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Interés por confirmar · $month',
            style: TextStyle(color: tokens.mutedText, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            Money.formatSigned(proposal.netCents, currency, income: true),
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  color: tokens.income,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            '${Money.format(proposal.grossCents, currency)} de interés '
            '− ${Money.format(proposal.taxCents, currency)} de retención · '
            '${proposal.days} días',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(44, 48)),
                  onPressed: busy ? null : onRegister,
                  child: const Text('Registrar'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
                  onPressed: busy ? null : onIgnore,
                  child: const Text('Ignorar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
