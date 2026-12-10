import 'package:bitacora/core/notifications/money_reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// Reloj falso: martes 24 de noviembre de 2026.
final _morning = DateTime(2026, 11, 24, 7, 30);
final _afternoon = DateTime(2026, 11, 24, 15);

MoneyLoanInfo _loan(int id, {required bool lent, required DateTime due, int cents = 50000}) =>
    MoneyLoanInfo(
      id: id,
      person: lent ? 'maría' : 'pedro',
      lent: lent,
      dueDay: due,
      remainingCents: cents,
      currency: 'BOB',
    );

MoneyRuleInfo _rule(
  int id, {
  bool income = false,
  required DateTime due,
  bool remind = true,
  bool active = true,
  String title = 'Internet',
}) =>
    MoneyRuleInfo(
      id: id,
      title: title,
      income: income,
      nextDueDay: due,
      cents: 18000,
      currency: 'BOB',
      remind: remind,
      active: active,
    );

void main() {
  setUpAll(() => initializeDateFormatting('es_BO'));

  group('cobros y pagos de préstamos', () {
    test('cobro: un día antes y el mismo día, a las 9:00, con texto del spec', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(loans: [_loan(1, lent: true, due: DateTime(2026, 11, 27))]),
        _morning,
      );
      expect(plan.map((r) => r.key), ['loan:1:due-1d', 'loan:1:due-0d']);
      expect(plan[0].fireAt, DateTime(2026, 11, 26, 9));
      expect(plan[0].title, 'María te debe 500,00 Bs y vence mañana');
      expect(plan[1].fireAt, DateTime(2026, 11, 27, 9));
      expect(plan[1].title, 'María te debe 500,00 Bs y vence hoy');
    });

    test('pago: solo un día antes', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(loans: [_loan(2, lent: false, due: DateTime(2026, 11, 27))]),
        _morning,
      );
      expect(plan.single.key, 'loan:2:due-1d');
      expect(plan.single.title, 'Vence mañana: préstamo con Pedro, 500,00 Bs');
    });

    test('préstamo pagado (sin saldo) no avisa', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(
          loans: [_loan(3, lent: true, due: DateTime(2026, 11, 27), cents: 0)],
        ),
        _morning,
      );
      expect(plan, isEmpty);
    });

    test('nunca en el pasado: si ya pasaron las 9:00, el de hoy no sale', () {
      final input = MoneyPlanInput(
        loans: [_loan(4, lent: true, due: DateTime(2026, 11, 24))],
      );
      expect(buildMoneyPlan(input, _morning).single.key, 'loan:4:due-0d');
      expect(buildMoneyPlan(input, _afternoon), isEmpty);
    });

    test('más allá de 14 días no se programa', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(loans: [_loan(5, lent: false, due: DateTime(2026, 12, 20))]),
        _morning,
      );
      expect(plan, isEmpty);
    });
  });

  group('cierre de fiado', () {
    test('un día antes y el día del cierre', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(
          tabs: [
            MoneyTabClosing(
              id: 9,
              name: 'doña Rosa',
              closingDay: DateTime(2026, 11, 27),
              balanceCents: 42050,
              currency: 'BOB',
            ),
          ],
        ),
        _morning,
      );
      expect(plan.map((r) => r.key), [
        'tab:9:2026-11-27:due-1d',
        'tab:9:2026-11-27:due-0d',
      ]);
      expect(plan[0].title, 'Mañana cierras en Doña Rosa: debes 420,50 Bs');
      expect(plan[1].title, 'Hoy cierras en Doña Rosa: debes 420,50 Bs');
    });

    test('sin saldo no avisa', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(
          tabs: [
            MoneyTabClosing(
              id: 1,
              name: 'Tienda',
              closingDay: DateTime(2026, 11, 27),
              balanceCents: 0,
              currency: 'BOB',
            ),
          ],
        ),
        _morning,
      );
      expect(plan, isEmpty);
    });
  });

  group('recurrentes e ingresos', () {
    test('recurrente: el día anterior; la clave incluye la fecha', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(rules: [_rule(7, due: DateTime(2026, 11, 26))]),
        _morning,
      );
      expect(plan.single.key, 'rule:7:2026-11-26:due-1d');
      expect(plan.single.fireAt, DateTime(2026, 11, 25, 9));
      expect(plan.single.title, 'Vence mañana: Internet, 180,00 Bs');
    });

    test('respeta «Avisarme» apagado y reglas pausadas', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(rules: [
          _rule(8, due: DateTime(2026, 11, 26), remind: false),
          _rule(9, due: DateTime(2026, 11, 26), active: false),
        ]),
        _morning,
      );
      expect(plan, isEmpty);
    });

    test('ingreso esperado: «Mañana cobras» con el nombre en el cuerpo', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(
          rules: [_rule(10, income: true, due: DateTime(2026, 11, 30), title: 'Sueldo')],
        ),
        _morning,
      );
      expect(plan.single.title, 'Mañana cobras: 180,00 Bs');
      expect(plan.single.body, 'Sueldo');
      expect(plan.single.priority, MoneyPriority.expectedIncome);
    });

    test('al registrar u omitir, la fecha cambia y la clave vieja desaparece', () {
      final before = buildMoneyPlan(
        MoneyPlanInput(rules: [_rule(11, due: DateTime(2026, 11, 26))]),
        _morning,
      ).map((r) => r.key);
      final after = buildMoneyPlan(
        MoneyPlanInput(rules: [_rule(11, due: DateTime(2026, 12, 26))]),
        _morning,
      ).map((r) => r.key);
      expect(before, ['rule:11:2026-11-26:due-1d']);
      expect(after, isEmpty); // fuera de los 14 días
    });
  });

  group('tope de 3 por día', () {
    final busyDay = DateTime(2026, 11, 26);
    MoneyPlanInput busy() => MoneyPlanInput(
          loans: [
            _loan(1, lent: true, due: busyDay), // vence hoy (26)
            _loan(2, lent: false, due: DateTime(2026, 11, 27)), // vence mañana
          ],
          rules: [
            _rule(3, due: DateTime(2026, 11, 27)), // vence mañana
            _rule(4, income: true, due: DateTime(2026, 11, 27), title: 'Sueldo'),
          ],
          fxFireAt: DateTime(2026, 11, 26, 9),
        );

    test('con 5 avisos el mismo día: quedan los 2 más importantes y un resumen', () {
      final plan = buildMoneyPlan(busy(), _morning)
          .where((r) => r.fireAt.day == 26)
          .toList();
      expect(plan, hasLength(3));
      expect(
        plan.map((r) => r.key),
        containsAll(['loan:1:due-0d', 'loan:2:due-1d', 'summary:2026-11-26']),
      );
      final summary = plan.firstWhere((r) => r.key.startsWith('summary:'));
      expect(summary.title, 'Tienes 5 avisos de dinero hoy');
      // Vence hoy gana a vence mañana; el ingreso y el cambio quedan en el resumen.
      expect(plan.map((r) => r.key), isNot(contains('fx:stale:2026-11-26')));
    });

    test('nunca hay más de 3 en un día en 14 días', () {
      final plan = buildMoneyPlan(busy(), _morning);
      final perDay = <int, int>{};
      for (final r in plan) {
        perDay[r.fireAt.day] = (perDay[r.fireAt.day] ?? 0) + 1;
      }
      expect(perDay.values.every((n) => n <= moneyDailyCap), isTrue);
    });

    test('los avisos de presupuesto de hoy cuentan dentro del tope', () {
      final input = MoneyPlanInput(
        loans: [
          _loan(1, lent: true, due: DateTime(2026, 11, 24)),
          _loan(2, lent: true, due: DateTime(2026, 11, 25)),
        ],
      );
      expect(buildMoneyPlan(input, _morning).where((r) => r.fireAt.day == 24), hasLength(2));
      expect(
        buildMoneyPlan(input, _morning, usedToday: 2).where((r) => r.fireAt.day == 24),
        hasLength(1),
      );
      expect(
        buildMoneyPlan(input, _morning, usedToday: 3).where((r) => r.fireAt.day == 24),
        isEmpty,
      );
    });
  });

  group('tipo de cambio viejo', () {
    test('sin dólares no avisa', () {
      expect(
        nextFxNoticeAt(hasUsd: false, rateUpdatedAt: DateTime(2026, 11, 1), now: _morning),
        isNull,
      );
    });

    test('con cambio de hace más de 3 días: hoy a las 9:00', () {
      expect(
        nextFxNoticeAt(hasUsd: true, rateUpdatedAt: DateTime(2026, 11, 18), now: _morning),
        DateTime(2026, 11, 24, 9),
      );
    });

    test('con cambio reciente: cuando cumpla más de 3 días', () {
      expect(
        nextFxNoticeAt(hasUsd: true, rateUpdatedAt: DateTime(2026, 11, 23, 10), now: _morning),
        DateTime(2026, 11, 27, 9),
      );
    });

    test('si hoy ya pasaron las 9:00, mañana (nunca en el pasado)', () {
      expect(
        nextFxNoticeAt(hasUsd: true, rateUpdatedAt: DateTime(2026, 11, 1), now: _afternoon),
        DateTime(2026, 11, 25, 9),
      );
    });

    test('como mucho una vez cada 3 días', () {
      expect(
        nextFxNoticeAt(
          hasUsd: true,
          rateUpdatedAt: DateTime(2026, 11, 1),
          now: _morning,
          lastNoticeAt: DateTime(2026, 11, 23, 9),
        ),
        DateTime(2026, 11, 26, 9),
      );
    });

    test('un aviso ya programado se mantiene igual', () {
      final pending = DateTime(2026, 11, 25, 9);
      expect(
        nextFxNoticeAt(
          hasUsd: true,
          rateUpdatedAt: DateTime(2026, 11, 1),
          now: _morning,
          pendingFireAt: pending,
        ),
        pending,
      );
    });

    test('texto del spec', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(fxFireAt: DateTime(2026, 11, 24, 9)),
        _morning,
      );
      expect(plan.single.title, 'Actualiza tu tipo de cambio: tienes dólares guardados');
    });
  });

  group('presupuesto al 80 % y 100 %', () {
    MoneyBudgetState s(int spent) => MoneyBudgetState(
          categoryId: 3,
          categoryName: 'Comida',
          limitCents: 100000,
          spentCents: spent,
          currency: 'BOB',
        );

    test('bajo el 80 %: nada', () {
      expect(budgetAlertsToSend([s(79999)], '2026-11', {}), isEmpty);
    });

    test('al 80 %: una vez por categoría, mes y umbral', () {
      final a = budgetAlertsToSend([s(80000)], '2026-11', {});
      expect(a.single.key, 'budget:3:2026-11:80');
      expect(a.single.title, 'Ya usaste el 80 % de Comida este mes. Quedan 200,00 Bs');
      expect(budgetAlertsToSend([s(85000)], '2026-11', {'budget:3:2026-11:80'}), isEmpty);
      expect(budgetAlertsToSend([s(85000)], '2026-12', {'budget:3:2026-11:80'}), hasLength(1));
    });

    test('al pasar el 100 %: aviso propio y marca también el 80 %', () {
      final a = budgetAlertsToSend([s(112000)], '2026-11', {});
      expect(a.single.key, 'budget:3:2026-11:100');
      expect(a.single.title, 'Pasaste el presupuesto de Comida en 120,00 Bs');
      expect(a.single.markKeys, containsAll(['budget:3:2026-11:80', 'budget:3:2026-11:100']));
    });

    test('justo en el 100 % todavía no lo pasó', () {
      expect(budgetAlertsToSend([s(100000)], '2026-11', {}).single.key, 'budget:3:2026-11:80');
    });
  });

  group('cierre del día', () {
    test('a su hora, con el número de movimientos', () {
      final plan = buildMoneyPlan(
        const MoneyPlanInput(
          closeDay: MoneyCloseDay(hour: 20, minute: 30, movementsToday: 4),
        ),
        _afternoon,
      );
      expect(plan.single.fireAt, DateTime(2026, 11, 24, 20, 30));
      expect(plan.single.title, '¿Cerramos el día? Anotaste 4 movimientos.');
      expect(plan.single.payload, closeDayPayload);
    });

    test('con 0 movimientos no se envía', () {
      final plan = buildMoneyPlan(
        const MoneyPlanInput(
          closeDay: MoneyCloseDay(hour: 20, minute: 30, movementsToday: 0),
        ),
        _afternoon,
      );
      expect(plan, isEmpty);
    });
  });

  test('ids de notificación estables y en su propio rango', () {
    final a = moneyNotificationId('loan:1:due-1d');
    expect(a, moneyNotificationId('loan:1:due-1d'));
    expect(a, isNot(moneyNotificationId('loan:1:due-0d')));
    expect(a, inInclusiveRange(1500000000, 1999999999));
  });
}
