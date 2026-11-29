import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/icons/category_icons.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../finanzas/providers.dart';
import '../../shared/friendly_error.dart';

class CategoriasScreen extends ConsumerWidget {
  const CategoriasScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(allCategoriesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Categorías')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAdd(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva'),
      ),
      body: cats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          final expense =
              list.where((c) => c.kind == 'expense').toList(growable: false);
          final income =
              list.where((c) => c.kind == 'income').toList(growable: false);

          return ListView(
            padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context, extra: 88)),
            children: [
              Text(
                'Organiza tus movimientos con categorías e iconos. '
                'Las predeterminadas también puedes archivarlas si no las usas.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.tokens.mutedText,
                    ),
              ),
              const SizedBox(height: 20),
              _Section(
                title: 'Gastos',
                icon: Icons.shopping_bag_outlined,
                color: context.tokens.expense,
                categories: expense,
                onArchive: (c) => _archive(context, ref, c),
              ),
              const SizedBox(height: 24),
              _Section(
                title: 'Ingresos',
                icon: Icons.savings_outlined,
                color: context.tokens.income,
                categories: income,
                onArchive: (c) => _archive(context, ref, c),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _archive(
    BuildContext context,
    WidgetRef ref,
    Category cat,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Archivar categoría'),
        content: Text(
          '¿Archivar “${cat.name}”? No aparecerá al registrar movimientos.',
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
    if (ok != true || !context.mounted) return;
    await ref.read(financeRepositoryProvider).archiveCategory(cat.id);
    ref.invalidate(allCategoriesProvider);
    ref.invalidate(categoriesProvider('expense'));
    ref.invalidate(categoriesProvider('income'));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('“${cat.name}” archivada')),
    );
  }

  Future<void> _openAdd(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    var kind = 'expense';
    var icon = CategoryIconCatalog.all.first;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final bottom = MediaQuery.viewInsetsOf(ctx).bottom;
        final pad = MediaQuery.paddingOf(ctx).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom + pad),
          child: StatefulBuilder(
            builder: (context, setLocal) {
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Nueva categoría',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.tokens.text,
                          ),
                    ),
                    const SizedBox(height: 16),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'expense',
                          label: Text('Gasto'),
                          icon: Icon(Icons.remove_circle_outline),
                        ),
                        ButtonSegment(
                          value: 'income',
                          label: Text('Ingreso'),
                          icon: Icon(Icons.add_circle_outline),
                        ),
                      ],
                      selected: {kind},
                      onSelectionChanged: (s) =>
                          setLocal(() => kind = s.first),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: name,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: 'Nombre',
                        hintText: 'Ej. Mascotas, Freelance…',
                        prefixIcon: Icon(icon, color: context.tokens.text),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Elige un icono',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: context.tokens.text,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 220,
                      child: GridView.builder(
                        itemCount: CategoryIconCatalog.all.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 6,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                        ),
                        itemBuilder: (context, i) {
                          final ic = CategoryIconCatalog.all[i];
                          final selected = ic.codePoint == icon.codePoint;
                          return Material(
                            color: selected
                                ? context.tokens.accent
                                : context.tokens.chipFill,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => setLocal(() => icon = ic),
                              child: Icon(
                                ic,
                                color: selected
                                    ? context.tokens.onAccent
                                    : context.tokens.text,
                                size: 22,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Guardar'),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );

    if (ok != true || !context.mounted) {
      name.dispose();
      return;
    }

    try {
      await ref.read(financeRepositoryProvider).createCategory(
            name: name.text,
            kind: kind,
            iconCode: icon.codePoint,
          );
      ref.invalidate(allCategoriesProvider);
      ref.invalidate(categoriesProvider('expense'));
      ref.invalidate(categoriesProvider('income'));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Categoría creada')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    }
    name.dispose();
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.color,
    required this.categories,
    required this.onArchive,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<Category> categories;
  final void Function(Category) onArchive;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                color: context.tokens.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (categories.isEmpty)
          Text(
            'Sin categorías activas.',
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else
          ...categories.map(
            (c) {
              final ic = CategoryIconCatalog.resolve(
                CategoryIconRef(
                  name: c.name,
                  kind: c.kind,
                  iconCode: c.iconCode,
                ),
              );
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: context.tokens.cardBorder),
                ),
                child: ListTile(
                  leading: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(ic, color: color),
                  ),
                  title: Text(
                    c.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: IconButton(
                    tooltip: 'Archivar',
                    onPressed: () => onArchive(c),
                    icon: const Icon(Icons.archive_outlined),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
