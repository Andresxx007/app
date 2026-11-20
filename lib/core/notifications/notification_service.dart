import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../db/database.dart';

class NotificationService {
  NotificationService();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;

  Future<void> init() async {
    if (kIsWeb) return;

    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Fallback Bolivia
      try {
        tz.setLocalLocation(tz.getLocation('America/La_Paz'));
      } catch (_) {}
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(
      settings: const InitializationSettings(android: android),
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        'avisos',
        'Avisos anticipados',
        description: 'Recordatorios de la agenda de Bitácora',
        importance: Importance.high,
      ),
    );

    _ready = true;
  }

  Future<bool> requestPermissions() async {
    if (kIsWeb) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final notif = await android?.requestNotificationsPermission() ?? true;
    await android?.requestExactAlarmsPermission();
    return notif;
  }

  int noticeId(int eventId, [int occurrence = 0]) =>
      eventId * 1000 + occurrence;

  Future<void> cancelForEvent(int eventId) async {
    if (!_ready) return;
    for (var i = 0; i < 20; i++) {
      await _plugin.cancel(id: noticeId(eventId, i));
    }
  }

  Future<void> scheduleForEvent(Event e) async {
    if (!_ready || kIsWeb) return;
    await cancelForEvent(e.id);
    if (e.done || e.notifyMinutesBefore == null) return;

    final now = tz.TZDateTime.now(tz.local);
    final occurrences = _occurrences(e, now, days: 14).toList();
    for (var i = 0; i < occurrences.length; i++) {
      final when = occurrences[i]
          .subtract(Duration(minutes: e.notifyMinutesBefore!));
      if (!when.isAfter(now)) continue;

      final mins = e.notifyMinutesBefore!;
      final body = mins >= 1440
          ? 'En ${mins ~/ 1440} día(s)'
          : mins >= 60
              ? 'Empieza en ${mins ~/ 60} h'
              : 'Empieza en $mins min';

      await _plugin.zonedSchedule(
        id: noticeId(e.id, i),
        scheduledDate: when,
        title: e.title,
        body: body,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'avisos',
            'Avisos anticipados',
            channelDescription: 'Recordatorios de la agenda de Bitácora',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
          ),
        ),
        payload: 'event:${e.id}',
      );
    }
  }

  Future<void> rescheduleAll(List<Event> events) async {
    for (final e in events) {
      await scheduleForEvent(e);
    }
  }

  /// Prueba: aviso en [seconds] segundos.
  Future<void> scheduleTest({int seconds = 30}) async {
    if (!_ready) return;
    await requestPermissions();
    final when = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
    await _plugin.zonedSchedule(
      id: 999001,
      scheduledDate: when,
      title: 'Prueba Bitácora',
      body: 'Si ves esto, los avisos funcionan.',
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'avisos',
          'Avisos anticipados',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  Iterable<tz.TZDateTime> _occurrences(
    Event e,
    tz.TZDateTime from, {
    int days = 14,
  }) sync* {
    final limit = from.add(Duration(days: days));
    var localStart = e.start.toLocal();
    var d = tz.TZDateTime(
      tz.local,
      localStart.year,
      localStart.month,
      localStart.day,
      e.allDay ? 9 : localStart.hour,
      e.allDay ? 0 : localStart.minute,
    );

    if (e.repeat == 'none') {
      if (d.isAfter(from)) yield d;
      return;
    }

    // Avanzar hasta cerca de "from"
    while (d.isBefore(from.subtract(const Duration(days: 1)))) {
      d = _next(d, e.repeat);
      if (d.isAfter(limit)) return;
    }

    while (!d.isAfter(limit)) {
      final ok = switch (e.repeat) {
        'weekdays' => d.weekday <= 5,
        _ => true,
      };
      if (ok && d.isAfter(from)) yield d;
      d = _next(d, e.repeat);
    }
  }

  tz.TZDateTime _next(tz.TZDateTime d, String repeat) {
    return switch (repeat) {
      'daily' || 'weekdays' => d.add(const Duration(days: 1)),
      'weekly' => d.add(const Duration(days: 7)),
      'monthly' => _addMonthsClamped(d, 1),
      _ => d.add(const Duration(days: 3650)),
    };
  }

  tz.TZDateTime _addMonthsClamped(tz.TZDateTime d, int months) {
    final total = d.month - 1 + months;
    final year = d.year + total ~/ 12;
    final month = total % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = d.day > lastDay ? lastDay : d.day;
    return tz.TZDateTime(tz.local, year, month, day, d.hour, d.minute);
  }
}
