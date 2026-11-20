import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import 'agenda_providers.dart';

class AgendaScreen extends ConsumerWidget {
  const AgendaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(agendaUiProvider);
    final events = ref.watch(allEventsProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? AppColors.teal : AppColors.royal;
    final repo = ref.watch(agendaRepositoryProvider);

    final title = switch (ui.view) {
      AgendaViewMode.day => DateFormat("EEEE d 'de' MMMM", 'es_BO')
          .format(ui.selectedDay),
      AgendaViewMode.week => 'Semana del ${DateFormat('d MMM', 'es_BO').format(ui.selectedDay)}',
      AgendaViewMode.month => DateFormat('MMMM yyyy', 'es_BO').format(ui.selectedDay),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('Agenda'),
        actions: [
          IconButton(
            tooltip: 'Buscar en agenda',
            onPressed: () => context.push('/buscar?scope=agenda'),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Probar aviso (30 s)',
            onPressed: () async {
              final n = ref.read(notificationServiceProvider);
              await n.requestPermissions();
              await n.scheduleTest(seconds: 30);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Aviso de prueba en 30 segundos. Puedes bloquear el teléfono.'),
                  ),
                );
              }
            },
            icon: const Icon(Icons.notification_add_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(
          '/agenda/nuevo?day=${ui.selectedDay.toIso8601String()}',
        ),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () {
                        if (ui.view == AgendaViewMode.month) {
                          ref.read(agendaUiProvider.notifier).shiftMonth(-1);
                        } else {
                          ref.read(agendaUiProvider.notifier).shift(
                                ui.view == AgendaViewMode.week ? -7 : -1,
                              );
                        }
                      },
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Text(
                        title[0].toUpperCase() + title.substring(1),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        if (ui.view == AgendaViewMode.month) {
                          ref.read(agendaUiProvider.notifier).shiftMonth(1);
                        } else {
                          ref.read(agendaUiProvider.notifier).shift(
                                ui.view == AgendaViewMode.week ? 7 : 1,
                              );
                        }
                      },
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                SegmentedButton<AgendaViewMode>(
                  segments: const [
                    ButtonSegment(
                      value: AgendaViewMode.day,
                      label: Text('Día'),
                    ),
                    ButtonSegment(
                      value: AgendaViewMode.week,
                      label: Text('Semana'),
                    ),
                    ButtonSegment(
                      value: AgendaViewMode.month,
                      label: Text('Mes'),
                    ),
                  ],
                  selected: {ui.view},
                  onSelectionChanged: (s) =>
                      ref.read(agendaUiProvider.notifier).setView(s.first),
                ),
              ],
            ),
          ),
          if (ui.view == AgendaViewMode.week)
            _WeekStrip(
              selected: ui.selectedDay,
              accent: accent,
              onSelect: (d) =>
                  ref.read(agendaUiProvider.notifier).selectDay(d),
              hasEvents: (d) => events.maybeWhen(
                data: (list) =>
                    repo.eventsForDay(list, d).isNotEmpty,
                orElse: () => false,
              ),
            ),
          if (ui.view == AgendaViewMode.month)
            events.when(
              loading: () => const SizedBox(height: 200),
              error: (e, _) => Text('$e'),
              data: (list) => _MonthGrid(
                month: ui.selectedDay,
                selected: ui.selectedDay,
                accent: accent,
                eventDays: {
                  for (final day in _daysInMonth(ui.selectedDay))
                    if (repo.eventsForDay(list, day).isNotEmpty)
                      DateTime(day.year, day.month, day.day),
                },
                onSelect: (d) {
                  ref.read(agendaUiProvider.notifier).selectDay(d);
                  ref
                      .read(agendaUiProvider.notifier)
                      .setView(AgendaViewMode.day);
                },
              ),
            ),

          Expanded(
            child: events.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (list) {
                final dayEvents = repo.eventsForDay(list, ui.selectedDay);
                if (dayEvents.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'Nada para este día.\nToca + para agregar un evento o tarea.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  itemCount: dayEvents.length,
                  itemBuilder: (context, i) {
                    final e = dayEvents[i];
                    return _EventTile(event: e, accent: accent)
                        .animate()
                        .fadeIn(delay: (40 * i).ms)
                        .slideY(begin: 0.05, end: 0);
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

List<DateTime> _daysInMonth(DateTime month) {
  final first = DateTime(month.year, month.month, 1);
  final last = DateTime(month.year, month.month + 1, 0);
  return [for (var d = first; !d.isAfter(last); d = d.add(const Duration(days: 1))) d];
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.selected,
    required this.accent,
    required this.onSelect,
    required this.hasEvents,
  });

  final DateTime selected;
  final Color accent;
  final ValueChanged<DateTime> onSelect;
  final bool Function(DateTime day) hasEvents;

  @override
  Widget build(BuildContext context) {
    final monday = selected.subtract(Duration(days: selected.weekday - 1));
    final labels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Builder(
                builder: (context) {
                  final day = monday.add(Duration(days: i));
                  final isSelected = day.year == selected.year &&
                      day.month == selected.month &&
                      day.day == selected.day;
                  final today = DateTime.now();
                  final isToday = day.year == today.year &&
                      day.month == today.month &&
                      day.day == today.day;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => onSelect(day),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? accent
                            : (dark
                                ? const Color(0xFF0A3366)
                                : Colors.white),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isToday && !isSelected
                              ? accent.withValues(alpha: 0.5)
                              : Theme.of(context)
                                  .colorScheme
                                  .outline
                                  .withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            labels[i],
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isSelected
                                  ? Colors.white70
                                  : (dark
                                      ? AppColors.inkMutedDark
                                      : AppColors.inkMutedLight),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${day.day}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isSelected
                                  ? Colors.white
                                  : (dark ? Colors.white : AppColors.navy),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: hasEvents(day)
                                  ? (isSelected ? AppColors.cyan : accent)
                                  : Colors.transparent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.accent,
    required this.eventDays,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime selected;
  final Color accent;
  final Set<DateTime> eventDays;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final startOffset = first.weekday - 1; // Monday-based
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              for (final l in ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                Expanded(
                  child: Center(
                    child: Text(
                      l,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: startOffset + daysInMonth,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
            ),
            itemBuilder: (context, index) {
              if (index < startOffset) return const SizedBox.shrink();
              final dayNum = index - startOffset + 1;
              final day = DateTime(month.year, month.month, dayNum);
              final isSelected = day.year == selected.year &&
                  day.month == selected.month &&
                  day.day == selected.day;
              final has = eventDays.contains(day);
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onSelect(day),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? accent
                        : (dark ? const Color(0xFF0A3366) : Colors.white),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNum',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: isSelected
                              ? Colors.white
                              : (dark ? Colors.white : AppColors.navy),
                        ),
                      ),
                      if (has)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.only(top: 2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSelected ? AppColors.cyan : accent,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _EventTile extends ConsumerWidget {
  const _EventTile({required this.event, required this.accent});

  final Event event;
  final Color accent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final time = event.allDay
        ? 'Todo el día'
        : DateFormat('HH:mm').format(event.start.toLocal());
    final badges = <String>[];
    if (event.notifyMinutesBefore != null) {
      final m = event.notifyMinutesBefore!;
      badges.add(
        m >= 1440
            ? 'Aviso ${m ~/ 1440} d antes'
            : m >= 60
                ? 'Aviso ${m ~/ 60} h antes'
                : 'Aviso $m min antes',
      );
    }
    if (event.isImportant) badges.add('Importante');
    if (event.repeat != 'none') {
      badges.add(switch (event.repeat) {
        'daily' => 'Diario',
        'weekdays' => 'Lun–Vie',
        'weekly' => 'Semanal',
        'monthly' => 'Mensual',
        _ => event.repeat,
      });
    }
    if (event.sourceType == 'loan') badges.add('De Préstamos');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: dark ? const Color(0xFF0A3366) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/agenda/${event.id}'),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: event.isImportant
                    ? AppColors.expense.withValues(alpha: 0.45)
                    : Theme.of(context)
                        .colorScheme
                        .outline
                        .withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (event.type == 'task')
                  Checkbox(
                    value: event.done,
                    onChanged: (v) {
                      ref
                          .read(agendaRepositoryProvider)
                          .setDone(event.id, v ?? false);
                    },
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 10, top: 2),
                    child: Icon(
                      Icons.event_rounded,
                      color: accent,
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$time  ${event.title}',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              decoration: event.done
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: dark ? Colors.white : AppColors.navy,
                            ),
                      ),
                      if (badges.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final b in badges)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  b,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
