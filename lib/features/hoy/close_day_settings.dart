import 'package:shared_preferences/shared_preferences.dart';

/// Ajustes del «cierre del día». Apagado de fábrica: se pregunta una sola vez
/// en «Hoy» después de 3 días de uso, y se puede encender en Ajustes.
class CloseDaySettings {
  const CloseDaySettings({
    this.enabled = false,
    this.hour = defaultHour,
    this.minute = defaultMinute,
    this.asked = false,
    this.usageDays = 0,
  });

  static const defaultHour = 20;
  static const defaultMinute = 30;

  /// Días distintos de uso antes de preguntar.
  static const askAfterDays = 3;

  static const _kEnabled = 'close_day_enabled';
  static const _kHour = 'close_day_hour';
  static const _kMinute = 'close_day_minute';
  static const _kAsked = 'close_day_asked';
  static const _kUsageDays = 'usage_days_count';
  static const _kLastUsage = 'usage_last_day';

  final bool enabled;
  final int hour;
  final int minute;

  /// Ya se preguntó (aceptó o dijo «No, gracias»): no se vuelve a preguntar.
  final bool asked;
  final int usageDays;

  bool get shouldAsk => !asked && !enabled && usageDays >= askAfterDays;

  static CloseDaySettings read(SharedPreferences p) => CloseDaySettings(
        enabled: p.getBool(_kEnabled) ?? false,
        hour: p.getInt(_kHour) ?? defaultHour,
        minute: p.getInt(_kMinute) ?? defaultMinute,
        asked: p.getBool(_kAsked) ?? false,
        usageDays: p.getInt(_kUsageDays) ?? 0,
      );

  static Future<CloseDaySettings> load() async =>
      read(await SharedPreferences.getInstance());

  /// Activa (o cambia la hora). Cuenta como respuesta a la pregunta.
  static Future<void> enable({required int hour, required int minute}) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, true);
    await p.setInt(_kHour, hour);
    await p.setInt(_kMinute, minute);
    await p.setBool(_kAsked, true);
  }

  static Future<void> disable() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, false);
    await p.setBool(_kAsked, true);
  }

  /// «No, gracias»: no se vuelve a preguntar.
  static Future<void> decline() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kAsked, true);
  }

  /// Suma un día de uso como mucho una vez por día.
  static Future<void> recordUsage(DateTime now) async {
    final p = await SharedPreferences.getInstance();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    if (p.getString(_kLastUsage) == today) return;
    await p.setString(_kLastUsage, today);
    await p.setInt(_kUsageDays, (p.getInt(_kUsageDays) ?? 0) + 1);
  }
}
