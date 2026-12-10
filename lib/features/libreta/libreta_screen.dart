import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/friendly_empty.dart';
import '../../shared/widgets/surface_card.dart';
import '../../shared/widgets/visible_text_field.dart';
import 'libreta_providers.dart';

/// Hub Listas | Fiados (1.11).
class LibretaScreen extends ConsumerStatefulWidget {
  const LibretaScreen({super.key});

  @override
  ConsumerState<LibretaScreen> createState() => _LibretaScreenState();
}

class _LibretaScreenState extends ConsumerState<LibretaScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(
        title: const Text('Libreta'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Listas'),
            Tab(text: 'Fiados'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (_tabs.index == 0) {
            _newList();
          } else {
            _newTab();
          }
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(_tabs.index == 0 ? 'Nueva lista' : 'Nueva cuenta'),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _ListsTab(onOpen: (id) => context.push('/cuenta/libreta/lista/$id')),
          _TabsTab(onOpen: (id) => context.push('/cuenta/libreta/fiado/$id')),
        ],
      ),
    );
  }

  Future<void> _newList() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva lista'),
        content: VisibleTextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nombre',
            hintText: 'Ej. Mercado de la semana',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        final id = await ref
            .read(libretaRepositoryProvider)
            .createList(name: ctrl.text);
        if (mounted) context.push('/cuenta/libreta/lista/$id');
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(friendlyError(e))),
          );
        }
      }
    }
    ctrl.dispose();
  }

  Future<void> _newTab() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva cuenta de fiado'),
        content: VisibleTextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Tienda o persona',
            hintText: 'Ej. Doña Rosa',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Crear'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        final id = await ref.read(libretaRepositoryProvider).createTab(
              name: name.text,
              currency: 'BOB',
              closingDay: 0,
            );
        if (mounted) context.push('/cuenta/libreta/fiado/$id');
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(friendlyError(e))),
          );
        }
      }
    }
    name.dispose();
  }
}

