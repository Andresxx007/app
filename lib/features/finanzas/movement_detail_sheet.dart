import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../shared/widgets/money_text.dart';
import '../dolares/fx_ledger_repository.dart';
import '../espacios/space_providers.dart';
import '../recibos/receipt_providers.dart';
import '../recibos/receipts_field.dart';
import 'data/finance_repository.dart';
import 'loan_providers.dart';
import 'movement_filters.dart';
import 'providers.dart';

/// Detalle de un movimiento: datos, comprobantes (ver / agregar hasta 3),
/// y para ingresos/gastos: editar o eliminar.
Future<void> showMovementDetail(
  BuildContext context, {
  required Transaction tx,
  required String accountName,
  required String currency,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) {
      final h = MediaQuery.sizeOf(ctx).height;
      return SizedBox(
        height: h * 0.88,
        child: _MovementDetailSheet(
          tx: tx,
          accountName: accountName,
          currency: currency,
        ),
      );
    },
  );
}

bool movementCanEdit(Transaction tx) =>
    !movementIsYield(tx) && (tx.kind == 'income' || tx.kind == 'expense');

class _MovementDetailSheet extends ConsumerStatefulWidget {
  const _MovementDetailSheet({
    required this.tx,
    required this.accountName,
    required this.currency,
  });

  final Transaction tx;
  final String accountName;
  final String currency;

  @override
  ConsumerState<_MovementDetailSheet> createState() =>
      _MovementDetailSheetState();
}

class _MovementDetailSheetState extends ConsumerState<_MovementDetailSheet> {
  /// Vacío: al editar desde el detalle las fotos se guardan al instante.
  final List<Uint8List> _pendingReceipts = const [];
  bool _deleting = false;

  Transaction get tx => widget.tx;

  Future<void> _edit() async {
    Navigator.of(context).pop();
    if (!mounted) return;
    await context.push('/movimientos/editar/${tx.id}');
  }

  Future<void> _delete() async {
    if (_deleting) return;
    final linked =
        await ref.read(loanRepositoryProvider).loansForSource(tx.id);
    if (!mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar movimiento'),
        content: Text(
          (tx.transferGroup != null
                  ? 'Se borrarán las dos puntas de la transferencia.'
                  : tx.loanId != null
                      ? 'Si es un cobro o pago, también se revertirá en el préstamo.'
                      : 'Esta acción se puede deshacer unos segundos.') +
              (linked.isEmpty
                  ? ''
                  : '\n\nEste gasto es tu parte de una cuenta '
                      'dividida. Los préstamos ligados '
                      '(${linked.map((l) => l.person).join(', ')}) '
                      'NO se borran: seguirán en Préstamos.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _deleting = true);
    final repo = ref.read(financeRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final DeletedTxBundle? deleted;
    try {
      deleted = await repo.deleteTransactionSmart(tx.id);
    } on FxLedgerException catch (e) {
      if (mounted) setState(() => _deleting = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    } catch (_) {
      if (mounted) setState(() => _deleting = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo eliminar el movimiento.')),
      );
      return;
    }
    if (deleted == null) {
      if (mounted) {
        setState(() => _deleting = false);
        Navigator.of(context).pop();
      }
      return;
    }
    final bundle = deleted;
    ref.invalidate(loansProvider);
    if (!mounted) return;
    Navigator.of(context).pop();

    messenger.clearSnackBars();
    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text(
          bundle.transactions.length > 1
              ? 'Transferencia eliminada'
              : 'Movimiento eliminado',
        ),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () async {
            await repo.restoreDeleted(bundle);
            ref.invalidate(loansProvider);
          },
        ),
      ),
    );
    if (bundle.attachments.isNotEmpty) {
      final receipts = ref.read(receiptRepositoryProvider);
      controller.closed.then((reason) {
        if (reason != SnackBarClosedReason.action) {
          receipts.purgeOrphans();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final when = DateFormat("EEEE d 'de' MMMM y · HH:mm", 'es_BO')
        .format(tx.date.toLocal());
    final title = (tx.note?.trim().isNotEmpty ?? false)
        ? tx.note!.trim()
        : movementKindLabel(tx.kind);
    final income = isIncomeKind(tx.kind);
    final canEdit = movementCanEdit(tx);
    final categories =
        ref.watch(allCategoriesProvider).asData?.value ?? const <Category>[];
    final spaces =
        ref.watch(spacesProvider).asData?.value ?? const <Space>[];
    final categoryName = tx.categoryId == null
        ? null
        : categories
            .where((c) => c.id == tx.categoryId)
            .map((c) => c.name)
            .firstOrNull;
    final spaceName = spaces
        .where((s) => s.id == tx.spaceId)
        .map((s) => s.name)
        .firstOrNull;
    final receipts =
        ref.watch(receiptsOfProvider(tx.id)).value ?? const <Attachment>[];

    return Material(
      color: tokens.cardSurface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: (income ? tokens.income : tokens.expense)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      movementKindLabel(tx.kind),
                      style: TextStyle(
                        color: income ? tokens.income : tokens.expense,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                MoneyText(
                  tx.amount,
                  currency: widget.currency,
                  signed: true,
                  income: income,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                if (movementIsYield(tx)) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Rendimiento calculado: no se edita a mano.',
                    style: TextStyle(
                      color: tokens.mutedText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                _DetailLine(label: 'Cuenta', value: widget.accountName),
                _DetailLine(label: 'Fecha', value: when),
                if (categoryName != null)
                  _DetailLine(label: 'Categoría', value: categoryName),
                if (spaceName != null && spaces.length > 1)
                  _DetailLine(label: 'Espacio', value: spaceName),
                if (tx.note != null &&
                    tx.note!.trim().isNotEmpty &&
                    tx.note!.trim() != title)
                  _DetailLine(label: 'Nota', value: tx.note!.trim()),
                const SizedBox(height: 8),
                ReceiptsField(
                  transactionId: tx.id,
                  pending: _pendingReceipts,
                  onPendingChanged: (_) {},
                ),
                if (receipts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'Tocá una foto para verla en grande.',
                      style: TextStyle(
                        color: tokens.mutedText,
                        fontWeight: FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (canEdit)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _deleting ? null : _edit,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 48),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _deleting ? null : _delete,
                        icon: _deleting
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: tokens.cardSurface,
                                ),
                              )
                            : const Icon(Icons.delete_outline_rounded),
                        label: Text(_deleting ? 'Eliminando…' : 'Eliminar'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(44, 48),
                          backgroundColor: tokens.expense,
                          foregroundColor: tokens.cardSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(
                color: tokens.mutedText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: tokens.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
