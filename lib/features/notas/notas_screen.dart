import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../shared/widgets/responsive.dart';
import '../../shared/widgets/section_search_bar.dart';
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
    final dark = Theme.of(context).brightness == Brightness.dark;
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
        error: (e, _) => Center(child: Text('$e')),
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
                dark: dark,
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFE8F4F6), Color(0xFFD0E8F0)],
                ),
                border: Border.all(
                  color: AppColors.teal.withValues(alpha: 0.45),
                  width: 2,
                ),
              ),
              child: const Icon(
                Icons.graphic_eq_rounded,
                size: 56,
                color: AppColors.teal,
              ),
            ).animate().fadeIn().scale(begin: const Offset(0.9, 0.9)),
            const SizedBox(height: 22),
            Text(
              'Tu dictáfono personal',
              style: GoogleFonts.fraunces(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Habla o escribe. Al guardar, la nota aparece aquí al instante.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onDictate,
              icon: const Icon(Icons.mic_rounded),
              label: const Text('Abrir dictáfono'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onWrite,
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('Escribir nota'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.view,
    required this.dark,
    required this.onTap,
    required this.onDelete,
  });

  final NoteView view;
  final bool dark;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final created = view.note.createdAt.toLocal();
    final when = _relativeDay(created);
    final reminder = view.reminder;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        elevation: 0,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.line),
              boxShadow: [
                BoxShadow(
                  color: AppColors.teal.withValues(alpha: 0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 4,
                  height: 52,
                  margin: const EdgeInsets.only(right: 12, top: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [AppColors.cyan, AppColors.teal],
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        view.note.body,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          fontSize: 16,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(when,
                              style: Theme.of(context).textTheme.bodySmall),
                          if (view.hasReminder && reminder != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.teal.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.alarm_rounded,
                                      size: 14, color: AppColors.tealDark),
                                  const SizedBox(width: 4),
                                  Text(
                                    DateFormat('d MMM · HH:mm', 'es_BO')
                                        .format(reminder.start.toLocal()),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.tealDark,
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
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.inkMutedLight,
                  ),
                ),
              ],
            ),
          ),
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
