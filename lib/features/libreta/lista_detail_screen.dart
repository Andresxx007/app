import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../core/share/text_share.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/app_form_sheet.dart';
import '../../shared/widgets/visible_text_field.dart';
import '../finanzas/providers.dart';
import 'libreta_providers.dart';

class ListaDetailScreen extends ConsumerStatefulWidget {
  const ListaDetailScreen({super.key, required this.listId});
  final int listId;

  @override
  ConsumerState<ListaDetailScreen> createState() => _ListaDetailScreenState();
}

class _ListaDetailScreenState extends ConsumerState<ListaDetailScreen> {
  final _add = TextEditingController();
  final _addFocus = FocusNode();

  @override
  void dispose() {
    _add.dispose();
    _addFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final lists = ref.watch(shoppingListsProvider);
    final items = ref.watch(listItemsProvider(widget.listId));
    ShoppingList? list;
    final listData = lists.asData?.value;
    if (listData != null) {
      for (final l in listData) {
        if (l.id == widget.listId) {
          list = l;
          break;
        }
      }
    }
    final open = list?.status == 'open';

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(
        title: Text(list?.name ?? 'Lista'),
        actions: [
          IconButton(
            tooltip: 'Compartir',
            onPressed: () => _share(items.asData?.value ?? const []),
            icon: const Icon(Icons.ios_share_rounded),
          ),
          if (list != null)
            PopupMenuButton<String>(
              onSelected: (v) {
                final l = list;
                if (l != null) _menu(v, l);
              },
              itemBuilder: (ctx) {
                final l = list!;
                return [
                  const PopupMenuItem(
                    value: 'rename',
                    child: Text('Renombrar'),
                  ),
                  PopupMenuItem(
                    value: 'template',
                    child: Text(
                      l.isTemplate
                          ? 'Quitar de plantillas'
                          : 'Guardar como plantilla',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'reuse',
                    child: Text('Usar de nuevo'),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Eliminar lista'),
                  ),
                ];
              },
            ),
          if (open)
            TextButton(
              onPressed: () => context.push(
                '/cuenta/libreta/lista/${widget.listId}/terminar',
              ),
              child: const Text('Terminé'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: items.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(loadErrorText)),
              data: (rows) {
                if (rows.isEmpty) {
                  return _EmptyAnotar(
                    onStart: () => _addFocus.requestFocus(),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final it = rows[i];
                    return Dismissible(
                      key: ValueKey(it.id),
                      direction: DismissDirection.endToStart,
                      confirmDismiss: (_) async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Borrar anotación'),
                            content: Text('¿Borrar «${it.label}»?'),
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
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(
                          color: tokens.expense.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.delete_outline_rounded,
                          color: tokens.expense,
                        ),
                      ),
                      onDismissed: (_) => ref
                          .read(libretaRepositoryProvider)
                          .deleteItem(it.id),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Material(
                          color: tokens.cardSurface,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _editItem(it),
                            onLongPress: () => _editItem(it),
                            child: CheckboxListTile(
                              controlAffinity:
                                  ListTileControlAffinity.leading,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              value: it.checked,
                              onChanged: open
                                  ? (v) => ref
                                      .read(libretaRepositoryProvider)
                                      .toggleItem(it.id, v ?? false)
                                  : null,
                              title: Text(
                                it.label,
                                style: TextStyle(
                                  decoration: it.checked
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: tokens.text,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 16,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (open)
            Material(
              elevation: 8,
              color: tokens.cardSurface,
              shadowColor: tokens.text.withValues(alpha: 0.18),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: VisibleTextField(
                          controller: _add,
                          focusNode: _addFocus,
                          autofocus: true,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            hintText: 'Anotar…',
                            helperText: 'Como un bloc: una cosa por línea',
                            helperStyle: TextStyle(
                              color: tokens.mutedText,
                              fontSize: 12,
                            ),
                            prefixIcon: Icon(
                              Icons.edit_note_rounded,
                              color: tokens.accent,
                            ),
                          ),
                          onSubmitted: (_) => _addItem(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: _addItem,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(52, 52),
                          padding: const EdgeInsets.all(14),
                        ),
                        child: const Icon(Icons.add_rounded, size: 26),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _addItem() async {
    final raw = _add.text.trim();
    if (raw.isEmpty) return;
    try {
      await ref.read(libretaRepositoryProvider).addItem(
            listId: widget.listId,
            text: raw,
          );
      _add.clear();
      if (mounted) _addFocus.requestFocus();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    }
  }

  Future<void> _editItem(ListItem it) async {
    final label = TextEditingController(text: it.label);
    final result = await showAppFormDialog<String>(
      context: context,
      title: 'Editar nota',
      subtitle: 'Como un bloc: solo el texto.',
      content: VisibleTextField(
        controller: label,
        autofocus: true,
        maxLines: 4,
        minLines: 2,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Texto',
          hintText: 'Ej. pan, leche, jabón',
        ),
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
        await ref.read(libretaRepositoryProvider).deleteItem(it.id);
      } else if (result == 'save') {
        final text = label.text.trim();
        if (text.isEmpty) {
          await ref.read(libretaRepositoryProvider).deleteItem(it.id);
        } else {
          await ref.read(libretaRepositoryProvider).updateItem(
                itemId: it.id,
                label: text,
                qty: null,
                unit: null,
                clearPrice: true,
              );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      label.dispose();
    }
  }

  Future<void> _menu(String action, ShoppingList list) async {
    final repo = ref.read(libretaRepositoryProvider);
    try {
      if (action == 'rename') {
        await _renameList(list);
      } else if (action == 'template') {
        await repo.markListAsTemplate(list.id, !list.isTemplate);
      } else if (action == 'reuse') {
        final id = await repo.reuseAsNewList(list.id);
        if (mounted) context.push('/cuenta/libreta/lista/$id');
      } else if (action == 'delete') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Eliminar lista'),
            content: Text(
              'Se borrará «${list.name}» y todas sus anotaciones.',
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
        if (ok == true) {
          await repo.deleteList(list.id);
          if (mounted) context.go('/cuenta/libreta');
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    }
  }

  Future<void> _renameList(ShoppingList list) async {
    final ctrl = TextEditingController(text: list.name);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Renombrar lista'),
        content: VisibleTextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nombre'),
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
      await ref.read(libretaRepositoryProvider).renameList(list.id, ctrl.text);
      ref.invalidate(shoppingListsProvider);
    }
    ctrl.dispose();
  }

  Future<void> _share(List<ListItem> items) async {
    String name = 'Lista';
    final listData = ref.read(shoppingListsProvider).asData?.value;
    if (listData != null) {
      for (final l in listData) {
        if (l.id == widget.listId) {
          name = l.name;
          break;
        }
      }
    }
    final buf = StringBuffer('$name\n');
    for (final it in items) {
      buf.writeln('${it.checked ? '☑' : '☐'} ${it.label}');
    }
    await ref.read(textSharerProvider).share(buf.toString(), subject: name);
  }
}

class _EmptyAnotar extends StatelessWidget {
  const _EmptyAnotar({required this.onStart});
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notes_rounded, size: 48, color: tokens.mutedText),
            const SizedBox(height: 12),
            Text(
              'Tu bloc está vacío',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: tokens.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Anota abajo lo que vas a comprar. Toca una línea para editarla '
              'y desliza para borrar.',
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.mutedText),
            ),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: onStart,
              child: const Text('Escribir la primera'),
            ),
          ],
        ),
      ),
    );
  }
}

class TerminarListaScreen extends ConsumerStatefulWidget {
  const TerminarListaScreen({super.key, required this.listId});
  final int listId;

  @override
  ConsumerState<TerminarListaScreen> createState() =>
      _TerminarListaScreenState();
}

class _TerminarListaScreenState extends ConsumerState<TerminarListaScreen> {
  final _total = TextEditingController();
  var _paidNow = true;
  int? _accountId;
  int? _tabId;

  @override
  void dispose() {
    _total.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final accounts = ref.watch(accountsProvider);
    final tabs = ref.watch(openTabsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Terminé la compra')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            '¿Cómo la pagaste?',
            style: TextStyle(fontWeight: FontWeight.w800, color: tokens.text),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('La pagué ahora'),
            leading: Icon(
              _paidNow
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: _paidNow ? tokens.accent : tokens.mutedText,
            ),
            onTap: () => setState(() => _paidNow = true),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Me la fiaron'),
            leading: Icon(
              !_paidNow
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: !_paidNow ? tokens.accent : tokens.mutedText,
            ),
            onTap: () => setState(() => _paidNow = false),
          ),
          const SizedBox(height: 12),
          VisibleTextField(
            controller: _total,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Total real (Bs)',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          if (_paidNow)
            accounts.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (list) {
                final bob = list
                    .where((a) => a.account.currency == 'BOB')
                    .toList();
                int? needed;
                try {
                  needed = Money.parse(_total.text);
                } catch (_) {
                  needed = null;
                }
                final usable = bob
                    .where(
                      (a) => needed == null
                          ? a.balance > 0
                          : a.balance >= needed,
                    )
                    .toList();
                if (usable.isEmpty) {
                  return Text(
                    needed == null || needed <= 0
                        ? 'No hay cuentas en Bs con saldo para pagar.'
                        : 'Ninguna cuenta tiene ${Money.format(needed, 'BOB')} '
                            'disponibles. Elige un monto menor o recarga una cuenta.',
                    style: TextStyle(color: tokens.expense),
                  );
                }
                if (_accountId != null &&
                    !usable.any((a) => a.account.id == _accountId)) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _accountId = null);
                  });
                }
                return DropdownButtonFormField<int>(
                  key: ValueKey('acc-$_accountId-${usable.length}'),
                  initialValue: _accountId,
                  decoration: const InputDecoration(
                    labelText: 'Cuenta (con saldo suficiente)',
                  ),
                  items: [
                    for (final a in usable)
                      DropdownMenuItem(
                        value: a.account.id,
                        child: Text(
                          '${a.account.name} · ${Money.format(a.balance, 'BOB')}',
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _accountId = v),
                );
              },
            )
          else
            tabs.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (list) => DropdownButtonFormField<int>(
                key: ValueKey('tab-$_tabId'),
                initialValue: _tabId,
                decoration: const InputDecoration(labelText: 'Fiado'),
                items: [
                  for (final t in list)
                    DropdownMenuItem(value: t.id, child: Text(t.name)),
                ],
                onChanged: (v) => setState(() => _tabId = v),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _save,
            child: const Text('Registrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    try {
      final cents = Money.parse(_total.text);
      await ref.read(libretaRepositoryProvider).finishListPurchase(
            listId: widget.listId,
            totalCents: cents,
            paidNow: _paidNow,
            accountId: _accountId,
            tabId: _tabId,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _paidNow ? 'Gasto registrado' : 'Cargo anotado en el fiado',
            ),
          ),
        );
        context.go('/cuenta/libreta');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    }
  }
}
