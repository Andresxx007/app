import 'package:bitacora/core/security/lock_timeout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Al instante bloquea siempre al volver', () {
    expect(LockTimeout.immediately.shouldLock(Duration.zero), isTrue);
    expect(
      LockTimeout.immediately.shouldLock(const Duration(seconds: 1)),
      isTrue,
    );
  });

  test('1 minuto: no bloquea antes, sí después', () {
    expect(LockTimeout.oneMinute.shouldLock(const Duration(seconds: 59)),
        isFalse);
    expect(LockTimeout.oneMinute.shouldLock(const Duration(minutes: 1)),
        isTrue);
    expect(LockTimeout.oneMinute.shouldLock(const Duration(minutes: 2)),
        isTrue);
  });

  test('5 minutos: 4 min no bloquea, 6 min sí', () {
    expect(LockTimeout.fiveMinutes.shouldLock(const Duration(minutes: 4)),
        isFalse);
    expect(LockTimeout.fiveMinutes.shouldLock(const Duration(minutes: 6)),
        isTrue);
  });

  test('valor guardado desconocido vuelve al default (1 minuto)', () {
    expect(LockTimeout.fromSeconds(null), LockTimeout.oneMinute);
    expect(LockTimeout.fromSeconds(999), LockTimeout.oneMinute);
    expect(LockTimeout.fromSeconds(0), LockTimeout.immediately);
    expect(LockTimeout.fromSeconds(300), LockTimeout.fiveMinutes);
  });
}
