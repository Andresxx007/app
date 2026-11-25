import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/export/movements_csv.dart';
import '../../core/security/lock_timeout.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../dolares/fx_ledger_repository.dart';
import '../espacios/space_filter_bar.dart';
import '../espacios/space_providers.dart';
import '../recibos/receipt_providers.dart';
import 'data/finance_repository.dart';
import 'loan_providers.dart';
import 'movement_filters.dart';
import 'providers.dart';

class MovimientosListScreen extends ConsumerStatefulWidget {
  const MovimientosListScreen({super.key});

  @override
  ConsumerState<MovimientosListScreen> createState() =>
      _MovimientosListScreenState();
}

class _MovimientosListScreenState extends ConsumerState<MovimientosListScreen> {
  String _query = '';
  String? _kindFilter; // null = todos
  int? _accountFilter;
  DateTime? _from;
  DateTime? _to;
  int _visible = 50;

  List<Transaction> _applyFilters(
    List<Transaction> raw,
    Map<int, Account> accMap,
  ) {
    return raw.where((t) {
      final cur = accMap[t.accountId]?.currency ?? 'BOB';
      return movementMatches(
        tx: t,
        query: _query,
        currency: cur,
        from: _from,
        to: _to,
        kindFilter: _kindFilter,
        accountId: _accountFilter,
      );
    }).toList();
  }

