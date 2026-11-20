import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/notifications/alarm_service.dart';
import '../../../core/notifications/notification_service.dart';

class AgendaRepository {
  AgendaRepository(this._db, this._notifications, this._alarms);

  final AppDatabase _db;
  final NotificationService _notifications;
  final AlarmService _alarms;

  Stream<List<Event>> watchEvents() {
    return (_db.select(_db.events)
          ..orderBy([(e) => OrderingTerm.asc(e.start)]))
        .watch();
  }

  Future<Event?> getEvent(int id) {
    return (_db.select(_db.events)..where((e) => e.id.equals(id)))
        .getSingleOrNull();
  }

  Future<void> _scheduleSideEffects(Event event) async {
    await _notifications.requestPermissions();
    await _alarms.requestPermissions();
    await _notifications.scheduleForEvent(event);
    await _alarms.scheduleForEvent(event);
  }

  Future<void> _cancelSideEffects(int id) async {
    await _notifications.cancelForEvent(id);
    await _alarms.cancelForEvent(id);
  }

  Future<int> createEvent({
    required String title,
    required String type,
    required DateTime start,
    DateTime? end,
    bool allDay = false,
    String? notes,
    int? notifyMinutesBefore,
    bool isImportant = false,
    String repeat = 'none',
    String? sourceType,
    int? sourceId,
  }) async {
    final id = await _db.into(_db.events).insert(
          EventsCompanion.insert(
            title: title,
            type: type,
            start: start.toUtc(),
            end: Value(end?.toUtc()),
            allDay: Value(allDay),
            notes: Value(notes),
            notifyMinutesBefore: Value(notifyMinutesBefore),
            isImportant: Value(isImportant),
            repeat: Value(repeat),
            sourceType: Value(sourceType),
            sourceId: Value(sourceId),
          ),
        );
    final event = await getEvent(id);
    if (event != null) await _scheduleSideEffects(event);
    return id;
  }

  Future<void> updateEvent({
    required int id,
    required String title,
    required String type,
    required DateTime start,
    DateTime? end,
    bool allDay = false,
    String? notes,
    int? notifyMinutesBefore,
    bool isImportant = false,
    String repeat = 'none',
    bool clearNotify = false,
  }) async {
    await (_db.update(_db.events)..where((e) => e.id.equals(id))).write(
      EventsCompanion(
        title: Value(title),
        type: Value(type),
        start: Value(start.toUtc()),
        end: Value(end?.toUtc()),
        allDay: Value(allDay),
        notes: Value(notes),
        notifyMinutesBefore: clearNotify
            ? const Value(null)
            : Value(notifyMinutesBefore),
        isImportant: Value(isImportant),
        repeat: Value(repeat),
      ),
    );
    final event = await getEvent(id);
    if (event != null) await _scheduleSideEffects(event);
  }

  Future<void> setDone(int id, bool done) async {
    await (_db.update(_db.events)..where((e) => e.id.equals(id))).write(
      EventsCompanion(done: Value(done)),
    );
    final event = await getEvent(id);
    if (event == null) return;
    if (done) {
      await _cancelSideEffects(id);
    } else {
      await _scheduleSideEffects(event);
    }
  }

  Future<void> deleteEvent(int id) async {
    await _cancelSideEffects(id);
    await (_db.delete(_db.events)..where((e) => e.id.equals(id))).go();
  }

  Future<void> rescheduleAllUpcoming() async {
    final now = DateTime.now().toUtc().subtract(const Duration(days: 1));
    final events = await (_db.select(_db.events)
          ..where((e) => e.done.equals(false))
          ..where((e) => e.start.isBiggerOrEqualValue(now)))
        .get();
    final recurring = await (_db.select(_db.events)
          ..where((e) => e.done.equals(false))
          ..where((e) => e.repeat.isNotValue('none')))
        .get();
    final map = <int, Event>{
      for (final e in events) e.id: e,
      for (final e in recurring) e.id: e,
    };
    final list = map.values.toList();
    await _notifications.rescheduleAll(list);
    await _alarms.rescheduleAll(list);
  }

  List<Event> eventsForDay(List<Event> all, DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final result = <Event>[];

    for (final e in all) {
      if (_occursOnDay(e, dayStart, dayEnd)) result.add(e);
    }

    result.sort((a, b) {
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      return a.start.compareTo(b.start);
    });
    return result;
  }

  bool _occursOnDay(Event e, DateTime dayStart, DateTime dayEnd) {
    final start = e.start.toLocal();
    final startDay = DateTime(start.year, start.month, start.day);

    if (e.repeat == 'none') {
      return !startDay.isBefore(dayStart) && startDay.isBefore(dayEnd);
    }
    if (startDay.isAfter(dayStart)) return false;

    return switch (e.repeat) {
      'daily' => true,
      'weekdays' => dayStart.weekday <= 5,
      'weekly' => dayStart.weekday == startDay.weekday,
      'monthly' => dayStart.day == startDay.day,
      _ => false,
    };
  }
}
