import 'package:intl/intl.dart';

import '../../../core/db/database.dart';
import '../../../core/money/recurrence.dart';

const _weekdays = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

/// Nombre del día (1 = lunes … 7 = domingo).
String weekdayName(int weekday) => _weekdays[(weekday - 1).clamp(0, 6)];

String frequencyChoiceLabel(RecurrenceFrequency f) => switch (f) {
      RecurrenceFrequency.weekly => 'Cada semana',
      RecurrenceFrequency.biweekly => 'Cada 2 semanas',
      RecurrenceFrequency.semimonthly => 'Dos veces al mes (día 15 y último)',
      RecurrenceFrequency.monthly => 'Cada mes',
    };

/// «Cada mes, el día 10» · «Cada semana, los viernes».
String recurringScheduleLabel(RecurringRule r) {
  final f = RecurrenceFrequency.values.firstWhere(
    (x) => x.name == r.frequency,
    orElse: () => RecurrenceFrequency.monthly,
  );
  switch (f) {
    case RecurrenceFrequency.monthly:
      final d = r.dayOfMonth ?? r.nextDue.toLocal().day;
      return 'Cada mes, el día $d';
    case RecurrenceFrequency.semimonthly:
      return 'Dos veces al mes: el 15 y el último día';
    case RecurrenceFrequency.weekly:
      return 'Cada semana, los ${_plural(r.weekday ?? r.nextDue.toLocal().weekday)}';
    case RecurrenceFrequency.biweekly:
      return 'Cada 2 semanas, los ${_plural(r.weekday ?? r.nextDue.toLocal().weekday)}';
  }
}

String _plural(int weekday) {
  final n = weekdayName(weekday);
  // lunes..viernes ya terminan en «s»; sábado y domingo agregan «s».
  return n.endsWith('s') ? n : '${n}s';
}

/// «Vence hoy» · «Vence mañana» · «Venció ayer» · «Venció hace 3 días» ·
/// «Vence el 10 de diciembre».
String recurringDueLabel(DateTime nextDue, DateTime today) {
  final due = DateTime(
    nextDue.toLocal().year,
    nextDue.toLocal().month,
    nextDue.toLocal().day,
  );
  final t = DateTime(today.year, today.month, today.day);
  final diff = due.difference(t).inDays;
  if (diff < -1) return 'Venció hace ${-diff} días';
  if (diff == -1) return 'Venció ayer';
  if (diff == 0) return 'Vence hoy';
  if (diff == 1) return 'Vence mañana';
  return 'Vence el ${DateFormat("d 'de' MMMM", 'es_BO').format(due)}';
}

/// «viernes 27 de noviembre» (para mostrar el primer vencimiento).
String longDayLabel(DateTime d) =>
    DateFormat("EEEE d 'de' MMMM", 'es_BO').format(d).toLowerCase();
