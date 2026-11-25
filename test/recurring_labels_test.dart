import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/recurrence.dart';
import 'package:bitacora/features/finanzas/recurrentes/recurring_labels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

RecurringRule _rule({
  String frequency = 'monthly',
  int? dayOfMonth,
  int? weekday,
  DateTime? nextDue,
}) =>
    RecurringRule(
      id: 1,
      title: 'Internet',
      kind: 'expense',
      accountId: 1,
      categoryId: null,
      amount: 18000,
      frequency: frequency,
      dayOfMonth: dayOfMonth,
      weekday: weekday,
      nextDue: nextDue ?? DateTime(2026, 12, 10),
      endDate: null,
      remind: true,
      active: true,
    );

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  final today = DateTime(2026, 11, 24, 15);

  test('vencimiento: hoy, mañana, ayer, atrasado y futuro', () {
    expect(recurringDueLabel(DateTime(2026, 11, 24), today), 'Vence hoy');
    expect(recurringDueLabel(DateTime(2026, 11, 25), today), 'Vence mañana');
    expect(recurringDueLabel(DateTime(2026, 11, 23), today), 'Venció ayer');
    expect(recurringDueLabel(DateTime(2026, 11, 20), today),
        'Venció hace 4 días');
    expect(recurringDueLabel(DateTime(2026, 12, 10), today),
        'Vence el 10 de diciembre');
  });

  test('frecuencia en palabras', () {
    expect(recurringScheduleLabel(_rule(dayOfMonth: 10)), 'Cada mes, el día 10');
    expect(
      recurringScheduleLabel(_rule(frequency: 'weekly', weekday: 5)),
      'Cada semana, los viernes',
    );
    expect(
      recurringScheduleLabel(_rule(frequency: 'biweekly', weekday: 6)),
      'Cada 2 semanas, los sábados',
    );
    expect(
      recurringScheduleLabel(_rule(frequency: 'weekly', weekday: 7)),
      'Cada semana, los domingos',
    );
  });

  test('dos veces al mes en palabras', () {
    expect(recurringScheduleLabel(_rule(frequency: 'semimonthly')),
        'Dos veces al mes: el 15 y el último día');
    expect(frequencyChoiceLabel(RecurrenceFrequency.semimonthly),
        'Dos veces al mes (día 15 y último)');
    expect(frequencyChoiceLabel(RecurrenceFrequency.biweekly), 'Cada 2 semanas');
  });

  test('día largo en minúsculas', () {
    expect(longDayLabel(DateTime(2026, 11, 27)), 'viernes 27 de noviembre');
  });
}
