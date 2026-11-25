import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/pasanaku.dart';
import '../../core/share/collection_message.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../compartir/collection_sheet.dart';
import '../finanzas/data/finance_repository.dart';
import '../finanzas/providers.dart';
import 'pasanaku_list_screen.dart';
import 'pasanaku_providers.dart';

/// Un pasanaku: sus rondas, mis pagos y mi cobro. Es un cuaderno.
class PasanakuDetailScreen extends ConsumerWidget {
  const PasanakuDetailScreen({super.key, required this.groupId});

  final int groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(pasanakuGroupProvider(groupId));
    final rounds = ref.watch(pasanakuRoundsProvider(groupId)).value ?? const [];

    return group.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Pasanaku')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Pasanaku')),
        body: const Center(child: Text('No se pudo abrir este pasanaku.')),
      ),
      data: (g) {
        if (g == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Pasanaku')),
            body: const Center(child: Text('Este pasanaku ya no existe.')),
          );
        }
        return _Body(group: g, rounds: rounds);
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.group, required this.rounds});

  final PasanakuGroup group;
  final List<PasanakuRound> rounds;

  String? _accountName(WidgetRef ref) {
    final list = ref.watch(accountsProvider).value ?? const <AccountBalance>[];
    for (final b in list) {
      if (b.account.id == group.accountId) return b.account.name;
    }
    return null;
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar este pasanaku'),
        content: const Text(
          'Se borra el cuaderno con sus rondas. Los movimientos que ya anotaste '
          'se quedan en tus cuentas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('pasanaku-confirmar-eliminar'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await ref.read(pasanakuRepositoryProvider).deleteGroup(group.id);
    if (!context.mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/cuenta/pasanaku');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final freq = PasanakuFrequency.fromCode(group.frequency);
    final pot = pasanakuPot(group.quotaCents, group.participants);
    final accountName = _accountName(ref);
    final collect = myPendingCollection(group, rounds);

    return Scaffold(
      appBar: AppBar(
        title: Text(group.name, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('pasanaku-menu'),
            tooltip: 'Más opciones',
            onSelected: (v) async {
              final repo = ref.read(pasanakuRepositoryProvider);
              if (v == 'archivar') {
                await repo.setArchived(group.id, !group.archived);
              } else if (v == 'eliminar') {
                await _delete(context, ref);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'archivar',
                child: Text(group.archived ? 'Volver a activar' : 'Archivar'),
              ),
              const PopupMenuItem(value: 'eliminar', child: Text('Eliminar')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context)),
        children: [
          const PasanakuDisclaimer(),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.chipFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tokens.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${group.participants} personas · ${freq.adjective}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text('Tu cuota: ${plainMoney(group.quotaCents, group.currency)}'),
                const SizedBox(height: 2),
                Text(
                  'Cuando te toque cobrar (ronda ${group.myTurn}): '
                  '${plainMoney(pot, group.currency)}',
                  key: const ValueKey('pasanaku-cobro'),
                  style: TextStyle(fontWeight: FontWeight.w700, color: tokens.income),
                ),
                if (collect != null) ...[
                  const SizedBox(height: 2),
                  Text('El ${longDate(collect.date)}'),
                ],
                const SizedBox(height: 6),
                Text(
                  accountName == null
                      ? 'Sin cuenta: solo se anota en el cuaderno.'
                      : 'Cuenta para los movimientos: $accountName',
                  style: TextStyle(color: tokens.mutedText),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final r in rounds)
            _RoundCard(
              group: group,
              round: r,
              hasAccount: accountName != null,
              accountName: accountName,
            ),
        ],
      ),
    );
  }
}

class _RoundCard extends ConsumerWidget {
  const _RoundCard({
    required this.group,
    required this.round,
    required this.hasAccount,
    required this.accountName,
  });

  final PasanakuGroup group;
  final PasanakuRound round;
  final bool hasAccount;
  final String? accountName;

  bool get _mine => round.roundNumber == group.myTurn;

  /// Pregunta si se confirma y, con cuenta, si se anota el movimiento.
  /// Devuelve `null` si cancela; `true`/`false` = anotar o no el movimiento.
  Future<bool?> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String movementLabel,
  }) {
    var create = hasAccount;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(body),
              const SizedBox(height: 8),
              if (hasAccount)
                CheckboxListTile(
                  key: const ValueKey('pasanaku-anotar'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: create,
                  onChanged: (v) => setState(() => create = v ?? false),
                  title: Text(movementLabel),
                )
              else
                const Text('Sin cuenta elegida, no se anota ningún movimiento.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const ValueKey('pasanaku-confirmar'),
              onPressed: () => Navigator.pop(ctx, create),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _undo(
    BuildContext context, {
    required String title,
    required bool hasMovement,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(
          hasMovement
              ? 'También se borrará el movimiento que se anotó al confirmar.'
              : 'Solo cambia el cuaderno.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const ValueKey('pasanaku-confirmar-deshacer'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Deshacer'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final ctl = TextEditingController(text: round.collectorName ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('¿Quién cobra la ronda ${round.roundNumber}?'),
        content: TextField(
          key: const ValueKey('pasanaku-quien-cobra'),
          controller: ctl,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombre'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctl.text),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (name == null) return;
    await ref.read(pasanakuRepositoryProvider).renameCollector(round.id, name);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final repo = ref.read(pasanakuRepositoryProvider);
    final n = round.roundNumber;
    final quota = plainMoney(group.quotaCents, group.currency);
    final pot = plainMoney(
      pasanakuPot(group.quotaCents, group.participants),
      group.currency,
    );
    final now = DateTime.now();
    final late = !round.paid &&
        DateTime(now.year, now.month, now.day).isAfter(round.date.toLocal());

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Ronda $n · ${shortDay(round.date)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                if (_mine)
                  Chip(
                    label: const Text('Mi turno'),
                    backgroundColor: tokens.chipFill,
                    side: BorderSide(color: tokens.cardBorder),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            if (_mine)
              Text('Cobro yo: $pot', style: TextStyle(color: tokens.income, fontWeight: FontWeight.w700))
            else
              InkWell(
                key: ValueKey('ronda-quien-$n'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => _rename(context, ref),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Cobra: ${round.collectorName ?? 'Participante $n'} (tocar para cambiar)',
                      style: TextStyle(color: tokens.mutedText),
                    ),
                  ),
                ),
              ),
            if (late)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Cuota atrasada',
                  style: TextStyle(color: tokens.warning, fontWeight: FontWeight.w700),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!round.paid)
                  FilledButton.tonal(
                    key: ValueKey('ronda-pagar-$n'),
                    style: FilledButton.styleFrom(minimumSize: const Size(44, 48)),
                    onPressed: () async {
                      final create = await _confirm(
                        context,
                        title: 'Confirmar tu cuota',
                        body: 'Pagaste $quota de la ronda $n.',
                        movementLabel: 'Anotar el gasto en $accountName',
                      );
                      if (create == null) return;
                      await repo.confirmPayment(round.id, createMovement: create);
                      if (create) {
                        ref.invalidate(accountsProvider);
                        ref.invalidate(allTransactionsProvider);
                        ref.invalidate(recentTransactionsProvider);
                        ref.invalidate(monthSummaryProvider);
                      }
                    },
                    child: const Text('Pagué mi cuota'),
                  )
                else ...[
                  Text('Cuota pagada ✓', style: TextStyle(color: tokens.income, fontWeight: FontWeight.w700)),
                  TextButton(
                    key: ValueKey('ronda-deshacer-pago-$n'),
                    style: TextButton.styleFrom(minimumSize: const Size(44, 48)),
                    onPressed: () async {
                      final yes = await _undo(
                        context,
                        title: 'Deshacer el pago',
                        hasMovement: round.transactionId != null,
                      );
                      if (!yes) return;
                      await repo.undoPayment(round.id);
                      ref.invalidate(accountsProvider);
                      ref.invalidate(allTransactionsProvider);
                      ref.invalidate(recentTransactionsProvider);
                      ref.invalidate(monthSummaryProvider);
                    },
                    child: const Text('Deshacer'),
                  ),
                ],
                if (_mine && !round.collected)
                  FilledButton.tonal(
                    key: ValueKey('ronda-cobrar-$n'),
                    style: FilledButton.styleFrom(minimumSize: const Size(44, 48)),
                    onPressed: () async {
                      final create = await _confirm(
                        context,
                        title: 'Confirmar tu cobro',
                        body: 'Cobraste $pot en la ronda $n.',
                        movementLabel: 'Anotar el ingreso en $accountName',
                      );
                      if (create == null) return;
                      await repo.confirmCollection(round.id, createMovement: create);
                      if (create) {
                        ref.invalidate(accountsProvider);
                        ref.invalidate(allTransactionsProvider);
                        ref.invalidate(recentTransactionsProvider);
                        ref.invalidate(monthSummaryProvider);
                      }
                    },
                    child: const Text('Cobré'),
                  )
                else if (_mine) ...[
                  Text('Cobrado ✓', style: TextStyle(color: tokens.income, fontWeight: FontWeight.w700)),
                  TextButton(
                    key: ValueKey('ronda-deshacer-cobro-$n'),
                    style: TextButton.styleFrom(minimumSize: const Size(44, 48)),
                    onPressed: () async {
                      final yes = await _undo(
                        context,
                        title: 'Deshacer el cobro',
                        hasMovement: round.collectionTransactionId != null,
                      );
                      if (!yes) return;
                      await repo.undoCollection(round.id);
                      ref.invalidate(accountsProvider);
                      ref.invalidate(allTransactionsProvider);
                      ref.invalidate(recentTransactionsProvider);
                      ref.invalidate(monthSummaryProvider);
                    },
                    child: const Text('Deshacer'),
                  ),
                ],
                OutlinedButton.icon(
                  key: ValueKey('ronda-recordar-$n'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
                  onPressed: () => showShareTextSheet(
                    context,
                    title: 'Recordar por WhatsApp',
                    initialText: pasanakuReminderMessage(
                      groupName: group.name,
                      round: n,
                      date: round.date.toLocal(),
                      quotaCents: group.quotaCents,
                      currency: group.currency,
                      iCollect: _mine,
                      collectorName: round.collectorName,
                    ),
                  ),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Recordar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
