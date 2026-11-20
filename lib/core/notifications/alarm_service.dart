import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../db/database.dart';

class AlarmService {
  AlarmService();

  bool _ready = false;
  StreamSubscription<AlarmSettings>? _ringSub;

  Stream<AlarmSettings> get ringStream => Alarm.ringStream.stream;

  Future<void> init() async {
    if (kIsWeb) return;
    await Alarm.init();
    await Alarm.setWarningNotificationOnKill(
      'Bitácora',
      'Mantén la app abierta o sin restricciones de batería para que suenen las alarmas.',
    );
    _ready = true;
  }

  Future<void> requestPermissions() async {
    if (kIsWeb) return;
    await Permission.notification.request();
    await Permission.scheduleExactAlarm.request();
  }

  int alarmId(int eventId, [int occurrence = 0]) =>
      eventId * 10 + 2 + occurrence;

  Future<void> cancelForEvent(int eventId) async {
    if (!_ready) return;
    for (var i = 0; i < 14; i++) {
      await Alarm.stop(alarmId(eventId, i));
    }
  }

  Future<void> scheduleForEvent(Event e) async {
    if (!_ready || kIsWeb) return;
    await cancelForEvent(e.id);
    if (e.done || !e.isImportant) return;

    final now = DateTime.now();
    final starts = _nextStarts(e, now, days: 14).toList();
    for (var i = 0; i < starts.length; i++) {
      final when = starts[i];
      if (!when.isAfter(now)) continue;
      await Alarm.set(
        alarmSettings: AlarmSettings(
          id: alarmId(e.id, i),
          dateTime: when,
          assetAudioPath: 'assets/alarma.mp3',
          loopAudio: true,
          vibrate: true,
          volume: 0.9,
          fadeDuration: 2,
          warningNotificationOnKill: true,
          androidFullScreenIntent: true,
          notificationSettings: NotificationSettings(
            title: e.title,
            body: 'Es la hora',
            stopButton: 'Detener',
          ),
        ),
      );
    }
  }

  Future<void> rescheduleAll(List<Event> events) async {
    for (final e in events) {
      await scheduleForEvent(e);
    }
  }

  Future<void> stop(int id) => Alarm.stop(id);

  /// Alarma que ya está sonando (arranque en frío / FSI).
  Future<AlarmSettings?> findRinging() async {
    if (!_ready || kIsWeb) return null;
    final list = await Alarm.getAlarms();
    for (final a in list) {
      if (await Alarm.isRinging(a.id)) return a;
    }
    return null;
  }

  Future<void> snooze(AlarmSettings current, {int minutes = 10}) async {
    await Alarm.stop(current.id);
    final next = DateTime.now().add(Duration(minutes: minutes));
    await Alarm.set(
      alarmSettings: current.copyWith(
        dateTime: next,
        // Keep same id so we can stop it again.
      ),
    );
  }

  /// Alarma de prueba en [seconds] segundos.
  Future<AlarmSettings> scheduleTest({int seconds = 60}) async {
    await requestPermissions();
    final settings = AlarmSettings(
      id: 999002,
      dateTime: DateTime.now().add(Duration(seconds: seconds)),
      assetAudioPath: 'assets/alarma.mp3',
      loopAudio: true,
      vibrate: true,
      volume: 0.85,
      fadeDuration: 1,
      androidFullScreenIntent: true,
      notificationSettings: const NotificationSettings(
        title: 'Prueba de alarma',
        body: 'Si suena, Bitácora puede despertarte.',
        stopButton: 'Detener',
      ),
    );
    await Alarm.set(alarmSettings: settings);
    return settings;
  }

  Future<Map<String, bool>> permissionSnapshot() async {
    final notif = await Permission.notification.status;
    final exact = await Permission.scheduleExactAlarm.status;
    final battery = await Permission.ignoreBatteryOptimizations.status;
    return {
      'notifications': notif.isGranted,
      'exactAlarms': exact.isGranted,
      'batteryUnrestricted': battery.isGranted,
    };
  }

  Future<void> openBatterySettings() async {
    final status = await Permission.ignoreBatteryOptimizations.status;
    if (!status.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  Iterable<DateTime> _nextStarts(Event e, DateTime from, {int days = 14}) sync* {
    final limit = from.add(Duration(days: days));
    var local = e.start.toLocal();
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

    while (!d.isAfter(limit)) {
      final ok = switch (e.repeat) {
        'weekdays' => d.weekday <= 5,
        _ => true,
      };
      if (ok && d.isAfter(from)) yield d;
      d = _step(d, e.repeat);
    }
  }

  DateTime _step(DateTime d, String repeat) => switch (repeat) {
        'daily' || 'weekdays' => d.add(const Duration(days: 1)),
        'weekly' => d.add(const Duration(days: 7)),
        'monthly' => _addMonthsClamped(d, 1),
        _ => d.add(const Duration(days: 3650)),
      };

  /// Evita que 31 ene → “32 feb” derive al día incorrecto.
  DateTime _addMonthsClamped(DateTime d, int months) {
    final total = d.month - 1 + months;
    final year = d.year + total ~/ 12;
    final month = total % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = d.day > lastDay ? lastDay : d.day;
    return DateTime(year, month, day, d.hour, d.minute, d.second);
  }

  void dispose() {
    _ringSub?.cancel();
  }
}
