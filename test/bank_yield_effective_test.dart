import 'package:bitacora/core/money/bank_yield.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tasa efectiva anual desde interés real', () {
    // capital 100.000 Bs, 30 días, interés 164 Bs → ≈ 1,97 % (197 bps)
    final bps = BankYield.effectiveAnnualBps(
      capitalCents: 10000000,
      interestCents: 16400,
      days: 30,
    );
    expect(bps, 196); // 16400*10000*360/(10000000*30)=196
  });

  test('proyección mensual con aportes', () {
    final p = BankYield.projectMonthlySavings(
      startCents: 0,
      monthlyCents: 10000,
      months: 12,
      rateBps: 200,
    );
    expect(p.totalCents, greaterThan(120000));
    expect(p.interestCents, greaterThan(0));
    expect(p.totalCents, p.interestCents + 120000);
  });
}
