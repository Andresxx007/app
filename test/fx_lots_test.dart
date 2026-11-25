import 'package:bitacora/core/money/fx_lots.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Libro del ejemplo de la especificación, calculado a mano:
  //   lote 1: USD 100,00 a Bs 9,50  → costo Bs   950,00
  //   lote 2: USD 220,00 a Bs 10,00 → costo Bs 2.200,00
  //   total : USD 320,00            → costo Bs 3.150,00
  List<Lot> book() => [
    Lot(1, DateTime(2026, 9, 1), 95000, 10000),
    Lot(2, DateTime(2026, 10, 1), 100000, 22000),
  ];

  group('3 casos calculados a mano', () {
    test('caso 1: «Tus USD 320 te costaron Bs 3.150… +Bs 610»', () {
      final lots = book();
      expect(remainingCents(lots), 32000);
      expect(remainingCostBobCents(lots), 315000);
      // Hoy a Bs 11,75: 320 × 11,75 = Bs 3.760,00.
      expect(remainingValueBobCents(lots, 117500), 376000);
      expect(unrealizedGainBobCents(lots, 117500), 61000);
      // Promedio: 3.150 / 320 = 9,84375 → 98.438 (mitad hacia arriba).
      expect(averageRateE4(lots), 98438);
    });

    test('caso 2: una venta que consume dos lotes', () {
      final lots = book();
      // Vendo USD 150 a Bs 11,00: 100 del lote 1 y 50 del lote 2.
      final d = disposeFifo(lots, 15000, 110000);
      expect(d.uses.length, 2);
      expect(d.uses[0].lotId, 1);
      expect(d.uses[0].usedCents, 10000);
      expect(d.uses[0].costBobCents, 95000);
      expect(d.uses[0].proceedsBobCents, 110000);
      expect(d.uses[1].lotId, 2);
      expect(d.uses[1].usedCents, 5000);
      expect(d.uses[1].costBobCents, 50000);
      expect(d.uses[1].proceedsBobCents, 55000);
      // Recibo Bs 1.650,00, costo Bs 1.450,00 → ganancia Bs 200,00.
      expect(d.proceedsBobCents, 165000);
      expect(d.knownCostBobCents, 145000);
      expect(d.gainBobCents, 20000);
      // Quedan USD 170 del lote 2: costo 1.700, hoy 1.997,50 → +297,50.
      expect(remainingCents(lots), 17000);
      expect(lots[0].remainingCents, 0);
      expect(lots[1].remainingCents, 17000);
      expect(remainingCostBobCents(lots), 170000);
      expect(unrealizedGainBobCents(lots, 117500), 29750);
    });

    test('caso 3: pérdida cuando el dólar baja', () {
      final lots = [Lot(1, DateTime(2026, 11, 1), 120000, 5000)];
      // USD 50 a Bs 12,00 = Bs 600,00. Hoy a 11,75 = Bs 587,50 → −12,50.
      expect(unrealizedGainBobCents(lots, 117500), -1250);
      // Vendo todo a 11,50: Bs 575,00 → −25,00 realizado.
      final d = disposeFifo(lots, 5000, 115000);
      expect(d.proceedsBobCents, 57500);
      expect(d.gainBobCents, -2500);
    });
  });

  group('reglas del libro', () {
    test('vender más de lo que hay falla y no toca los lotes', () {
      final lots = book();
      expect(
        () => disposeFifo(lots, 32001, 117500),
        throwsA(
          isA<InsufficientLotsError>().having(
            (e) => e.missingCents,
            'falta',
            1,
          ),
        ),
      );
      expect(remainingCents(lots), 32000);
    });

    test('cantidad cero o negativa se rechaza', () {
      expect(() => disposeFifo(book(), 0, 69600), throwsArgumentError);
      expect(() => disposeFifo(book(), -5, 69600), throwsArgumentError);
    });

    test('promedio de un solo lote es su cambio', () {
      expect(averageRateE4([Lot(1, DateTime(2026), 69600, 1000)]), 69600);
    });

    test('promedio sin lotes o sin costo conocido es nulo', () {
      expect(averageRateE4(const []), isNull);
      expect(averageRateE4([Lot(1, DateTime(2026), null, 1000)]), isNull);
    });

    test('el orden es por fecha, no por el orden de la lista', () {
      final lots = [
        Lot(2, DateTime(2026, 10, 1), 100000, 22000),
        Lot(1, DateTime(2026, 9, 1), 95000, 10000),
      ];
      final d = disposeFifo(lots, 10000, 110000);
      expect(d.uses.single.lotId, 1);
    });

    test('redondeo de montos pequeños: mitad hacia afuera del cero', () {
      // USD 0,01 a Bs 6,96 = 6,96 centavos → 7.
      expect(fxBobCents(1, 69600), 7);
      // USD 0,03 a Bs 6,96 = 20,88 → 21.
      expect(fxBobCents(3, 69600), 21);
      // Justo la mitad: 1 × 0,5 centavo → 1 (hacia arriba).
      expect(fxBobCents(1, 5000), 1);
      // Menos de la mitad: 1 × 0,4999 → 0.
      expect(fxBobCents(1, 4999), 0);
      // Negativos simétricos.
      expect(fxBobCents(-1, 5000), -1);
    });

    test('lotes sin costo conocido no entran en costo ni ganancia', () {
      final lots = [
        Lot(1, DateTime(2026, 8, 1), null, 10000),
        Lot(2, DateTime(2026, 9, 1), 100000, 10000),
      ];
      expect(remainingCents(lots), 20000);
      expect(knownCostRemainingCents(lots), 10000);
      expect(remainingCostBobCents(lots), 100000);
      expect(unrealizedGainBobCents(lots, 117500), 17500);
      expect(averageRateE4(lots), 100000);
      // La salida más antigua es la del lote sin costo: no hay ganancia.
      final d = disposeFifo(lots, 10000, 117500);
      expect(d.unknownCostCents, 10000);
      expect(d.knownCostBobCents, 0);
      expect(d.gainBobCents, 0);
      expect(d.uses.single.gainBobCents, isNull);
    });

    test('lo que queda + lo consumido = lo comprado (varias salidas)', () {
      final lots = [
        Lot(1, DateTime(2026, 1, 1), 69600, 1234),
        Lot(2, DateTime(2026, 2, 1), 70100, 5678),
        Lot(3, DateTime(2026, 3, 1), 69900, 999),
      ];
      final bought = remainingCents(lots);
      var consumed = 0;
      for (final q in [7, 1000, 2500, 3]) {
        consumed += disposeFifo(lots, q, 69700).usedCents;
      }
      expect(remainingCents(lots) + consumed, bought);
      expect(lots.every((l) => l.remainingCents >= 0), isTrue);
    });
  });
}
