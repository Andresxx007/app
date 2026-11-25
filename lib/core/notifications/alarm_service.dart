import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/database.dart';
import '../security/secure_screen.dart';
import 'reminder_plan.dart';

class AlarmService {
  AlarmService();

  static const _legacyMigratedKey = 'alarms_id_scheme_v2';
  /// IDs altos reservados (fuera del rango eventId * 100).
  static const testAlarmId = 2147483000;
  /// Tope de cancelación (cubre esquema viejo de 14 y nuevo de 8).
  static const maxOccurrences = 20;

  bool _ready = false;
  final _initDone = Completer<void>();
  StreamSubscription<AlarmSettings>? _ringSub;

  Stream<AlarmSettings> get ringStream => Alarm.ringStream.stream;

  /// Termina cuando [init] acabó (bien o mal).
  Future<void> get whenInitialized => _initDone.future;

  Future<void> init() async {
    try {
      if (kIsWeb) return;
      await Alarm.init();
      await Alarm.setWarningNotificationOnKill(
        'Bitácora',
        'Mantén la app abierta o sin restricciones de batería para que suenen las alarmas.',
      );
      _ready = true;
      await cancelLegacyAlarmsOnce();
    } finally {
      if (!_initDone.isCompleted) _initDone.complete();
    }
  }

  Future<void> requestPermissions() async {
    if (kIsWeb) return;
    await Permission.notification.request();
    await Permission.scheduleExactAlarm.request();
  }

  /// Esquema nuevo: `eventId * 100 + occurrence` (ocurrencias < 100).
  /// Evita colisiones entre eventos vecinos del esquema viejo (`*10+2`).
  int alarmId(int eventId, [int occurrence = 0]) {
    assert(occurrence >= 0 && occurrence < 100);
    return eventId * 100 + occurrence;
  }

  /// Una sola vez: limpia alarmas del esquema viejo; se reprograman al desbloquear.
  Future<void> cancelLegacyAlarmsOnce() async {
    if (!_ready || kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_legacyMigratedKey) == true) return;

    try {
      final list = await Alarm.getAlarms();
      for (final a in list) {
        await Alarm.stop(a.id);
      }
    } catch (_) {
      // No bloqueamos el arranque; se reprograma al desbloquear.
    }
    await prefs.setBool(_legacyMigratedKey, true);
  }

  Future<void> cancelForEvent(int eventId) async {
    if (!_ready) return;
    for (var i = 0; i < maxOccurrences; i++) {
      await Alarm.stop(alarmId(eventId, i));
    }
    // Esquema viejo por si quedó alguna.
    for (var i = 0; i < maxOccurrences; i++) {
      await Alarm.stop(eventId * 10 + 2 + i);
    }
  }

  Future<void> scheduleForEvent(
    Event e, {
    int maxOccurrences = 8,
    int horizonDays = 60,
  }) async {
    if (!_ready || kIsWeb) return;
    await cancelForEvent(e.id);
    if (e.done || !e.isImportant) return;

    final now = DateTime.now();
    final starts =
        eventStarts(e, now, days: horizonDays, max: maxOccurrences).toList();
    final slots = <ReminderSlot>[
      for (var i = 0; i < starts.length; i++)
        ReminderSlot(
          event: e,
          occurrenceIndex: i,
          fireAt: starts[i],
          kind: ReminderKind.alarm,
        ),
    ];
    await scheduleSlots(e, slots);
  }

  /// Programa alarmas ya filtradas por el plan global (sin cancelar de nuevo).
  Future<void> scheduleSlots(Event e, List<ReminderSlot> slots) async {
    if (!_ready || kIsWeb || e.done || !e.isImportant) return;
    final now = DateTime.now();
    for (final s in slots) {
      if (s.kind != ReminderKind.alarm) continue;
      if (!s.fireAt.isAfter(now)) continue;
      if (s.occurrenceIndex < 0 || s.occurrenceIndex >= 100) continue;
      await Alarm.set(
        alarmSettings: AlarmSettings(
          id: alarmId(e.id, s.occurrenceIndex),
          dateTime: s.fireAt,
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
    if (kIsWeb) return null;
    await whenInitialized.timeout(
      const Duration(seconds: 8),
      onTimeout: () {},
    );
    if (!_ready) return null;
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
      ),
    );
  }

  /// Alarma de prueba en [seconds] segundos.
  Future<AlarmSettings> scheduleTest({int seconds = 60}) async {
    await requestPermissions();
    final settings = AlarmSettings(
      id: testAlarmId,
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
    final mic = await Permission.microphone.status;
    return {
      'notifications': notif.isGranted,
      'exactAlarms': exact.isGranted,
      'batteryUnrestricted': battery.isGranted,
      'fullScreen': await AppWindow.canUseFullScreen(),
      'microphone': mic.isGranted,
    };
  }

  Future<void> openBatterySettings() async {
    final status = await Permission.ignoreBatteryOptimizations.status;
    if (!status.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  void dispose() {
    _ringSub?.cancel();
  }
}
