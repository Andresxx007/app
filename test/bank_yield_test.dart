import 'package:bitacora/core/money/bank_yield.dart';
import 'package:flutter_test/flutter_test.dart';

int _net(List<int> days, {int rate = 200, int tax = 1300}) =>
    BankYield.netCents(days, rateBps: rate, taxBps: tax);

void main() {
  test('10.000 Bs × 30 días al 2 % neto = 14,50', () {
    expect(_net(List.filled(30, 1000000)), 1450);
  });

  test('50.000 Bs × 31 días neto = 74,92', () {
    expect(_net(List.filled(31, 5000000)), 7492);
  });

  test('saldo partido 20.000 / 10.000 en 30 días = 21,75', () {
    final days = [
      ...List.filled(15, 2000000),
      ...List.filled(15, 1000000),
    ];
    expect(_net(days), 2175);
  });

  test('USD a 0,10 % también retiene', () {
    final net = _net(List.filled(360, 100000), rate: 10);
    // 1.000 USD × 0,10 % × 0,87 ≈ 0,87 USD
    expect(net, 87);
  });

  test('saldo negativo no genera interés ese día', () {
    expect(_net(List.filled(30, -500)), 0);
  });

  test('sin retención el neto es igual al bruto', () {
    final r = BankYield.compute(
      List.filled(30, 1000000),
      rateBps: 200,
      taxBps: 0,
    );
    expect(r.taxCents, 0);
    expect(r.netCents, r.grossCents);
    expect(r.grossCents, 1667);
  });

  test('bruto = neto + retención', () {
    final r = BankYield.compute(
      List.filled(30, 1000000),
      rateBps: 200,
      taxBps: 1300,
    );
    expect(r.grossCents, 1667);
    expect(r.netCents, 1450);
    expect(r.taxCents, 217);
  });

  test('tasa en cero no genera interés', () {
    expect(_net(List.filled(30, 1000000), rate: 0), 0);
  });

  test('referencias por moneda', () {
    expect(BankYield.referenceRateBps('BOB'), 200);
    expect(BankYield.referenceRateBps('USD'), 10);
    expect(BankYield.referenceTaxBps, 1300);
  });

  test('porcentajes: formato y lectura', () {
    expect(BankYield.formatBps(200), '2,00 %');
    expect(BankYield.formatBps(10), '0,10 %');
    expect(BankYield.formatBps(1300), '13,00 %');
    expect(BankYield.parsePercentToBps('2'), 200);
    expect(BankYield.parsePercentToBps('0,1'), 10);
    expect(BankYield.parsePercentToBps('13.5 %'), 1350);
    expect(BankYield.parsePercentToBps('abc'), isNull);
    expect(BankYield.parsePercentToBps('101'), isNull);
    expect(BankYield.parsePercentToBps(''), isNull);
  });
}
