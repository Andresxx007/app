/// Interés opcional de una cuenta de banco (solo si el usuario lo activa).
///
/// Fórmula (año comercial de 360 días):
///   interés bruto = suma de los saldos de cierre de cada día × tasa anual ÷ 360
///   interés neto  = bruto − retención
/// Todo en centavos enteros; las tasas van en basis points (200 = 2,00 %).
/// Las tasas de referencia NO están verificadas: las edita el usuario.
class BankYield {
  const BankYield._();

  /// Referencia sin verificar: caja de ahorro en bolivianos.
  static const referenceBobRateBps = 200;

  /// Referencia sin verificar: caja de ahorro en dólares.
  static const referenceUsdRateBps = 10;

  /// Referencia sin verificar: retención sobre el interés.
  static const referenceTaxBps = 1300;

  static int referenceRateBps(String currency) =>
      currency == 'USD' ? referenceUsdRateBps : referenceBobRateBps;

  /// Interés del período a partir de los saldos de cierre de cada día.
  static ({int grossCents, int taxCents, int netCents}) compute(
    List<int> closingCents, {
    required int rateBps,
    required int taxBps,
  }) {
    var daySum = 0;
    for (final raw in closingCents) {
      daySum += raw < 0 ? 0 : raw;
    }
    final gross = _divRound(daySum * rateBps, 10000 * 360);
    final net = _divRound(gross * (10000 - taxBps), 10000);
    return (grossCents: gross, taxCents: gross - net, netCents: net);
  }

  /// Solo el interés neto (centavos).
  static int netCents(
    List<int> closingCents, {
    required int rateBps,
    required int taxBps,
  }) =>
      compute(closingCents, rateBps: rateBps, taxBps: taxBps).netCents;

  static int _divRound(int n, int d) {
    if (n <= 0 || d <= 0) return 0;
    return (n + d ~/ 2) ~/ d;
  }

  /// "2,00 %" a partir de basis points.
  static String formatBps(int bps) {
    final whole = bps ~/ 100;
    final frac = (bps % 100).toString().padLeft(2, '0');
    return '$whole,$frac %';
  }

  /// Tasa anual efectiva a partir del interés real que pagó el banco.
  /// [capitalCents] ≈ saldo promedio del período; [days] del período.
  /// `interés ≈ capital × tasa × días / (10.000 × 360)`.
  static int effectiveAnnualBps({
    required int capitalCents,
    required int interestCents,
    required int days,
  }) {
    if (capitalCents <= 0 || interestCents <= 0 || days <= 0) return 0;
    return (interestCents * 10000 * 360) ~/ (capitalCents * days);
  }

  /// Proyección simple: aportes mensuales + interés mensual (tasa/12).
  /// Devuelve (total, de los cuales interés).
  static ({int totalCents, int interestCents}) projectMonthlySavings({
    required int startCents,
    required int monthlyCents,
    required int months,
    required int rateBps,
  }) {
    if (months <= 0) {
      return (totalCents: startCents < 0 ? 0 : startCents, interestCents: 0);
    }
    var bal = startCents < 0 ? 0 : startCents;
    final beforeInterest = bal + monthlyCents * months;
    for (var i = 0; i < months; i++) {
      if (monthlyCents > 0) bal += monthlyCents;
      if (rateBps > 0 && bal > 0) {
        bal += (bal * rateBps) ~/ (10000 * 12);
      }
    }
    final interest = bal - beforeInterest;
    return (
      totalCents: bal,
      interestCents: interest < 0 ? 0 : interest,
    );
  }

  /// "2,5" → 250 bps. Acepta coma o punto; nulo si no es un porcentaje válido.
  static int? parsePercentToBps(String input) {
    var s = input.trim().replaceAll('%', '').replaceAll(' ', '');
    if (s.isEmpty) return null;
    s = s.replaceAll(',', '.');
    final m = RegExp(r'^(\d{1,3})(?:\.(\d{1,2}))?$').firstMatch(s);
    if (m == null) return null;
    final whole = int.parse(m.group(1)!);
    final frac = int.parse((m.group(2) ?? '').padRight(2, '0'));
    final bps = whole * 100 + frac;
    return bps > 10000 ? null : bps;
  }

  /// Saldo al cierre de [day] (hora local), después de los movimientos de ese día.
  static int closingBalance({
    required int initialCents,
    required List<({DateTime date, String kind, int amount})> txs,
    required DateTime day,
    required int Function(String kind, int amount) signed,
  }) {
    final end = DateTime(day.year, day.month, day.day, 23, 59, 59);
    var bal = initialCents;
    for (final t in txs) {
      final local = t.date.toLocal();
      if (!local.isAfter(end)) {
        bal += signed(t.kind, t.amount);
      }
    }
    return bal;
  }

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Último día del mes anterior a [now] (mes ya cerrado).
  static DateTime lastClosedMonthEnd(DateTime now) {
    final first = DateTime(now.year, now.month, 1);
    return first.subtract(const Duration(days: 1));
  }

  static List<DateTime> daysAfterUntil(DateTime after, DateTime until) {
    final start = dateOnly(after).add(const Duration(days: 1));
    final end = dateOnly(until);
    if (start.isAfter(end)) return const [];
    final out = <DateTime>[];
    var d = start;
    while (!d.isAfter(end)) {
      out.add(d);
      d = d.add(const Duration(days: 1));
    }
    return out;
  }
}
