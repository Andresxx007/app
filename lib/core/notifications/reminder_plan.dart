import '../db/database.dart';

/// Plan de avisos/alarmas (T5): ventana móvil con tope por evento y global.
class ReminderSlot {
  const ReminderSlot({
    required this.event,
    required this.occurrenceIndex,
    required this.fireAt,
    required this.kind,
  });

  final Event event;
  final int occurrenceIndex;
  final DateTime fireAt;
  final ReminderKind kind;
}

enum ReminderKind { notice, alarm }

class ReminderPlanConfig {
  const ReminderPlanConfig({
    this.maxPerEvent = 8,
    this.globalCap = 150,
    this.horizonDays = 60,
  });

  final int maxPerEvent;
  final int globalCap;
  final int horizonDays;
}

/// Calcula ocurrencias locales futuras de un evento (sin plugins).
Iterable<DateTime> eventStarts(
  Event e,
  DateTime from, {
  int days = 60,
  int max = 8,
}) sync* {
  final limit = from.add(Duration(days: days));
  final local = e.start.toLocal();
  var d = DateTime(
    local.year,
    local.month,
    local.day,
    e.allDay ? 9 : local.hour,
    e.allDay ? 0 : local.minute,
  );

  if (e.repeat == 'none') {
    if (d.isAfter(from)) yield d;
    return;
  }

  while (d.isBefore(from.subtract(const Duration(days: 1)))) {
    d = _step(d, e.repeat);
    if (d.isAfter(limit)) return;
  }

  var count = 0;
  while (!d.isAfter(limit) && count < max) {
    final ok = switch (e.repeat) {
      'weekdays' => d.weekday <= 5,
      _ => true,
    };
    if (ok && d.isAfter(from)) {
      yield d;
      count++;
    }
    d = _step(d, e.repeat);
  }
}

DateTime _step(DateTime d, String repeat) => switch (repeat) {
      'daily' || 'weekdays' => d.add(const Duration(days: 1)),
      'weekly' => d.add(const Duration(days: 7)),
      'monthly' => _addMonthsClamped(d, 1),
      _ => d.add(const Duration(days: 3650)),
    };

DateTime _addMonthsClamped(DateTime d, int months) {
  final total = d.month - 1 + months;
  final year = d.year + total ~/ 12;
  final month = total % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = d.day > lastDay ? lastDay : d.day;
  return DateTime(year, month, day, d.hour, d.minute, d.second);
}

/// Construye el plan global ordenado por fecha (avisos + alarmas).
List<ReminderSlot> buildReminderPlan(
  List<Event> events, {
  DateTime? now,
  ReminderPlanConfig config = const ReminderPlanConfig(),
}) {
  final from = now ?? DateTime.now();
  final slots = <ReminderSlot>[];

  for (final e in events) {
    if (e.done) continue;
    final starts = eventStarts(
      e,
      from,
      days: config.horizonDays,
      max: config.maxPerEvent,
    ).toList();

    var occ = 0;
    for (final start in starts) {
      if (occ >= config.maxPerEvent) break;
      if (e.notifyMinutesBefore != null) {
        final noticeAt =
            start.subtract(Duration(minutes: e.notifyMinutesBefore!));
        if (noticeAt.isAfter(from)) {
          slots.add(
            ReminderSlot(
              event: e,
              occurrenceIndex: occ,
              fireAt: noticeAt,
              kind: ReminderKind.notice,
            ),
          );
        }
      }
      if (e.isImportant && start.isAfter(from)) {
        slots.add(
          ReminderSlot(
            event: e,
            occurrenceIndex: occ,
            fireAt: start,
            kind: ReminderKind.alarm,
          ),
        );
      }
      occ++;
    }
  }

  slots.sort((a, b) => a.fireAt.compareTo(b.fireAt));
  if (slots.length <= config.globalCap) return slots;
  return slots.sublist(0, config.globalCap);
}
