/// Cálculos del plan del mes («Mi plata»). Solo enteros (centavos).
library;

/// Tipo de sobre virtual (no mueve dinero de cuentas).
enum EnvelopeKind {
  fixed,
  variable,
  savings,
  buffer,
}

EnvelopeKind envelopeKindFrom(String raw) {
  switch (raw) {
    case 'fixed':
      return EnvelopeKind.fixed;
    case 'savings':
      return EnvelopeKind.savings;
    case 'buffer':
      return EnvelopeKind.buffer;
    case 'variable':
    default:
      return EnvelopeKind.variable;
  }
}

String envelopeKindToDb(EnvelopeKind k) {
  switch (k) {
    case EnvelopeKind.fixed:
      return 'fixed';
    case EnvelopeKind.variable:
      return 'variable';
    case EnvelopeKind.savings:
      return 'savings';
    case EnvelopeKind.buffer:
      return 'buffer';
  }
}

/// Sobre con lo asignado y lo gastado (gastado se calcula fuera).
class EnvelopeAmounts {
  const EnvelopeAmounts({
    required this.kind,
    required this.plannedCents,
    required this.spentCents,
  });

  final EnvelopeKind kind;
  final int plannedCents;
  final int spentCents;

  /// Puede ser negativo si se pasó.
  int get remainingCents => plannedCents - spentCents;

  bool get over => remainingCents < 0;
}

/// Tres partes del plan + por día.
class PlanBreakdown {
  const PlanBreakdown({
    required this.incomeReceivedCents,
    required this.carryoverCents,
    required this.committedCents,
    required this.toSpendCents,
    required this.unassignedCents,
    required this.perDayCents,
    required this.daysLeft,
  });

  final int incomeReceivedCents;
  final int carryoverCents;

  /// Fijos + ahorro + colchón todavía sin gastar (queda ≥ 0).
  final int committedCents;

  /// Suma de queda de variables (y colchón si [bufferCountsAsSpendable]).
  final int toSpendCents;

  /// Ingreso + arrastre − Σ asignado. Puede ser negativo si sobreasignaste.
  final int unassignedCents;

  /// [toSpendCents] ÷ días restantes (entero hacia abajo).
  final int perDayCents;
  final int daysLeft;

  int get availablePoolCents => incomeReceivedCents + carryoverCents;
}

/// Reparte el mes en Comprometido / Para gastar / Por asignar.
///
/// El colchón, por defecto, **no** cuenta como «Para gastar»
/// ([bufferCountsAsSpendable] = false).
PlanBreakdown computePlanBreakdown({
  required int incomeReceivedCents,
  required int carryoverCents,
  required List<EnvelopeAmounts> envelopes,
  required int daysLeftInclToday,
  bool bufferCountsAsSpendable = false,
}) {
  var assigned = 0;
  var committed = 0;
  var toSpend = 0;

  for (final e in envelopes) {
    assigned += e.plannedCents;
    final left = e.remainingCents;
    final positiveLeft = left < 0 ? 0 : left;

    switch (e.kind) {
      case EnvelopeKind.fixed:
      case EnvelopeKind.savings:
        committed += positiveLeft;
      case EnvelopeKind.buffer:
        if (bufferCountsAsSpendable) {
          toSpend += left; // si se pasó, resta del libre
        } else {
          committed += positiveLeft;
        }
      case EnvelopeKind.variable:
        toSpend += left;
    }
  }

  if (toSpend < 0) toSpend = 0;

  final unassigned = incomeReceivedCents + carryoverCents - assigned;
  final days = daysLeftInclToday < 0 ? 0 : daysLeftInclToday;
  final perDay = (toSpend <= 0 || days <= 0) ? 0 : toSpend ~/ days;

  return PlanBreakdown(
    incomeReceivedCents: incomeReceivedCents,
    carryoverCents: carryoverCents,
    committedCents: committed,
    toSpendCents: toSpend,
    unassignedCents: unassigned,
    perDayCents: perDay,
    daysLeft: days,
  );
}

/// Diferencia del cuadre: saldo líquido real vs lo que el plan explica.
/// Positivo = hay plata que el plan no explica.
int planGapCents({
  required int liquidBalanceCents,
  required int toSpendCents,
  required int committedPendingCents,
  required int unassignedCents,
}) {
  final explained = toSpendCents + committedPendingCents + unassignedCents;
  return liquidBalanceCents - explained;
}

/// Interés simple al vencimiento de un plazo fijo (días / 360), en centavos.
/// [rateBps] = tasa anual en puntos básicos (200 = 2 %).
int termDepositInterestCents({
  required int capitalCents,
  required int rateBps,
  required int days,
}) {
  if (capitalCents <= 0 || rateBps <= 0 || days <= 0) return 0;
  // interés = capital * rateBps / 10000 * days / 360
  return (capitalCents * rateBps * days) ~/ (10000 * 360);
}

/// Movimiento conocido en la proyección de caja (solo lo anotado).
enum CashEventKind { fixedOut, incomeIn, loanOut, loanIn }