class _ListsTab extends ConsumerWidget {
  const _ListsTab({required this.onOpen});
  final void Function(int id) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final lists = ref.watch(shoppingListsProvider);
    return lists.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text(loadErrorText)),
      data: (items) {
        if (items.isEmpty) {
          return FriendlyEmpty(
            title: 'Sin listas todavía',
            message:
                'Anota lo que vas a comprar. Toca «Nueva lista» para empezar.',
            icon: Icons.checklist_rounded,
            asset: 'assets/illustrations/empty_listas.jpg',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final l = items[i];
            final open = l.status != 'done';
            return FadeSlideIn(
              index: i,
              child: Dismissible(
                key: ValueKey('lista-${l.id}'),
                direction: DismissDirection.endToStart,
                confirmDismiss: (_) => _confirmDeleteList(context, ref, l.name),
                onDismissed: (_) async {
                  await ref.read(libretaRepositoryProvider).deleteList(l.id);
                },
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: tokens.expense.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    color: tokens.expense,
                  ),
                ),
                child: SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  onTap: () => onOpen(l.id),
                  child: Row(
                    children: [
                      IconBadge(
                        icon: open
                            ? Icons.shopping_basket_outlined
                            : Icons.check_circle_outline_rounded,
                        color: open ? tokens.accent : tokens.income,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: tokens.text,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (l.isTemplate) 'Plantilla',
                                if (open) 'Abierta' else 'Terminada',
                              ].join(' · '),
                              style: TextStyle(color: tokens.mutedText),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Opciones',
                        onSelected: (v) async {
                          if (v == 'open') {
                            onOpen(l.id);
                          } else if (v == 'rename') {
                            await _renameList(context, ref, l.id, l.name);
                          } else if (v == 'delete') {
                            final ok =
                                await _confirmDeleteList(context, ref, l.name);
                            if (ok == true) {
                              await ref
                                  .read(libretaRepositoryProvider)
                                  .deleteList(l.id);
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'open', child: Text('Abrir')),
                          PopupMenuItem(
                            value: 'rename',
                            child: Text('Renombrar'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Eliminar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _TabsTab extends ConsumerWidget {
  const _TabsTab({required this.onOpen});
  final void Function(int id) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final tabs = ref.watch(openTabsProvider);
    return tabs.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text(loadErrorText)),
      data: (items) {
        if (items.isEmpty) {
          return FriendlyEmpty(
            title: 'Sin fiados',
            message:
                'Aquí van las tiendas o personas que te fían. '
                'Anota lo que te dan a cuenta y luego págalo.',
            icon: Icons.storefront_outlined,
            asset: 'assets/illustrations/empty_fiados.jpg',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final t = items[i];
            final bal = ref.watch(tabBalanceProvider(t.id));
            final cents = bal.asData?.value ?? 0;
            return FadeSlideIn(
              index: i,
              child: Dismissible(
                key: ValueKey('fiado-${t.id}'),
                direction: DismissDirection.endToStart,
                confirmDismiss: (_) =>
                    _confirmDeleteFiado(context, ref, t.name),
                onDismissed: (_) async {
                  await ref.read(libretaRepositoryProvider).deleteTab(t.id);
                  ref.invalidate(fiadoPendingProvider);
                  ref.invalidate(tabsClosingSoonProvider);
                },
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: tokens.expense.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(
                    Icons.delete_outline_rounded,
                    color: tokens.expense,
                  ),
                ),
                child: SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  onTap: () => onOpen(t.id),
                  child: Row(
                    children: [
                      IconBadge(
                        icon: Icons.storefront_rounded,
                        color: cents > 0 ? tokens.expense : tokens.income,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: tokens.text,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              cents <= 0
                                  ? 'Al día'
                                  : 'Debes ${Money.format(cents, t.currency)}',
                              style: TextStyle(
                                color: cents > 0
                                    ? tokens.expense
                                    : tokens.mutedText,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Opciones',
                        onSelected: (v) async {
                          if (v == 'open') {
                            onOpen(t.id);
                          } else if (v == 'rename') {
                            await _renameFiado(context, ref, t);
                          } else if (v == 'delete') {
                            final ok = await _confirmDeleteFiado(
                              context,
                              ref,
                              t.name,
                            );
                            if (ok == true) {
                              await ref
                                  .read(libretaRepositoryProvider)
                                  .deleteTab(t.id);
                              ref.invalidate(fiadoPendingProvider);
                              ref.invalidate(tabsClosingSoonProvider);
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'open', child: Text('Abrir')),
                          PopupMenuItem(
                            value: 'rename',
                            child: Text('Renombrar'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Eliminar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

Future<bool?> _confirmDeleteList(
  BuildContext context,
  WidgetRef ref,
  String name,
) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Eliminar lista'),
      content: Text('Se borrará «$name» y todas sus anotaciones.'),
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
}

Future<void> _renameList(
  BuildContext context,
  WidgetRef ref,
  int id,
  String current,
) async {
  final ctrl = TextEditingController(text: current);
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
    await ref.read(libretaRepositoryProvider).renameList(id, ctrl.text);
  }
  ctrl.dispose();
}

Future<bool?> _confirmDeleteFiado(
  BuildContext context,
  WidgetRef ref,
  String name,
) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Eliminar fiado'),
      content: Text(
        'Se borrará «$name» y todas sus anotaciones '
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
}

Future<void> _renameFiado(
  BuildContext context,
  WidgetRef ref,
  OpenTab tab,
) async {
  final ctrl = TextEditingController(text: tab.name);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Renombrar fiado'),
      content: VisibleTextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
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
    await ref.read(libretaRepositoryProvider).updateTab(
          id: tab.id,
          name: ctrl.text,
        );
    ref.invalidate(openTabsProvider);
  }
  ctrl.dispose();
}
