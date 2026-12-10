import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/app_form_sheet.dart';
import '../../shared/widgets/visible_text_field.dart';
import '../finanzas/providers.dart';
import 'libreta_providers.dart';

class FiadoDetailScreen extends ConsumerStatefulWidget {
  const FiadoDetailScreen({super.key, required this.tabId});
  final int tabId;

  @override
  ConsumerState<FiadoDetailScreen> createState() => _FiadoDetailScreenState();
}

class _FiadoDetailScreenState extends ConsumerState<FiadoDetailScreen> {
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tabs = ref.watch(openTabsProvider);
    final bal = ref.watch(tabBalanceProvider(widget.tabId));
    final entries = ref.watch(tabEntriesProvider(widget.tabId));
    OpenTab? tab;
    final tabData = tabs.asData?.value;
    if (tabData != null) {
      for (final t in tabData) {
        if (t.id == widget.tabId) {
          tab = t;
          break;
        }
      }
    }

    final balance = bal.asData?.value ?? 0;
    final limit = tab?.limitCents;
    final pct = (limit != null && limit > 0)
        ? (balance / limit).clamp(0.0, 1.5)
        : null;

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(
        title: Text(tab?.name ?? 'Fiado'),
        actions: [
          if (tab != null)
            PopupMenuButton<String>(
              tooltip: 'Opciones',
              onSelected: (v) {
                final t = tab;
                if (t == null) return;
                if (v == 'edit') {
                  _settings(t);
                } else if (v == 'delete') {
                  _deleteTab(t);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'edit',
                  child: Text('Editar fiado'),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Eliminar fiado'),
                ),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: tokens.chipFill,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'Anota lo que te fían en la tienda. Así ves cuánto debes '
              'y cuánto ya pagaste.',
              style: TextStyle(
                color: tokens.mutedText,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            balance <= 0
                ? 'Al día'
                : 'Debes ${Money.format(balance, tab?.currency ?? 'BOB')}',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: balance > 0 ? tokens.expense : tokens.income,
            ),
          ),
          if (tab != null) ...[
            const SizedBox(height: 6),
            Text(
              tab.closingDay == 0
                  ? 'Cierre: último día del mes'
                  : 'Cierre: día ${tab.closingDay}',
              style: TextStyle(color: tokens.mutedText),
            ),
          ],
          if (pct != null && limit != null) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: pct > 1 ? 1 : pct,
              color: pct >= 1 ? tokens.expense : tokens.accent,
              backgroundColor: tokens.chipFill,
            ),
            const SizedBox(height: 6),
            Text(
              '${(pct * 100).round()} % de tu tope ${Money.format(limit, tab?.currency ?? 'BOB')}',
              style: TextStyle(color: tokens.mutedText, fontSize: 13),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _charge,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Me fiaron'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: balance > 0 ? _pay : null,
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Pagar'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: balance > 0 ? _reconcile : null,
            icon: const Icon(Icons.compare_arrows_rounded),
            label: const Text('Cuadrar con la tienda'),
          ),
          const SizedBox(height: 20),
          Text(
            'Movimientos',
            style: TextStyle(fontWeight: FontWeight.w800, color: tokens.text),
          ),
          const SizedBox(height: 8),
          entries.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(loadErrorText),
            data: (rows) {
              if (rows.isEmpty) {
                return Text(
                  'Todavía no anotaste nada. Usa «Me fiaron» cuando te den algo a cuenta.',
                  style: TextStyle(color: tokens.mutedText),
                );
              }
              return Column(
                children: [
                  for (final e in rows)
                    Dismissible(
                      key: ValueKey('entry-${e.id}'),
                      direction: DismissDirection.endToStart,
                      confirmDismiss: (_) async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Borrar anotación'),
                            content: const Text(
                              'Se borrará esta anotación y el movimiento ligado.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancelar'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Borrar'),
                              ),
                            ],
                          ),
                        );
                        return ok == true;
                      },
                      onDismissed: (_) async {
                        await ref
                            .read(libretaRepositoryProvider)
                            .deleteEntry(e.id);
                        ref.invalidate(tabBalanceProvider(widget.tabId));
                        ref.invalidate(fiadoPendingProvider);
                        ref.invalidate(accountsProvider);
                      },
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 16),
                        color: tokens.expense.withValues(alpha: 0.12),
                        child: Icon(
                          Icons.delete_outline_rounded,
                          color: tokens.expense,
                        ),
                      ),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        onTap: () => _editEntry(e, tab?.currency ?? 'BOB'),
                        title: Text(
                          e.description.isEmpty
                              ? (e.kind == 'charge' ? 'Me fiaron' : 'Pagué')
                              : e.description,
                          style: TextStyle(
                            color: tokens.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          '${e.kind == 'charge' ? 'Te fiaron' : 'Pagaste'} · '
                          '${_fmtDay(e.date.toLocal())} · tocar para editar',
                          style: TextStyle(color: tokens.mutedText),
                        ),
                        trailing: Text(
                          '${e.kind == 'charge' ? '+' : '−'} '
                          '${Money.format(e.amountCents, tab?.currency ?? 'BOB')}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: e.kind == 'charge'
                                ? tokens.expense
                                : tokens.income,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _fmtDay(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  Future<void> _settings(OpenTab tab) async {
    final name = TextEditingController(text: tab.name);
    final day = TextEditingController(
      text: tab.closingDay == 0 ? '' : '${tab.closingDay}',
    );
    final limit = TextEditingController(
      text: tab.limitCents == null
          ? ''
          : (tab.limitCents! / 100).toStringAsFixed(2).replaceAll('.', ','),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ajustes del fiado'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VisibleTextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre'),
            ),
            const SizedBox(height: 10),
            VisibleTextField(
              controller: day,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Día de cierre (1–31)',
                hintText: 'Vacío = último del mes',
              ),
            ),
            const SizedBox(height: 10),
            VisibleTextField(
              controller: limit,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Tope (Bs, opcional)',
              ),
            ),
          ],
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
    if (ok == true) {
      try {
        final dayRaw = day.text.trim();
        final limitRaw = limit.text.trim();
        await ref.read(libretaRepositoryProvider).updateTab(
              id: tab.id,
              name: name.text,
              closingDay: dayRaw.isEmpty ? 0 : int.parse(dayRaw),
              limitCents: limitRaw.isEmpty ? null : Money.parse(limitRaw),
              clearLimit: limitRaw.isEmpty,
            );
        ref.invalidate(openTabsProvider);
        ref.invalidate(tabsClosingSoonProvider);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(friendlyError(e))),
          );
        }
      }
    }
    name.dispose();
    day.dispose();
    limit.dispose();
  }

  Future<void> _deleteTab(OpenTab tab) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar fiado'),
        content: Text(
          'Se borrará «${tab.name}» y todas sus anotaciones '
          '(también los movimientos ligados).',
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
    if (ok != true) return;
    try {
      await ref.read(libretaRepositoryProvider).deleteTab(tab.id);
      ref.invalidate(openTabsProvider);
      ref.invalidate(fiadoPendingProvider);
      ref.invalidate(tabsClosingSoonProvider);
      ref.invalidate(accountsProvider);
      if (mounted) context.go('/cuenta/libreta');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    }
  }

  Future<void> _editEntry(TabEntry entry, String currency) async {
    final note = TextEditingController(text: entry.description);
    final amount = TextEditingController(
      text: (entry.amountCents / 100).toStringAsFixed(2).replaceAll('.', ','),
    );
    final result = await showAppFormDialog<String>(
      context: context,
      title: entry.kind == 'charge' ? 'Editar cargo' : 'Editar pago',
      subtitle: 'Deslizá la anotación para borrarla, o editá aquí.',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VisibleTextField(
            controller: note,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Descripción',
              hintText: 'Ej. pan, gaseosa',
            ),
          ),
          const SizedBox(height: 12),
          VisibleTextField(
            controller: amount,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Monto ($currency)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, 'delete'),
          child: Text(
            'Borrar',
            style: TextStyle(color: context.tokens.expense),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, 'cancel'),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, 'save'),
          child: const Text('Guardar'),
        ),
      ],
    );
    try {
      if (result == 'delete') {
        await ref.read(libretaRepositoryProvider).deleteEntry(entry.id);
        ref.invalidate(tabBalanceProvider(widget.tabId));
        ref.invalidate(fiadoPendingProvider);
        ref.invalidate(accountsProvider);
      } else if (result == 'save') {
        await ref.read(libretaRepositoryProvider).updateEntry(
              entryId: entry.id,
              description: note.text,
              amountCents: Money.parse(amount.text),
            );
        ref.invalidate(tabBalanceProvider(widget.tabId));
        ref.invalidate(fiadoPendingProvider);
        ref.invalidate(accountsProvider);
        ref.invalidate(tabEntriesProvider(widget.tabId));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      note.dispose();
      amount.dispose();
    }
  }

  Future<void> _charge() async {
    final amount = TextEditingController();
    final note = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final tokens = ctx.tokens;
        final bottom = MediaQuery.viewInsetsOf(ctx).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Me fiaron',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Anota el monto y qué te dieron a cuenta.',
                style: TextStyle(color: tokens.mutedText),
              ),
              const SizedBox(height: 16),
              VisibleTextField(
                controller: amount,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Monto (Bs)',
                  hintText: '0,00',
                ),
              ),
              const SizedBox(height: 12),
              VisibleTextField(
                controller: note,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: '¿Qué te fiaron?',
                  hintText: 'Ej. pan, gaseosa, 2 kg arroz',
                ),
                onSubmitted: (_) => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Anotar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (ok != true) {
      amount.dispose();
      note.dispose();
      return;
    }
    try {
      await ref.read(libretaRepositoryProvider).addCharge(
            tabId: widget.tabId,
            amountCents: Money.parse(amount.text),
            description: note.text,
            date: DateTime.now(),
          );
      ref.invalidate(tabBalanceProvider(widget.tabId));
      ref.invalidate(fiadoPendingProvider);
      ref.invalidate(tabsClosingSoonProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Fiado anotado')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      amount.dispose();
      note.dispose();
    }
  }

  Future<void> _pay() async {
    final owed = await ref.read(tabBalanceProvider(widget.tabId).future);
    final amount = TextEditingController(
      text: (owed / 100).toStringAsFixed(2).replaceAll('.', ','),
    );
    int? accountId;
    final accounts = await ref.read(accountsProvider.future);
    if (!mounted) {
      amount.dispose();
      return;
    }
    final bob = accounts.where((a) => a.account.currency == 'BOB').toList();
    final withMoney = bob.where((a) => a.balance > 0).toList();
    if (withMoney.isEmpty) {
      amount.dispose();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ninguna cuenta en Bs tiene saldo. Recarga una cuenta antes de pagar.',
          ),
        ),
      );
      return;
    }

    final ok = await showAppFormSheet<bool>(
      context: context,
      title: 'Pagar lo que debo',
      subtitle:
          'Debes ${Money.format(owed, 'BOB')}. Solo verás cuentas con saldo.',
      initialChildSize: 0.62,
      builder: (ctx, scroll) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            int? payCents;
            try {
              payCents = Money.parse(amount.text);
            } catch (_) {
              payCents = null;
            }
            final usable = withMoney
                .where(
                  (a) => payCents == null
                      ? a.balance > 0
                      : a.balance >= payCents,
                )
                .toList();
            if (accountId != null &&
                !usable.any((a) => a.account.id == accountId)) {
              accountId = null;
            }
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
              children: [
                VisibleTextField(
                  controller: amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Monto (Bs)'),
                  onChanged: (_) => setLocal(() {}),
                ),
                const SizedBox(height: 12),
                if (usable.isEmpty)
                  Text(
                    payCents == null || payCents <= 0
                        ? 'Escribe un monto válido.'
                        : 'Ninguna cuenta alcanza para '
                            '${Money.format(payCents, 'BOB')}. Baja el monto.',
                    style: TextStyle(color: ctx.tokens.expense),
                  )
                else
                  DropdownButtonFormField<int>(
                    key: ValueKey('pay-acc-$accountId-${usable.length}'),
                    initialValue: accountId,
                    decoration: const InputDecoration(
                      labelText: 'Desde la cuenta',
                    ),
                    items: [
                      for (final a in usable)
                        DropdownMenuItem(
                          value: a.account.id,
                          child: Text(
                            '${a.account.name} · '
                            '${Money.format(a.balance, 'BOB')}',
                          ),
                        ),
                    ],
                    onChanged: (v) => setLocal(() => accountId = v),
                  ),
              ],
            );
          },
        );
      },
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Pagar'),
        ),
      ],
    );
    if (ok != true) {
      amount.dispose();
      return;
    }
    if (!mounted) {
      amount.dispose();
      return;
    }
    try {
      if (accountId == null) {
        throw StateError('Elige una cuenta con saldo suficiente');
      }
      await ref.read(libretaRepositoryProvider).addPayment(
            tabId: widget.tabId,
            amountCents: Money.parse(amount.text),
            accountId: accountId!,
            date: DateTime.now(),
          );
      ref.invalidate(tabBalanceProvider(widget.tabId));
      ref.invalidate(fiadoPendingProvider);
      ref.invalidate(tabsClosingSoonProvider);
      ref.invalidate(accountsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pago registrado')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      amount.dispose();
    }
  }

  Future<void> _reconcile() async {
    final mine = await ref.read(tabBalanceProvider(widget.tabId).future);
    final theirs = TextEditingController();
    if (!mounted) {
      theirs.dispose();
      return;
    }
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final t = ctx.tokens;
        final bottom = MediaQuery.viewInsetsOf(ctx).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Cuadrar con la tienda',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: t.text,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Tú anotaste ${Money.format(mine, 'BOB')}. ¿Cuánto te cobran?',
                style: TextStyle(color: t.mutedText),
              ),
              const SizedBox(height: 16),
              VisibleTextField(
                controller: theirs,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Cobran (Bs)'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Comparar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (ok != true) {
      theirs.dispose();
      return;
    }
    if (!mounted) {
      theirs.dispose();
      return;
    }
    try {
      final charged = Money.parse(theirs.text);
      final diff = charged - mine;
      final msg = diff == 0
          ? 'Cuadra exacto.'
          : 'Tú anotaste ${Money.format(mine, 'BOB')}, la tienda cobra '
              '${Money.format(charged, 'BOB')}. Diferencia: '
              '${Money.format(diff.abs(), 'BOB')}${diff > 0 ? ' de más' : ' de menos'}.';
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Resultado'),
          content: Text(msg),
          actions: [
            if (diff > 0)
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await ref.read(libretaRepositoryProvider).addCharge(
                        tabId: widget.tabId,
                        amountCents: diff,
                        description: 'Ajuste al cuadrar',
                        date: DateTime.now(),
                      );
                  ref.invalidate(tabBalanceProvider(widget.tabId));
                },
                child: const Text('Anotar la diferencia'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Listo'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      theirs.dispose();
    }
  }
}
