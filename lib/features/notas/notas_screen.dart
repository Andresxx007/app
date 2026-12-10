import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../shared/friendly_error.dart';
import '../../shared/widgets/friendly_empty.dart';
import '../../shared/widgets/responsive.dart';
import '../../shared/widgets/section_search_bar.dart';
import '../../shared/widgets/surface_card.dart';
import 'data/notes_repository.dart';
import 'notes_providers.dart';

class NotasScreen extends ConsumerStatefulWidget {
  const NotasScreen({super.key});

  @override
  ConsumerState<NotasScreen> createState() => _NotasScreenState();
}

class _NotasScreenState extends ConsumerState<NotasScreen> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider);
    final q = _query.text.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notas'),
        actions: [
          IconButton(
            tooltip: 'Escribir',
            onPressed: () async {
              await context.push('/notas/escribir');
              ref.invalidate(notesProvider);
            },
            icon: const Icon(Icons.edit_note_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/notas/dictar');
          ref.invalidate(notesProvider);
        },
        icon: const Icon(Icons.mic_rounded),
        label: const Text('Dictáfono'),
      ),
      body: notes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          if (list.isEmpty) {
            return _Empty(
              onDictate: () async {
                await context.push('/notas/dictar');
                ref.invalidate(notesProvider);
              },
              onWrite: () async {
                await context.push('/notas/escribir');
                ref.invalidate(notesProvider);
              },
            );
          }
          final filtered = q.isEmpty
              ? list
              : list
                  .where((v) => v.note.body.toLowerCase().contains(q))
                  .toList();

          return ListView.builder(
            padding: ScreenPad.paddingOf(context, bottom: 120),
            itemCount: filtered.length + 2,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SectionSearchBar(
                    controller: _query,
                    hint: 'Buscar en mis notas…',
                    onChanged: (_) => setState(() {}),
                  ),
                );
              }
              if (i == 1) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    '${filtered.length} de ${list.length} nota${list.length == 1 ? '' : 's'}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                );
              }
              final view = filtered[i - 2];
              return _NoteCard(
                view: view,
                onTap: () async {
                  await context.push('/notas/dictar?id=${view.note.id}');
                  ref.invalidate(notesProvider);
                },
                onDelete: () async {
                  await ref
                      .read(notesRepositoryProvider)
                      .deleteNote(view.note.id);
                  ref.invalidate(notesProvider);
                },
              )
                  .animate()
                  .fadeIn(delay: (40 * (i - 2)).ms)
                  .slideY(begin: 0.04, end: 0);
            },
          );
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onDictate, required this.onWrite});

  final VoidCallback onDictate;
  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FriendlyEmpty(
          title: 'Tu dictáfono personal',
          message:
              'Habla o escribe. Al guardar, la nota aparece aquí al instante.',
          asset: 'assets/illustrations/empty_notas.jpg',
          icon: Icons.mic_none_rounded,
          actionLabel: 'Abrir dictáfono',
          onAction: onDictate,
        ),
        TextButton.icon(
          onPressed: onWrite,
          icon: const Icon(Icons.edit_note_rounded),
          label: const Text('Escribir nota'),
        ),
      ],
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.view,
    required this.onTap,
    required this.onDelete,
  });

  final NoteView view;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final created = view.note.createdAt.toLocal();
    final when = _relativeDay(created);
    final reminder = view.reminder;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SurfaceCard(
        padding: const EdgeInsets.fromLTRB(14, 14, 4, 12),
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBadge(
              icon: view.hasReminder
                  ? Icons.alarm_rounded
                  : Icons.notes_rounded,
              size: 44,
              iconSize: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    view.note.body,
                    maxLines: 5,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      fontSize: 16,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: context.tokens.text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        when,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (view.hasReminder && reminder != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: context.tokens.chipFill,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.alarm_rounded,
                                size: 14,
                                color: context.tokens.accent,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                DateFormat('d MMM · HH:mm', 'es_BO')
                                    .format(reminder.start.toLocal()),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: context.tokens.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Eliminar',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('¿Eliminar nota?'),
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
                if (ok == true) onDelete();
              },
              icon: Icon(
                Icons.delete_outline_rounded,
                color: context.tokens.mutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _relativeDay(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Hoy · ${DateFormat('HH:mm').format(d)}';
    if (diff == 1) return 'Ayer · ${DateFormat('HH:mm').format(d)}';
    return DateFormat("d MMM · HH:mm", 'es_BO').format(d);
  }
}
