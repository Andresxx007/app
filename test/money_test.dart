import 'package:bitacora/core/money/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money.parse', () {
    test('coma decimal', () {
      expect(Money.parse('182,40'), 18240);
      expect(Money.parse('0,29'), 29);
    });

    test('miles con punto y decimal con coma', () {
      expect(Money.parse('1.234,56'), 123456);
    });

    test('punto solo con 3 dígitos = miles', () {
      expect(Money.parse('1.234'), 123400);
    });

    test('punto decimal', () {
      expect(Money.parse('182.40'), 18240);
    });

    test('vacío = 0', () {
      expect(Money.parse(''), 0);
      expect(Money.parse('  '), 0);
    });

    test('inválido lanza', () {
      expect(() => Money.parse('abc'), throwsFormatException);
    });
  });

  group('Money.convert', () {
    test('usd a bob con rateE4 69600', () {
      // 1.00 USD → 6.96 Bs = 696 centavos
      expect(Money.usdToBob(100, 69600), 696);
    });

    test('bob a usd', () {
      expect(Money.bobToUsd(696, 69600), 100);
    });
  });
}