class CashFlowEvent {
  const CashFlowEvent({
    required this.day,
    required this.cents,
    required this.label,
    required this.kind,
  });

  /// Día local (sin hora).
  final DateTime day;

  /// Siempre positivo; el signo lo da [kind].
  final int cents;
  final String label;
  final CashEventKind kind;

  bool get isOut =>
      kind == CashEventKind.fixedOut || kind == CashEventKind.loanOut;
}

class ProjectedDay {
  const ProjectedDay({
    required this.day,
    required this.balanceCents,
    required this.events,
  });

  final DateTime day;
  final int balanceCents;
  final List<CashFlowEvent> events;
}

class CashProjection {
  const CashProjection({
    required this.days,
    required this.minBalanceCents,
    this.squeezeDay,
    this.squeezeBalanceCents,
    this.squeezeOutCents = 0,
    this.squeezeLabels = const [],
  });

  final List<ProjectedDay> days;
  final int minBalanceCents;

  /// Primer día en que el saldo cae bajo [floorCents].
  final DateTime? squeezeDay;
  final int? squeezeBalanceCents;
  final int squeezeOutCents;
  final List<String> squeezeLabels;

  bool get hasSqueeze => squeezeDay != null;
}

DateTime _localDay(DateTime d) => DateTime(d.year, d.month, d.day);

/// Proyecta el saldo líquido día a día hasta fin de mes.
///
/// Cada día: aplica eventos conocidos y resta [variablePerDayCents]
/// (gasto variable repartido). [floorCents] es el mínimo aceptable
/// (0 o el colchón).
CashProjection projectCashFlow({
  required int startingLiquidCents,
  required DateTime today,
  required int variablePerDayCents,
  required List<CashFlowEvent> events,
  int floorCents = 0,
}) {
  final start = _localDay(today);
  final end = DateTime(start.year, start.month + 1, 0);
  final byDay = <DateTime, List<CashFlowEvent>>{};
  for (final e in events) {
    final d = _localDay(e.day);
    if (d.isBefore(start) || d.isAfter(end)) continue;
    (byDay[d] ??= []).add(e);
  }

  final days = <ProjectedDay>[];
  var bal = startingLiquidCents;
  DateTime? squeezeDay;
  int? squeezeBal;
  var squeezeOut = 0;
  var squeezeLabels = <String>[];

  for (var d = start; !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
    final dayEvents = byDay[d] ?? const <CashFlowEvent>[];
    var fixedOutToday = 0;
    final labels = <String>[];
    for (final e in dayEvents) {
      if (e.isOut) {
        bal -= e.cents;
        fixedOutToday += e.cents;
        labels.add(e.label);
      } else {
        bal += e.cents;
      }
    }
    if (variablePerDayCents > 0) {
      bal -= variablePerDayCents;
    }
    days.add(ProjectedDay(day: d, balanceCents: bal, events: dayEvents));
    if (squeezeDay == null && bal < floorCents) {
      squeezeDay = d;
      squeezeBal = bal;
      squeezeOut = fixedOutToday;
      squeezeLabels = labels;
    }
  }

  var minBal = startingLiquidCents;
  for (final d in days) {
    if (d.balanceCents < minBal) minBal = d.balanceCents;
  }

  return CashProjection(
    days: days,
    minBalanceCents: minBal,
    squeezeDay: squeezeDay,
    squeezeBalanceCents: squeezeBal,
    squeezeOutCents: squeezeOut,
    squeezeLabels: squeezeLabels,
  );
}

/// Frase de aprieto (sin juicios). Vacía si no hay aprieto.
String squeezePhrase(CashProjection p) {
  if (!p.hasSqueeze) return '';
  final day = p.squeezeDay!.day;
  final bal = p.squeezeBalanceCents ?? 0;
  final labels = p.squeezeLabels;
  if (labels.isEmpty) {
    return 'El día $day tu saldo proyectado sería '
        '${_bs(bal)}. Basado en lo que anotaste.';
  }
  final what = labels.length == 1
      ? labels.first
      : '${labels.take(labels.length - 1).join(', ')} y ${labels.last}';
  return 'El día $day vencen $what '
      '(${_bs(p.squeezeOutCents)}) y tu saldo proyectado sería ${_bs(bal)}. '
      'Basado en lo que anotaste.';
}

String _bs(int cents) {
  final neg = cents < 0;
  final v = cents.abs();
  final whole = v ~/ 100;
  final frac = (v % 100).toString().padLeft(2, '0');
  final s = 'Bs $whole,$frac';
  return neg ? '−$s' : s;
}

/// Sobrante positivo de sobres variables (para cierre de mes).
int variableSurplusCents(List<EnvelopeAmounts> envelopes) {
  var s = 0;
  for (final e in envelopes) {
    if (e.kind != EnvelopeKind.variable) continue;
    if (e.remainingCents > 0) s += e.remainingCents;
  }
  return s;
}
