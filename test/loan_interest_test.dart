import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/finanzas/data/loan_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Loan _loan({
  required int principal,
  required int interestBps,
  required DateTime start,
}) {
  return Loan(
    id: 1,
    person: 'Ana',
    direction: 'lent',
    currency: 'BOB',
    principal: principal,
    interestBps: interestBps,
    startDate: start.toUtc(),
    dueDate: null,
    status: 'open',
    note: null,
  );
}

void main() {
  test('sin interés = principal', () {
    final loan = _loan(
      principal: 10000,
      interestBps: 0,
      start: DateTime(2026, 1, 1),
    );
    expect(loanTotalOwed(loan, DateTime(2026, 6, 1)), 10000);
  });

  test('menos de 30 días no acumula mes', () {
    final loan = _loan(
      principal: 10000,
      interestBps: 100, // 1 %
      start: DateTime(2026, 1, 1),
    );
    expect(loanTotalOwed(loan, DateTime(2026, 1, 29)), 10000);
  });

  test('interés simple: 2 meses de 1 % sobre 10000 = 200', () {
    final loan = _loan(
      principal: 10000,
      interestBps: 100,
      start: DateTime(2026, 1, 1),
    );
    // 60 días → 2 meses
    expect(loanTotalOwed(loan, DateTime(2026, 3, 2)), 10200);
  });
}
