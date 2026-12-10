import 'package:bitacora/features/hoy/narrator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sin datos no dice nada', () {
    expect(narrate(const NarratorInput()), isEmpty);
  });

  test('presupuesto con saldo: días y resto', () {
    final r = narrate(const NarratorInput(
      budget: NarratorBudget(
        limitCents: 320000,
        spentCents: 248000,
        daysLeft: 6,
      ),
    ));
    expect(r, ['Te quedan 6 días y 720,00 Bs del presupuesto.']);
  });

  test('último día usa singular', () {
    final r = narrate(const NarratorInput(
      budget: NarratorBudget(
        limitCents: 10000,
        spentCents: 4000,
        daysLeft: 1,
      ),
    ));
    expect(r, ['Te queda 1 día y 60,00 Bs del presupuesto.']);
  });

  test('presupuesto pasado: exceso y días', () {
    final r = narrate(const NarratorInput(
      budget: NarratorBudget(
        limitCents: 100000,
        spentCents: 112550,
        daysLeft: 4,
      ),
    ));
    expect(r, ['Pasaste el presupuesto en 125,50 Bs. Quedan 4 días.']);
  });

  test('sin presupuesto o sin días no hay frase de presupuesto', () {
    expect(
      narrate(const NarratorInput(
        budget: NarratorBudget(limitCents: 0, spentCents: 0, daysLeft: 5),
      )),
      isEmpty,
    );
    expect(
      narrate(const NarratorInput(
        budget: NarratorBudget(limitCents: 100, spentCents: 0, daysLeft: 0),
      )),
      isEmpty,
    );
  });

  test('dos categorías con gasto; empate o una sola no genera frase', () {
    final r = narrate(const NarratorInput(topCategories: [
      NarratorCategory('Comida', 124000),
      NarratorCategory('Transporte', 45050),
    ]));
    expect(r, [
      'Este mes gastaste más en Comida (1.240,00 Bs) que en Transporte (450,50 Bs).',
    ]);
    expect(
      narrate(const NarratorInput(topCategories: [
        NarratorCategory('Comida', 5000),
        NarratorCategory('Transporte', 5000),
      ])),
      isEmpty,
    );
    expect(
      narrate(const NarratorInput(
          topCategories: [NarratorCategory('Comida', 5000)])),
      isEmpty,
    );
  });

  test('vencimientos de mañana: cobro y pago', () {
    final r = narrate(const NarratorInput(loansDueTomorrow: [
      NarratorLoanDue(
          lent: true, person: 'maría', cents: 50000, currency: 'BOB'),
      NarratorLoanDue(
          lent: false, person: 'Pedro', cents: 100000, currency: 'BOB'),
    ]));
    expect(r, [
      'María debe pagarte mañana 500,00 Bs.',
      'Mañana vence el préstamo de Pedro: 1.000,00 Bs.',
    ]);
  });

  test('cierre de fiado mañana', () {
    final r = narrate(const NarratorInput(tabsClosingTomorrow: [
      NarratorTabClosing(name: 'doña Rosa', cents: 42050, currency: 'BOB'),
    ]));
    expect(r, [
      'Mañana cierras en Doña Rosa: debes 420,50 Bs.',
    ]);
  });

  test('máximo 3 frases, vencimientos primero', () {
    final r = narrate(const NarratorInput(
      loansDueTomorrow: [
        NarratorLoanDue(
            lent: true, person: 'Ana', cents: 10000, currency: 'BOB'),
        NarratorLoanDue(
            lent: true, person: 'Luis', cents: 20000, currency: 'BOB'),
        NarratorLoanDue(
            lent: true, person: 'Eva', cents: 30000, currency: 'BOB'),
      ],
      budget: NarratorBudget(limitCents: 1000, spentCents: 100, daysLeft: 3),
      topCategories: [
        NarratorCategory('A', 900),
        NarratorCategory('B', 100),
      ],
    ));
    expect(r.length, 3);
    expect(r[0], startsWith('Ana'));
    expect(r[1], startsWith('Luis'));
    expect(r[2], startsWith('Te quedan'));
  });

  test('sin juicios ni adjetivos', () {
    final r = narrate(const NarratorInput(
      budget: NarratorBudget(limitCents: 100, spentCents: 500, daysLeft: 2),
      topCategories: [
        NarratorCategory('Comida', 500),
        NarratorCategory('Ropa', 100),
      ],
    )).join(' ').toLowerCase();
    for (final w in ['demasiado', 'mucho', 'cuidado', 'deberías', 'mal']) {
      expect(r.contains(w), isFalse, reason: w);
    }
  });
}

