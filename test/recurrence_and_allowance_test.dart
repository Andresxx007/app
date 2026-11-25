import 'package:bitacora/core/money/daily_allowance.dart';
import 'package:bitacora/core/money/recurrence.dart';
import 'package:bitacora/core/security/lock_timeout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('recurrente mensual', () {
    test('el 31 cae el 30 en abril y vuelve al 31 en mayo', () {
      final apr = Recurrence.next(
        RecurrenceFrequency.monthly,
        DateTime(2027, 3, 31),
        dayOfMonth: 31,
      );
      expect(apr, DateTime(2027, 4, 30));
      final may = Recurrence.next(
        RecurrenceFrequency.monthly,
        apr,
        dayOfMonth: 31,
      );
      expect(may, DateTime(2027, 5, 31));
    });

    test('el 31 cae el 28 en febrero normal y el 29 en bisiesto', () {
      expect(
        Recurrence.next(RecurrenceFrequency.monthly, DateTime(2027, 1, 31),
            dayOfMonth: 31),
        DateTime(2027, 2, 28),
      );
      expect(
        Recurrence.next(RecurrenceFrequency.monthly, DateTime(2028, 1, 31),
            dayOfMonth: 31),
        DateTime(2028, 2, 29),
      );
    });

    test('el 29 y el 30 también se recortan en febrero', () {
      expect(
        Recurrence.next(RecurrenceFrequency.monthly, DateTime(2027, 1, 30),
            dayOfMonth: 30),
        DateTime(2027, 2, 28),
      );
      expect(
        Recurrence.next(RecurrenceFrequency.monthly, DateTime(2027, 1, 29),
            dayOfMonth: 29),
        DateTime(2027, 2, 28),
      );
      expect(
        Recurrence.next(RecurrenceFrequency.monthly, DateTime(2028, 1, 29),
            dayOfMonth: 29),
        DateTime(2028, 2, 29),
      );
    });

    test('cadena de un año con día 31 nunca se corre de día', () {
      var d = DateTime(2027, 1, 31);
      final days = <int>[];
      for (var i = 0; i < 12; i++) {
        d = Recurrence.next(RecurrenceFrequency.monthly, d, dayOfMonth: 31);
        days.add(d.day);
      }
      // feb, mar, abr, may, jun, jul, ago, sep, oct, nov, dic, ene
      expect(days, [28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31, 31]);
    });

    test('primer vencimiento del día 31 en un mes de 30 días', () {
      expect(
        Recurrence.firstOnOrAfter(RecurrenceFrequency.monthly,
            DateTime(2027, 4, 10), dayOfMonth: 31),
        DateTime(2027, 4, 30),
      );
    });

    test('diciembre pasa a enero del año siguiente', () {
      expect(
        Recurrence.next(RecurrenceFrequency.monthly, DateTime(2026, 12, 5),
            dayOfMonth: 5),
        DateTime(2027, 1, 5),
      );
    });

    test('primer vencimiento: si el día ya pasó, el mes siguiente', () {
      expect(
        Recurrence.firstOnOrAfter(RecurrenceFrequency.monthly,
            DateTime(2026, 11, 24), dayOfMonth: 10),
        DateTime(2026, 12, 10),
      );
      expect(
        Recurrence.firstOnOrAfter(RecurrenceFrequency.monthly,
            DateTime(2026, 11, 24), dayOfMonth: 24),
        DateTime(2026, 11, 24),
      );
    });
  });

  test('semanal y quincenal', () {
    expect(
      Recurrence.next(RecurrenceFrequency.weekly, DateTime(2026, 12, 29)),
      DateTime(2027, 1, 5),
    );
    expect(
      Recurrence.next(RecurrenceFrequency.biweekly, DateTime(2026, 11, 24)),
      DateTime(2026, 12, 8),
    );
    // martes 24/11/2026 → próximo viernes (5)
    expect(
      Recurrence.firstOnOrAfter(RecurrenceFrequency.weekly,
          DateTime(2026, 11, 24), weekday: 5),
      DateTime(2026, 11, 27),
    );
  });

  group('dos veces al mes (día 15 y último)', () {
    DateTime next(DateTime d) =>
        Recurrence.next(RecurrenceFrequency.semimonthly, d);
    DateTime first(DateTime d) =>
        Recurrence.firstOnOrAfter(RecurrenceFrequency.semimonthly, d);

    test('del 1 al 14 sigue el 15; del 15 al 29 sigue el último día', () {
      expect(next(DateTime(2026, 11, 1)), DateTime(2026, 11, 15));
      expect(next(DateTime(2026, 11, 14)), DateTime(2026, 11, 15));
      expect(next(DateTime(2026, 11, 15)), DateTime(2026, 11, 30));
      expect(next(DateTime(2026, 11, 29)), DateTime(2026, 11, 30));
    });

    test('el último día pasa al 15 del mes siguiente (también en diciembre)', () {
      expect(next(DateTime(2026, 11, 30)), DateTime(2026, 12, 15));
      expect(next(DateTime(2026, 12, 31)), DateTime(2027, 1, 15));
      expect(next(DateTime(2026, 10, 31)), DateTime(2026, 11, 15));
    });

    test('febrero: 28 en año normal y 29 en bisiesto', () {
      expect(next(DateTime(2027, 2, 15)), DateTime(2027, 2, 28));
      expect(next(DateTime(2027, 2, 28)), DateTime(2027, 3, 15));
      expect(next(DateTime(2028, 2, 15)), DateTime(2028, 2, 29));
      expect(next(DateTime(2028, 2, 29)), DateTime(2028, 3, 15));
    });

    test('primer vencimiento: hoy si es 15 o último, si no el que sigue', () {
      expect(first(DateTime(2026, 11, 10)), DateTime(2026, 11, 15));
      expect(first(DateTime(2026, 11, 15)), DateTime(2026, 11, 15));
      expect(first(DateTime(2026, 11, 16)), DateTime(2026, 11, 30));
      expect(first(DateTime(2026, 11, 30)), DateTime(2026, 11, 30));
      expect(first(DateTime(2026, 12, 31)), DateTime(2026, 12, 31));
      expect(first(DateTime(2027, 2, 16)), DateTime(2027, 2, 28));
    });

    test('un año entero da exactamente 2 pagos por mes, nunca 3', () {
      var d = first(DateTime(2026, 1, 1));
      final perMonth = <String, int>{};
      for (var i = 0; i < 24; i++) {
        final key = '${d.year}-${d.month}';
        perMonth[key] = (perMonth[key] ?? 0) + 1;
        d = next(d);
      }
      expect(perMonth.length, 12);
      expect(perMonth.values.every((n) => n == 2), isTrue);
    });
  });

  group('hoy puedes gastar', () {
    test('reparte lo libre entre los días que quedan', () {
      expect(
        dailyAllowanceCents(
          monthlyBudgetCents: 320000,
          spentThisMonthCents: 248000,
          pendingFixedCents: 0,
          reservedForGoalsCents: 0,
          daysLeftInclToday: 6,
        ),
        12000,
      );
    });

    test('cero si ya no queda nada libre', () {
      expect(
        dailyAllowanceCents(
          monthlyBudgetCents: 100000,
          spentThisMonthCents: 90000,
          pendingFixedCents: 18000,
          reservedForGoalsCents: 0,
          daysLeftInclToday: 3,
        ),
        0,
      );
    });

    test('días que quedan, hoy incluido', () {
      expect(daysLeftInMonth(DateTime(2026, 11, 25)), 6);
      expect(daysLeftInMonth(DateTime(2028, 2, 29)), 1);
    });
  });

  group('bloqueo', () {
    test('al instante siempre bloquea', () {
      expect(LockTimeout.immediately.shouldLock(Duration.zero), isTrue);
    });

    test('1 minuto: no antes, sí desde el minuto', () {
      expect(
        LockTimeout.oneMinute.shouldLock(const Duration(seconds: 59)),
        isFalse,
      );
      expect(
        LockTimeout.oneMinute.shouldLock(const Duration(minutes: 1)),
        isTrue,
      );
    });

    test('valor guardado desconocido vuelve a 1 minuto', () {
      expect(LockTimeout.fromSeconds(42), LockTimeout.oneMinute);
      expect(LockTimeout.fromSeconds(0), LockTimeout.immediately);
      expect(LockTimeout.fromSeconds(300), LockTimeout.fiveMinutes);
    });
  });
}
