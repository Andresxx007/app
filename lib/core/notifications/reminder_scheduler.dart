import 'package:shared_preferences/shared_preferences.dart';

import '../db/database.dart';
import 'alarm_service.dart';
import 'notification_service.dart';
import 'reminder_plan.dart';

class ReminderPermissionStatus {
  const ReminderPermissionStatus({
    required this.notifications,
    required this.exactAlarms,
  });

  final bool notifications;
  final bool exactAlarms;

  bool get ok => notifications && exactAlarms;
}

/// Abstrae avisos/alarmas para que los repositorios no hablen con los plugins.
abstract class ReminderScheduler {
  Future<ReminderPermissionStatus> permissionStatus();

  /// No abre diálogos del sistema; solo programa si ya hay permiso.
  Future<void> scheduleEvent(Event event);

  Future<void> cancelEvent(int eventId);

  /// Reprograma en bloque. Respeta tope global y, si [force] es false,
  /// solo corre si pasaron ≥12 h desde la última vez.
  Future<bool> rescheduleAll(
    List<Event> events, {
    bool force = false,
  });
}

class PluginReminderScheduler implements ReminderScheduler {
  PluginReminderScheduler(this._notifications, this._alarms);

  final NotificationService _notifications;
  final AlarmService _alarms;

  static const _lastKey = 'reminders_last_scheduled_at_ms';
  static const _minInterval = Duration(hours: 12);
  static const config = ReminderPlanConfig();

  @override
  Future<ReminderPermissionStatus> permissionStatus() async {
    final snap = await _alarms.permissionSnapshot();
    return ReminderPermissionStatus(
      notifications: snap['notifications'] == true,
      exactAlarms: snap['exactAlarms'] == true,
    );
  }

  Future<void> _pluginsReady() => Future.wait<void>([
        _notifications.whenInitialized,
        _alarms.whenInitialized,
      ]).timeout(const Duration(seconds: 10), onTimeout: () => const []);

  @override
  Future<void> scheduleEvent(Event event) async {
    await _pluginsReady();
    // Sin requestPermissions: Salud de alarmas / onboarding lo piden una vez.
    await _notifications.scheduleForEvent(
      event,
      maxOccurrences: config.maxPerEvent,
      horizonDays: config.horizonDays,
    );
    await _alarms.scheduleForEvent(
      event,
      maxOccurrences: config.maxPerEvent,
      horizonDays: config.horizonDays,
    );
  }

  @override
  Future<void> cancelEvent(int eventId) async {
    await _notifications.cancelForEvent(eventId);
    await _alarms.cancelForEvent(eventId);
  }

  @override
  Future<bool> rescheduleAll(
    List<Event> events, {
    bool force = false,
  }) async {
    await _pluginsReady();
    final prefs = await SharedPreferences.getInstance();
    final lastMs = prefs.getInt(_lastKey);
    if (!force && lastMs != null) {
      final last = DateTime.fromMillisecondsSinceEpoch(lastMs);
      if (DateTime.now().difference(last) < _minInterval) {
        return false;
      }
    }

    final plan = buildReminderPlan(events, config: config);
    final byEvent = <int, Event>{for (final e in events) e.id: e};

    // Cancelar todo lo que vamos a tocar y reaplicar solo slots del plan.
    for (final e in byEvent.values) {
      await cancelEvent(e.id);
    }

    final noticeByEvent = <int, List<ReminderSlot>>{};
    final alarmByEvent = <int, List<ReminderSlot>>{};
    for (final s in plan) {
      if (s.kind == ReminderKind.notice) {
        (noticeByEvent[s.event.id] ??= []).add(s);
      } else {
        (alarmByEvent[s.event.id] ??= []).add(s);
      }
    }

    for (final e in byEvent.values) {
      final notices = noticeByEvent[e.id] ?? const <ReminderSlot>[];
      final alarms = alarmByEvent[e.id] ?? const <ReminderSlot>[];
      await _notifications.scheduleSlots(e, notices);
      await _alarms.scheduleSlots(e, alarms);
    }

    await prefs.setInt(_lastKey, DateTime.now().millisecondsSinceEpoch);
    return true;
  }
}
