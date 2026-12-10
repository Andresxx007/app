import 'package:bitacora/core/money/daily_allowance.dart';
import 'package:bitacora/core/money/month_plan_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ejemplo 3.9 del diseño', () {
    const income = 480000; // Bs 4.800
    final envelopes = [
      const EnvelopeAmounts(
        kind: EnvelopeKind.fixed,
        plannedCents: 120000,
        spentCents: 0,
      ), // alquiler
      const EnvelopeAmounts(
        kind: EnvelopeKind.fixed,
        plannedCents: 38000,
        spentCents: 0,
      ), // servicios
      const EnvelopeAmounts(
        kind: EnvelopeKind.variable,
        plannedCents: 30000,
        spentCents: 0,
      ), // pasajes
      const EnvelopeAmounts(
        kind: EnvelopeKind.variable,
        plannedCents: 120000,
        spentCents: 0,
      ), // comida
      const EnvelopeAmounts(
        kind: EnvelopeKind.variable,
        plannedCents: 50000,
        spentCents: 0,
      ), // combustible
      const EnvelopeAmounts(
        kind: EnvelopeKind.savings,
        plannedCents: 48000,
        spentCents: 0,
      ), // chanchito
      const EnvelopeAmounts(
        kind: EnvelopeKind.buffer,
        plannedCents: 20000,
        spentCents: 0,
      ), // colchón
    ];

    test('día 1: colchón fuera de Para gastar → Bs 66,66/día', () {
      final b = computePlanBreakdown(
        incomeReceivedCents: income,
        carryoverCents: 0,
        envelopes: envelopes,
        daysLeftInclToday: 30,
      );
      expect(b.unassignedCents, 54000);
      expect(b.committedCents, 226000);
      expect(b.toSpendCents, 200000);
      expect(b.perDayCents, 6666);
      expect(
        b.committedCents + b.toSpendCents + b.unassignedCents,
        income,
      );
    });

    test('día 5: alquiler pagado y 350 en comida → Bs 63,46/día', () {
      final day5 = [
        const EnvelopeAmounts(
          kind: EnvelopeKind.fixed,
          plannedCents: 120000,
          spentCents: 120000,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.fixed,
          plannedCents: 38000,
          spentCents: 0,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.variable,
          plannedCents: 30000,
          spentCents: 0,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.variable,
          plannedCents: 120000,
          spentCents: 35000,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.variable,
          plannedCents: 50000,
          spentCents: 0,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.savings,
          plannedCents: 48000,
          spentCents: 0,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.buffer,
          plannedCents: 20000,
          spentCents: 0,
        ),
      ];
      final b = computePlanBreakdown(
        incomeReceivedCents: income,
        carryoverCents: 0,
        envelopes: day5,
        daysLeftInclToday: 26,
      );
      expect(b.toSpendCents, 165000);
      expect(b.perDayCents, 6346);
      expect(b.committedCents, 38000 + 48000 + 20000);
    });

    test('variante: colchón sí es para gastar → Bs 71,15/día el día 5', () {
      final day5 = [
        const EnvelopeAmounts(
          kind: EnvelopeKind.fixed,
          plannedCents: 120000,
          spentCents: 120000,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.fixed,
          plannedCents: 38000,
          spentCents: 0,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.variable,
          plannedCents: 30000,
          spentCents: 0,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.variable,
          plannedCents: 120000,
          spentCents: 35000,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.variable,
          plannedCents: 50000,
          spentCents: 0,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.savings,
          plannedCents: 48000,
          spentCents: 0,
        ),
        const EnvelopeAmounts(
          kind: EnvelopeKind.buffer,
          plannedCents: 20000,
          spentCents: 0,
        ),
      ];
      final b = computePlanBreakdown(
        incomeReceivedCents: income,
        carryoverCents: 0,
        envelopes: day5,
        daysLeftInclToday: 26,
        bufferCountsAsSpendable: true,
      );
      expect(b.toSpendCents, 185000);
      expect(b.perDayCents, 7115);
    });
  });

  test('por asignar no usa días; por día usa daysLeftInMonth', () {
    expect(daysLeftInMonth(DateTime(2026, 2, 1)), 28);
    expect(daysLeftInMonth(DateTime(2024, 2, 1)), 29);
    expect(daysLeftInMonth(DateTime(2026, 4, 1)), 30);
    expect(daysLeftInMonth(DateTime(2026, 12, 1)), 31);
  });

  test('cuadre: diferencia exacta', () {
    expect(
      planGapCents(
        liquidBalanceCents: 300000,
        toSpendCents: 200000,
        committedPendingCents: 100000,
        unassignedCents: 0,
      ),
      0,
    );
    expect(
      planGapCents(
        liquidBalanceCents: 308500,
        toSpendCents: 200000,
        committedPendingCents: 100000,
        unassignedCents: 0,
      ),
      8500,
    );
  });

  test('interés de plazo fijo en centavos', () {
    // 1.640 Bs, 5 % anual, 180 días → 164000 * 500 * 180 / (10000*360) = 4100
    expect(
      termDepositInterestCents(
        capitalCents: 164000,
        rateBps: 500,
        days: 180,
      ),
      4100,
    );
  });

  group('proyección de caja', () {
    test('detecta el día de menor saldo con un pago fijo', () {
      // Hoy 1 dic, saldo 3000, 100/día variable, alquiler 1580 el día 18.
      final p = projectCashFlow(
        startingLiquidCents: 300000,
        today: DateTime(2026, 12, 1),
        variablePerDayCents: 10000,
        events: [
          CashFlowEvent(
            day: DateTime(2026, 12, 18),
            cents: 158000,
            label: 'Alquiler',
            kind: CashEventKind.fixedOut,
          ),
        ],
      );
      expect(p.hasSqueeze, isTrue);
      expect(p.squeezeDay, DateTime(2026, 12, 18));
      // 3000 - 17*100 = 1300 antes del 18; el 18: -1580 -100 = -380
      expect(p.squeezeBalanceCents, -38000);
      expect(p.minBalanceCents, lessThan(0));
      expect(squeezePhrase(p), contains('día 18'));
      expect(squeezePhrase(p), contains('Basado en lo que anotaste'));
    });

    test('un cobro esperado evita el aprieto', () {
      final p = projectCashFlow(
        startingLiquidCents: 200000,
        today: DateTime(2026, 12, 1),
        variablePerDayCents: 5000,
        floorCents: 0,
        events: [
          CashFlowEvent(
            day: DateTime(2026, 12, 10),
            cents: 150000,
            label: 'Alquiler',
            kind: CashEventKind.fixedOut,
          ),
          CashFlowEvent(
            day: DateTime(2026, 12, 9),
            cents: 200000,
            label: 'Sueldo',
            kind: CashEventKind.incomeIn,
          ),
        ],
      );
      expect(p.hasSqueeze, isFalse);
      expect(p.minBalanceCents, greaterThanOrEqualTo(0));
    });

    test('fiados y documentos del auto pesan en el aprieto', () {
      final p = projectCashFlow(
        startingLiquidCents: 250000,
        today: DateTime(2026, 12, 1),
        variablePerDayCents: 0,
        events: [
          CashFlowEvent(
            day: DateTime(2026, 12, 15),
            cents: 80000,
            label: 'Fiado Doña Rosa',
            kind: CashEventKind.fixedOut,
          ),
          CashFlowEvent(
            day: DateTime(2026, 12, 20),
            cents: 220000,
            label: 'SOAT',
            kind: CashEventKind.fixedOut,
          ),
        ],
      );
      expect(p.hasSqueeze, isTrue);
      expect(p.squeezeDay, DateTime(2026, 12, 20));
      expect(p.squeezeLabels, contains('SOAT'));
      expect(squeezePhrase(p), contains('SOAT'));
      final labels = p.days
          .expand((d) => d.events)
          .where((e) => e.isOut)
          .map((e) => e.label)
          .toSet();
      expect(labels, containsAll(['Fiado Doña Rosa', 'SOAT']));
    });

    test('sobrante variable para cierre', () {
      expect(
        variableSurplusCents(const [
          EnvelopeAmounts(
            kind: EnvelopeKind.variable,
            plannedCents: 120000,
            spentCents: 108000,
          ),
          EnvelopeAmounts(
            kind: EnvelopeKind.variable,
            plannedCents: 30000,
            spentCents: 26000,
          ),
          EnvelopeAmounts(
            kind: EnvelopeKind.fixed,
            plannedCents: 100000,
            spentCents: 0,
          ),
        ]),
        12000 + 4000,
      );
    });
  });
}
