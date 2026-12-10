import 'package:bitacora/core/notifications/money_reminders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DPF avisa a 7 días y al vencer', () {
    final now = DateTime(2026, 12, 1, 8);
    final mature = DateTime(2026, 12, 10);
    final plan = moneyCandidates(
      MoneyPlanInput(
        termDeposits: [
          MoneyTermDeposit(
            id: 1,
            name: 'DPF BNB',
            matureDay: mature,
            payoutCents: 168100,
            currency: 'BOB',
          ),
        ],
      ),
      now,
    );
    final keys = plan.map((r) => r.key).toSet();
    expect(keys, contains('dpf:1:2026-12-10:7d'));
    expect(keys, contains('dpf:1:2026-12-10:0d'));
    expect(
      plan.where((r) => r.key.endsWith(':7d')).single.title,
      contains('7 días'),
    );
    expect(
      plan.where((r) => r.key.endsWith(':0d')).single.title,
      contains('Hoy vence'),
    );
  });
}
