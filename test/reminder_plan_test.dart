import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/notifications/reminder_plan.dart';
import 'package:flutter_test/flutter_test.dart';

Event _event({
  required int id,
  required DateTime start,
  String repeat = 'none',
  bool important = false,
  int? notifyMinutes,
  bool done = false,
  bool allDay = false,
}) {
  return Event(
    id: id,
    title: 'E$id',
    type: 'task',
    start: start.toUtc(),
    end: null,
    allDay: allDay,
    notes: null,
    done: done,
    notifyMinutesBefore: notifyMinutes,
    isImportant: important,
    repeat: repeat,
    sourceType: null,
    sourceId: null,
  );
}

void main() {
  test('tope 8 ocurrencias por evento diario', () {
    final e = _event(
      id: 1,
      start: DateTime(2026, 1, 1, 9),
      repeat: 'daily',
      important: true,
      notifyMinutes: 30,
    );
    final now = DateTime(2026, 1, 1, 8);
    final starts = eventStarts(e, now, days: 60, max: 8).toList();
    expect(starts.length, 8);
  });

  test('tope global 150 entre avisos y alarmas', () {
    final events = <Event>[
      for (var i = 1; i <= 40; i++)
        _event(
          id: i,
          start: DateTime(2026, 1, 1, 9).add(Duration(hours: i)),
          repeat: 'daily',
          important: true,
          notifyMinutes: 60,
        ),
    ];
    final plan = buildReminderPlan(
      events,
      now: DateTime(2026, 1, 1, 8),
      config: const ReminderPlanConfig(
        maxPerEvent: 8,
        globalCap: 150,
        horizonDays: 60,
      ),
    );
    expect(plan.length, lessThanOrEqualTo(150));
    expect(plan.length, 150);
  });

  test('evento único genera un aviso y una alarma', () {
    final e = _event(
      id: 7,
      start: DateTime(2026, 6, 1, 10),
      important: true,
      notifyMinutes: 30,
    );
    final plan = buildReminderPlan(
      [e],
      now: DateTime(2026, 5, 1),
    );
    expect(plan.where((s) => s.kind == ReminderKind.notice).length, 1);
    expect(plan.where((s) => s.kind == ReminderKind.alarm).length, 1);
  });
}
