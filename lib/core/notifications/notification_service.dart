import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../db/database.dart';
import 'reminder_plan.dart';

class NotificationService {
  NotificationService();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;
  final _initDone = Completer<void>();

  /// Callback al tocar un aviso (`payload` tipo `event:<id>`).
  void Function(String? payload)? onNotificationTap;

  /// Termina cuando [init] acabó (bien o mal).
  Future<void> get whenInitialized => _initDone.future;

  Future<void> init() async {
    try {
      await _init();
    } finally {
      if (!_initDone.isCompleted) _initDone.complete();
    }
  }

  Future<void> _init() async {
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
      onDidReceiveNotificationResponse: (response) {
        onNotificationTap?.call(response.payload);
      },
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
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(
        moneyChannelId,
        'Dinero',
        description: 'Cobros, pagos, presupuesto y cierre del día',
        importance: Importance.defaultImportance,
      ),
    );

    _ready = true;
  }

  /// Si la app se abrió tocando un aviso, su `payload`.
  Future<String?> launchPayload() async {
    if (kIsWeb || !_ready) return null;
    try {
      final d = await _plugin.getNotificationAppLaunchDetails();
      if (d?.didNotificationLaunchApp != true) return null;
      return d!.notificationResponse?.payload;
    } catch (_) {
      return null;
    }
  }

  static const moneyChannelId = 'dinero';

  static const _moneyDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      moneyChannelId,
      'Dinero',
      channelDescription: 'Cobros, pagos, presupuesto y cierre del día',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  /// ¿El usuario deja que Bitácora muestre notificaciones? Nulo si no se sabe.
  Future<bool?> areEnabled() async {
    if (kIsWeb || !_ready) return null;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return android?.areNotificationsEnabled();
  }

  /// Aviso de dinero programado. Modo inexacto: puede llegar unos minutos
  /// tarde, pero no necesita el permiso de alarmas exactas.
  Future<void> scheduleMoney({
    required int id,
    required DateTime when,
    required String title,
    String? body,
    required String payload,
  }) async {
    if (!_ready || kIsWeb) return;
    final at = tz.TZDateTime.from(when, tz.local);
    if (!at.isAfter(tz.TZDateTime.now(tz.local))) return;
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: at,
      title: title,
      body: body,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: _moneyDetails,
      payload: payload,
    );
  }

  /// Aviso de dinero inmediato (presupuesto al guardar un gasto).
  Future<void> showMoney({
    required int id,
    required String title,
    String? body,
    required String payload,
  }) async {
    if (!_ready || kIsWeb) return;
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _moneyDetails,
      payload: payload,
    );
  }

  Future<void> cancelId(int id) async {
    if (!_ready || kIsWeb) return;
    await _plugin.cancel(id: id);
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

  Future<void> scheduleForEvent(
    Event e, {
    int maxOccurrences = 8,
    int horizonDays = 60,
  }) async {
    if (!_ready || kIsWeb) return;
    await cancelForEvent(e.id);
    if (e.done || e.notifyMinutesBefore == null) return;

    final now = DateTime.now();
    final starts =
        eventStarts(e, now, days: horizonDays, max: maxOccurrences).toList();
    final slots = <ReminderSlot>[
      for (var i = 0; i < starts.length; i++)
        ReminderSlot(
          event: e,
          occurrenceIndex: i,
          fireAt: starts[i].subtract(Duration(minutes: e.notifyMinutesBefore!)),
          kind: ReminderKind.notice,
        ),
    ];
    await scheduleSlots(e, slots);
  }

  Future<void> scheduleSlots(Event e, List<ReminderSlot> slots) async {
    if (!_ready || kIsWeb || e.done || e.notifyMinutesBefore == null) return;
    final now = tz.TZDateTime.now(tz.local);
    final mins = e.notifyMinutesBefore!;
    final body = mins >= 1440
        ? 'En ${mins ~/ 1440} día(s)'
        : mins >= 60
            ? 'Empieza en ${mins ~/ 60} h'
            : 'Empieza en $mins min';

    for (final s in slots) {
      if (s.kind != ReminderKind.notice) continue;
      final when = tz.TZDateTime.from(s.fireAt, tz.local);
      if (!when.isAfter(now)) continue;
      if (s.occurrenceIndex < 0 || s.occurrenceIndex >= 100) continue;

      await _plugin.zonedSchedule(
        id: noticeId(e.id, s.occurrenceIndex),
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

}
