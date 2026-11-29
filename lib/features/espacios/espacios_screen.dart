import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'space_providers.dart';
import 'space_repository.dart';
import '../../shared/friendly_error.dart';

/// Administra los espacios: etiquetas para separar «Personal» de un negocio.
class EspaciosScreen extends ConsumerWidget {
  const EspaciosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(spaceUsageProvider);
    final t = context.tokens;

    return Scaffold(
      appBar: AppBar(title: const Text('Espacios')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _askName(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo espacio'),
      ),
      body: usage.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          final active = list.where((u) => !u.space.archived).toList();
          final archived = list.where((u) => u.space.archived).toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              safeBottom(context, extra: 88),
            ),
            children: [
              Text(
                'Un espacio es una etiqueta para separar, por ejemplo, tu dinero '
                'personal del de un negocio. Tus cuentas siguen siendo las mismas.',
                style: TextStyle(color: t.mutedText),
              ),
              const SizedBox(height: 16),
              for (final u in active) _SpaceTile(usage: u),
              if (archived.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Archivados',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: t.text,
                  ),
                ),
                const SizedBox(height: 8),
                for (final u in archived) _SpaceTile(usage: u),
              ],
            ],
          );
        },
      ),
    );
  }
}

Future<void> _askName(
  BuildContext context,
  WidgetRef ref, {
  SpaceUsage? existing,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _SpaceNameDialog(existing: existing),
  );
  if (ok == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(existing == null ? 'Espacio creado' : 'Nombre cambiado'),
      ),
    );
  }
}

class _SpaceNameDialog extends ConsumerStatefulWidget {
  const _SpaceNameDialog({this.existing});

  final SpaceUsage? existing;

  @override
  ConsumerState<_SpaceNameDialog> createState() => _SpaceNameDialogState();
}

class _SpaceNameDialogState extends ConsumerState<_SpaceNameDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.existing?.space.name ?? '');
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = ref.read(spaceRepositoryProvider);
    try {
      final existing = widget.existing;
      if (existing == null) {
        await repo.create(_ctrl.text);
      } else {
        await repo.rename(existing.space.id, _ctrl.text);
      }
      if (mounted) Navigator.pop(context, true);
    } on SpaceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Nuevo espacio' : 'Cambiar nombre'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: 'Nombre',
          hintText: 'Ej. Pris Studio, Fortis…',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}
class _SpaceTile extends ConsumerWidget {
  const _SpaceTile({required this.usage});

  final SpaceUsage usage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final s = usage.space;
    final subtitle = usage.isPersonal
        ? 'Espacio por defecto · ${_count(usage)}'
        : _count(usage);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.cardBorder),
      ),
      child: ListTile(
        minVerticalPadding: 12,
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: t.chipFill,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            usage.isPersonal ? Icons.person_outline_rounded : Icons.folder_outlined,
            color: t.accent,
          ),
        ),
        title: Text(
          s.name,
          style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
        ),
        subtitle: Text(subtitle, style: TextStyle(color: t.mutedText)),
        trailing: usage.isPersonal
            ? null
            : PopupMenuButton<String>(
                tooltip: 'Opciones de ${s.name}',
                onSelected: (v) => _onAction(context, ref, v),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'rename',
                    child: Text('Cambiar nombre'),
                  ),
                  PopupMenuItem(
                    value: s.archived ? 'unarchive' : 'archive',
                    child: Text(s.archived ? 'Volver a usar' : 'Archivar'),
                  ),
                  if (!usage.isUsed)
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Eliminar'),
                    ),
                ],
              ),
      ),
    );
  }

  String _count(SpaceUsage u) {
    final m = u.movements;
    if (m == 0 && u.recurring == 0) return 'Sin movimientos';
    final parts = <String>[
      if (m > 0) '$m ${m == 1 ? 'movimiento' : 'movimientos'}',
      if (u.recurring > 0)
        '${u.recurring} ${u.recurring == 1 ? 'recurrente' : 'recurrentes'}',
    ];
    return parts.join(' · ');
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    String action,
  ) async {
    final repo = ref.read(spaceRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      switch (action) {
        case 'rename':
          await _askName(context, ref, existing: usage);
        case 'archive':
          await repo.archive(usage.space.id);
          if (ref.read(activeSpaceProvider) == usage.space.id) {
            await ref.read(activeSpaceProvider.notifier).set(null);
          }
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Archivado. Sus movimientos se quedan donde están.'),
            ),
          );
        case 'unarchive':
          await repo.unarchive(usage.space.id);
        case 'delete':
          final sure = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('Eliminar «${usage.space.name}»'),
              content: const Text(
                'Solo se elimina si no tiene movimientos. Esto no se puede '
                'deshacer.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  key: const ValueKey('espacio-confirmar-eliminar'),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Eliminar'),
                ),
              ],
            ),
          );
          if (sure != true) return;
          final done = await repo.deleteIfUnused(usage.space.id);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                done
                    ? 'Espacio eliminado'
                    : 'Tiene movimientos: se puede archivar, no eliminar.',
              ),
            ),
          );
      }
    } on SpaceException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}
