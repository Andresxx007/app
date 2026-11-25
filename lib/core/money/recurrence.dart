/// Frecuencias de un pago recurrente (alquiler, sueldo, internet…).
///
/// - [weekly]: cada 7 días.
/// - [biweekly]: cada 14 días (se va corriendo; puede dar 3 pagos en un mes).
/// - [semimonthly]: dos veces al mes, el día 15 y el último día del mes
///   (sueldo quincenal típico en Bolivia). Siempre da 2 pagos por mes.
/// - [monthly]: una vez al mes, en un día fijo.
///
/// Se guarda por nombre en la base: no cambiar los nombres existentes.
enum RecurrenceFrequency { weekly, biweekly, semimonthly, monthly }

/// Fechas de vencimiento de un recurrente. Trabaja en días locales (sin hora).
class Recurrence {
  const Recurrence._();

  /// Día fijo de la mitad del mes en [RecurrenceFrequency.semimonthly].
  static const semimonthlyMiddleDay = 15;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

  /// Día [dayOfMonth] del mes; si el mes no lo tiene, el último día
  /// (el 31 cae el 30 en abril y el 28 o 29 en febrero).
  static DateTime monthlyOn(int year, int month, int dayOfMonth) {
    final normalized = DateTime(year, month);
    final last = daysInMonth(normalized.year, normalized.month);
    final day = dayOfMonth.clamp(1, last);
    return DateTime(normalized.year, normalized.month, day);
  }

  /// Último día del mes de [year]/[month].
  static DateTime lastDayOf(int year, int month) {
    final n = DateTime(year, month);
    return DateTime(n.year, n.month, daysInMonth(n.year, n.month));
  }

  /// Siguiente vencimiento estrictamente después de [previous].
  /// En mensual se usa [dayOfMonth] (no el día de [previous], que pudo haberse
  /// recortado en un mes corto).
  static DateTime next(
    RecurrenceFrequency frequency,
    DateTime previous, {
    int? dayOfMonth,
  }) {
    final p = _day(previous);
    switch (frequency) {
      case RecurrenceFrequency.weekly:
        return DateTime(p.year, p.month, p.day + 7);
      case RecurrenceFrequency.biweekly:
        return DateTime(p.year, p.month, p.day + 14);
      case RecurrenceFrequency.semimonthly:
        if (p.day < semimonthlyMiddleDay) {
          return DateTime(p.year, p.month, semimonthlyMiddleDay);
        }
        final last = lastDayOf(p.year, p.month);
        if (p.isBefore(last)) return last;
        return DateTime(p.year, p.month + 1, semimonthlyMiddleDay);
      case RecurrenceFrequency.monthly:
        return monthlyOn(p.year, p.month + 1, dayOfMonth ?? p.day);
    }
  }

  /// Primer vencimiento en o después de [from].
  static DateTime firstOnOrAfter(
    RecurrenceFrequency frequency,
    DateTime from, {
    int? dayOfMonth,
    int? weekday,
  }) {
    final f = _day(from);
    switch (frequency) {
      case RecurrenceFrequency.weekly:
      case RecurrenceFrequency.biweekly:
        final wd = weekday ?? f.weekday;
        final delta = (wd - f.weekday) % 7;
        return DateTime(f.year, f.month, f.day + delta);
      case RecurrenceFrequency.semimonthly:
        final middle = DateTime(f.year, f.month, semimonthlyMiddleDay);
        if (!middle.isBefore(f)) return middle;
        final last = lastDayOf(f.year, f.month);
        if (!last.isBefore(f)) return last;
        return DateTime(f.year, f.month + 1, semimonthlyMiddleDay);
      case RecurrenceFrequency.monthly:
        final dom = dayOfMonth ?? f.day;
        final thisMonth = monthlyOn(f.year, f.month, dom);
        return thisMonth.isBefore(f) ? monthlyOn(f.year, f.month + 1, dom) : thisMonth;
    }
  }
}
