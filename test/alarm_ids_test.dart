import 'package:bitacora/core/notifications/alarm_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final service = AlarmService();

  test('alarmId no colisiona entre eventos 1..500 y ocurrencias 0..13', () {
    final seen = <int>{};
    for (var eventId = 1; eventId <= 500; eventId++) {
      for (var occ = 0; occ < 14; occ++) {
        final id = service.alarmId(eventId, occ);
        expect(seen.contains(id), isFalse, reason: 'colisión en $id');
        seen.add(id);
      }
    }
    expect(seen.length, 500 * 14);
  });

  test('alarma de prueba usa ID alto fijo', () {
    expect(AlarmService.testAlarmId, greaterThan(2_000_000_000));
    for (var eventId = 1; eventId <= 500; eventId++) {
      for (var occ = 0; occ < 14; occ++) {
        expect(service.alarmId(eventId, occ), isNot(AlarmService.testAlarmId));
      }
    }
  });
}
