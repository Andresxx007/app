/// Proyección de una meta de ahorro (especificación 5.4.B). Solo enteros.
///
/// El ritmo sale de los últimos 90 días; si el primer aporte es más reciente,
/// de los días transcurridos desde él, con un mínimo de 7.
library;

/// Un aporte a una meta (punto del ritmo): fecha y monto en centavos de la moneda de la meta.
typedef GoalPoint = ({DateTime date, int cents});

/// Fecha estimada para llegar a la meta, o `null` si no se puede estimar
/// (sin aportes o sin aportes recientes). Si ya se llegó, devuelve [now].
DateTime? projectGoalDate({
  required int targetCents,
  required int savedCents,
  required List<GoalPoint> contributions,
  required DateTime now,
}) {
  final remaining = targetCents - savedCents;
  if (remaining <= 0) return now;
  if (contributions.isEmpty) return null;

  var first = contributions.first.date;
  for (final c in contributions) {
    if (c.date.isBefore(first)) first = c.date;
  }
  final windowDays = now.difference(first).inDays.clamp(7, 90);
  final since = now.subtract(Duration(days: windowDays));
  var total = 0;
  for (final c in contributions) {
    // Inclusivo: con el primer aporte en el borde de la ventana, la
    // especificación (isAfter) lo dejaría fuera y subestimaría el ritmo.
    if (!c.date.isBefore(since)) total += c.cents;
  }
  if (total <= 0) return null;

  // días = ceil(faltante / (total / ventana)), sin decimales.
  final days = (remaining * windowDays + total - 1) ~/ total;
  return now.add(Duration(days: days));
}

const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// Nombre del mes en español; si es de otro año, lo agrega («marzo de 2028»).
String goalMonthLabel(DateTime date, DateTime now) {
  final m = _months[date.month - 1];
  return date.year == now.year ? m : '$m de ${date.year}';
}

/// Límite a partir del cual se avisa que el plazo es demasiado largo.
const goalTooLongDays = 365 * 5;

/// Frase de la pantalla de metas. `null` cuando no hay nada que decir (sin
/// aportes, o la meta ya está cumplida).
String? goalPhrase({
  required int targetCents,
  required int savedCents,
  required List<GoalPoint> contributions,
  required DateTime now,
}) {
  if (targetCents - savedCents <= 0) return null;
  final date = projectGoalDate(
    targetCents: targetCents,
    savedCents: savedCents,
    contributions: contributions,
    now: now,
  );
  if (date == null) return null;
  if (date.difference(now).inDays > goalTooLongDays) {
    return 'Con este ritmo tardarías más de 5 años. Prueba subir el aporte.';
  }
  return 'A este ritmo llegas en ${goalMonthLabel(date, now)}.';
}
