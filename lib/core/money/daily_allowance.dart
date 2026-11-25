/// «Hoy puedes gastar»: lo libre del presupuesto del mes repartido en los días
/// que quedan (hoy incluido). Cero si no queda nada libre.
int dailyAllowanceCents({
  required int monthlyBudgetCents,
  required int spentThisMonthCents,
  required int pendingFixedCents,
  required int reservedForGoalsCents,
  required int daysLeftInclToday,
}) {
  final free = monthlyBudgetCents -
      spentThisMonthCents -
      pendingFixedCents -
      reservedForGoalsCents;
  if (free <= 0 || daysLeftInclToday <= 0) return 0;
  return free ~/ daysLeftInclToday;
}

/// Días que quedan del mes de [today], contando hoy.
int daysLeftInMonth(DateTime today) {
  final last = DateTime(today.year, today.month + 1, 0).day;
  return last - today.day + 1;
}