  Future<void> _delete(Transaction t) async {
    final repo = ref.read(financeRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final DeletedTxBundle? deleted;
    try {
      deleted = await repo.deleteTransactionSmart(t.id);
    } on FxLedgerException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (deleted == null || !mounted) return;
    final bundle = deleted;

    ref.invalidate(loansProvider);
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
    // Los archivos del recibo se borran cuando ya no se puede deshacer.
    if (bundle.attachments.isNotEmpty) {
      final receipts = ref.read(receiptRepositoryProvider);
      controller.closed.then((reason) {
        if (reason != SnackBarClosedReason.action) {
          receipts.purgeOrphans();
        }
      });
    }
  }

  /// Exporta lo que se ve (mismos filtros) como CSV para Excel.
  Future<void> _exportCsv(
    List<Transaction> raw,
    Map<int, Account> accMap,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final list = _applyFilters(raw, accMap);
    if (list.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No hay movimientos para exportar.')),
      );
      return;
    }
    final cats = {
      for (final c in ref.read(allCategoriesProvider).asData?.value ??
          <Category>[])
        c.id: c.name,
    };
    final spaceNames = {
      for (final s in ref.read(allSpacesProvider).asData?.value ?? <Space>[])
        s.id: s.name,
    };
    const outKinds = {'expense', 'transfer_out', 'loan_out', 'invest_out'};
    final rows = [
      for (final t in list.reversed)
        CsvMovement(
          date: t.date,
          account: accMap[t.accountId]?.name ?? '',
          currency: accMap[t.accountId]?.currency ?? 'BOB',
          kindLabel: movementIsYield(t) ? 'Interés' : movementKindLabel(t.kind),
          category: cats[t.categoryId] ?? '',
          cents: outKinds.contains(t.kind) ? -t.amount : t.amount,
          note: t.note ?? '',
          space: spaceNames[t.spaceId] ?? '',
        ),
    ];
    try {
      final tmp = await getTemporaryDirectory();
      final stamp = DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now());
      final file = File(p.join(tmp.path, 'bitacora_movimientos_$stamp.csv'));
      await file.writeAsBytes(MovementsCsv.bytes(rows), flush: true);
      try {
        await ExternalActivity.run(
          () => SharePlus.instance.share(
            ShareParams(
              files: [XFile(file.path, mimeType: 'text/csv')],
              subject: 'Movimientos Bitácora $stamp',
            ),
          ),
        );
      } finally {
        try {
          await file.delete();
        } catch (_) {}
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo exportar el archivo.')),
      );
    }
  }

  bool _canEdit(Transaction t) =>
      !movementIsYield(t) && (t.kind == 'income' || t.kind == 'expense');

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
    setState(() {
      final day = DateTime(picked.year, picked.month, picked.day);
      if (from) {
        _from = day;
        if (_to != null && _to!.isBefore(day)) _to = day;
      } else {
        _to = day;
        if (_from != null && _from!.isAfter(day)) _from = day;
      }
      _visible = 50;
    });
  }

  @override
  Widget build(BuildContext context) {
    final txs = ref.watch(allTransactionsProvider);
    final accounts = ref.watch(accountsProvider);
    final accMap = {
      for (final b in accounts.asData?.value ?? <AccountBalance>[])
        b.account.id: b.account,
    };
    final tokens = context.tokens;
    final withReceipts =
        ref.watch(transactionsWithReceiptsProvider).value ?? const <int>{};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Movimientos'),
        actions: [
          IconButton(
            tooltip: 'Exportar CSV (con los filtros actuales)',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => _exportCsv(txs.asData?.value ?? const [], accMap),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/movimientos/nuevo?kind=expense'),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SpaceFilterBar(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Buscar por nombre o monto',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
              onChanged: (v) => setState(() {
                _query = v;
                _visible = 50;
              }),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                _FilterChip(
                  label: 'Todos',
                  selected: _kindFilter == null,
                  onTap: () => setState(() {
                    _kindFilter = null;
                    _visible = 50;
                  }),
                ),
                _FilterChip(
                  label: 'Gastos',
                  selected: _kindFilter == 'expense',
                  onTap: () => setState(() {
                    _kindFilter = 'expense';
                    _visible = 50;
                  }),
                ),
                _FilterChip(
                  label: 'Ingresos',
                  selected: _kindFilter == 'income',
                  onTap: () => setState(() {
                    _kindFilter = 'income';
                    _visible = 50;
                  }),
                ),
                _FilterChip(
                  label: 'Transfer.',
                  selected: _kindFilter == 'transfer',
                  onTap: () => setState(() {
                    _kindFilter = 'transfer';
                    _visible = 50;
                  }),
                ),
                _FilterChip(
                  label: 'Préstamos',
                  selected: _kindFilter == 'loan',
                  onTap: () => setState(() {
                    _kindFilter = 'loan';
                    _visible = 50;
                  }),
                ),
                _FilterChip(
                  label: _from == null
                      ? 'Desde'
                      : 'Desde ${DateFormat('d MMM', 'es_BO').format(_from!)}',
                  selected: _from != null,
                  onTap: () => _pickDate(from: true),
                  onClear: _from == null
                      ? null
                      : () => setState(() {
                            _from = null;
                            _visible = 50;
                          }),
                ),
                _FilterChip(
                  label: _to == null
                      ? 'Hasta'
                      : 'Hasta ${DateFormat('d MMM', 'es_BO').format(_to!)}',
                  selected: _to != null,
                  onTap: () => _pickDate(from: false),
                  onClear: _to == null
                      ? null
                      : () => setState(() {
                            _to = null;
                            _visible = 50;
                          }),
                ),
              ],
            ),
          ),
          if ((accounts.asData?.value ?? []).isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Cuenta',
                  isDense: true,
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    isExpanded: true,
                    value: _accountFilter,
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Todas'),
                      ),
                      ...accounts.asData!.value.map(
                        (b) => DropdownMenuItem<int?>(
                          value: b.account.id,
                          child: Text(b.account.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() {
                      _accountFilter = v;
                      _visible = 50;
                    }),
                  ),
                ),
              ),
            ),
          Expanded(
            child: txs.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(
                  'No se pudieron cargar los movimientos',
                  style: TextStyle(
                    color: tokens.mutedText,
                  ),
                ),
              ),
              data: (raw) {
                final list = _applyFilters(raw, accMap);
                if (list.isEmpty) {
                  return const Center(child: Text('Sin movimientos'));
                }
                final show = list.take(_visible).toList();
                final hasMore = list.length > show.length;
                return ListView.separated(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, safeBottom(context) + 88),
                  itemCount: show.length + (hasMore ? 1 : 0),
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, i) {
                    if (hasMore && i == show.length) {
                      return TextButton(
                        onPressed: () =>
                            setState(() => _visible += 50),
                        child: Text(
                          'Ver más (${list.length - show.length})',
                        ),
                      );
                    }
                    final t = show[i];
                    final acc = accMap[t.accountId];
                    final income = isIncomeKind(t.kind);
                    final editable = _canEdit(t);

                    return Dismissible(
                      key: ValueKey('tx-${t.id}'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        color: tokens.expense.withValues(alpha: 0.15),
                        child: Icon(
                          Icons.delete_outline_rounded,
                          color: tokens.expense,
                        ),
                      ),
                      confirmDismiss: (_) async {
                        final linked = await ref
                            .read(loanRepositoryProvider)
                            .loansForSource(t.id);
                        if (!context.mounted) return false;
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Eliminar movimiento'),
                            content: Text(
                              (t.transferGroup != null
                                      ? 'Se borrarán las dos puntas de la transferencia.'
                                      : t.loanId != null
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
                        return ok == true;
                      },
                      onDismissed: (_) => _delete(t),
                      child: ListTile(
                        onTap: () => showMovementDetail(
                          context,
                          tx: t,
                          accountName: acc?.name ?? 'Cuenta',
                          currency: acc?.currency ?? 'BOB',
                        ),
                        onLongPress: editable
                            ? () => context.push('/movimientos/editar/${t.id}')
                            : null,
                        title: Text(
                          t.note?.isNotEmpty == true
                              ? t.note!
                              : movementKindLabel(t.kind),
                        ),
                        subtitle: Text.rich(
                          TextSpan(
                            children: [
                              if (withReceipts.contains(t.id))
                                const WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Padding(
                                    padding: EdgeInsets.only(right: 4),
                                    child: Icon(
                                      Icons.attach_file_rounded,
                                      size: 16,
                                      semanticLabel: 'Tiene recibo',
                                    ),
                                  ),
                                ),
                              TextSpan(
                                text:
                                    '${acc?.name ?? 'Cuenta'} · ${DateFormat('d MMM y · HH:mm', 'es_BO').format(t.date.toLocal())}',
                              ),
                            ],
                          ),
                        ),
                        trailing: MoneyText(
                          t.amount,
                          currency: acc?.currency ?? 'BOB',
                          signed: true,
                          income: income,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InputChip(
        label: Text(label),
        selected: selected,
        onPressed: onTap,
        onDeleted: onClear,
        deleteIcon: onClear == null
            ? null
            : const Icon(Icons.close, size: 16),
      ),
    );
  }
}
