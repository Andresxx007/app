import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/notifications/alarm_service.dart';
import '../../../core/notifications/notification_service.dart';

int loanTotalOwed(Loan loan, DateTime now) {
  if (loan.interestBps == 0) return loan.principal;
  final months = now.toUtc().difference(loan.startDate).inDays ~/ 30;
  if (months <= 0) return loan.principal;
  final interest =
      (loan.principal * loan.interestBps * months / 10000).round();
  return loan.principal + interest;
}

int loanPaid(List<LoanPayment> payments) =>
    payments.fold<int>(0, (s, p) => s + p.amount);

int loanRemaining(Loan loan, List<LoanPayment> payments, DateTime now) {
  final rem = loanTotalOwed(loan, now) - loanPaid(payments);
  return rem < 0 ? 0 : rem;
}

enum LoanHealth { ok, soon, overdue, closed }

LoanHealth loanHealth(Loan loan, int remaining, DateTime now) {
  if (loan.status == 'closed' || remaining <= 0) return LoanHealth.closed;
  final due = loan.dueDate;
  if (due == null) return LoanHealth.ok;
  final localDue = due.toLocal();
  final today = DateTime(now.year, now.month, now.day);
  final dueDay = DateTime(localDue.year, localDue.month, localDue.day);
  if (dueDay.isBefore(today)) return LoanHealth.overdue;
  if (dueDay.difference(today).inDays <= 7) return LoanHealth.soon;
  return LoanHealth.ok;
}

class LoanView {
  const LoanView({
    required this.loan,
    required this.payments,
    required this.remaining,
    required this.paid,
    required this.owed,
    required this.health,
  });

  final Loan loan;
  final List<LoanPayment> payments;
  final int remaining;
  final int paid;
  final int owed;
  final LoanHealth health;

  bool get isLent => loan.direction == 'lent';
}

class LoanRepository {
  LoanRepository(this._db, this._notifications, this._alarms);

  final AppDatabase _db;
  final NotificationService _notifications;
  final AlarmService _alarms;

  Stream<List<LoanView>> watchLoans({bool includeClosed = false}) {
    final loansQ = _db.select(_db.loans)
      ..orderBy([
        (l) => OrderingTerm.asc(l.status),
        (l) => OrderingTerm.asc(l.dueDate),
      ]);

    return loansQ.watch().asyncMap((loans) async {
      final payments = await _db.select(_db.loanPayments).get();
      final now = DateTime.now();
      final views = <LoanView>[];
      for (final loan in loans) {
        if (!includeClosed && loan.status == 'closed') continue;
        final mine = payments.where((p) => p.loanId == loan.id).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        final owed = loanTotalOwed(loan, now);
        final paid = loanPaid(mine);
        final remaining = (owed - paid).clamp(0, 1 << 62);
        views.add(
          LoanView(
            loan: loan,
            payments: mine,
            remaining: remaining,
            paid: paid,
            owed: owed,
            health: loanHealth(loan, remaining, now),
          ),
        );
      }
      views.sort((a, b) {
        final ac = a.loan.status == 'closed' ? 1 : 0;
        final bc = b.loan.status == 'closed' ? 1 : 0;
        if (ac != bc) return ac - bc;
        final ad = a.loan.dueDate;
        final bd = b.loan.dueDate;
        if (ad == null && bd == null) return 0;
        if (ad == null) return 1;
        if (bd == null) return -1;
        return ad.compareTo(bd);
      });
      return views;
    });
  }

  Stream<LoanView?> watchLoan(int id) {
    return watchLoans(includeClosed: true).map((list) {
      for (final v in list) {
        if (v.loan.id == id) return v;
      }
      return null;
    });
  }

  Future<int> createLoan({
    required String person,
    required String direction,
    required String currency,
    required int principal,
    required DateTime startDate,
    DateTime? dueDate,
    int interestBps = 0,
    String? note,
    int? accountId,
    bool touchAccount = true,
  }) {
    return _db.transaction(() async {
      final loanId = await _db.into(_db.loans).insert(
            LoansCompanion.insert(
              person: person,
              direction: direction,
              currency: currency,
              principal: principal,
              interestBps: Value(interestBps),
              startDate: startDate.toUtc(),
              dueDate: Value(dueDate?.toUtc()),
              note: Value(note),
            ),
          );

      if (touchAccount && accountId != null) {
        // lent: sale dinero; borrowed: entra dinero
        final kind = direction == 'lent' ? 'loan_out' : 'loan_in';
        await _db.into(_db.transactions).insert(
              TransactionsCompanion.insert(
                accountId: accountId,
                kind: kind,
                amount: principal,
                date: startDate.toUtc(),
                note: Value(
                  direction == 'lent'
                      ? 'Préstamo a $person'
                      : 'Préstamo de $person',
                ),
                loanId: Value(loanId),
              ),
            );
      }

      if (dueDate != null) {
        await _upsertDueEvent(
          loanId: loanId,
          person: person,
          direction: direction,
          dueDate: dueDate,
        );
      }

      return loanId;
    });
  }

  Future<void> registerPayment({
    required int loanId,
    required int accountId,
    required int amount,
    required DateTime date,
    String? note,
  }) {
    return _db.transaction(() async {
      final loan = await (_db.select(_db.loans)
            ..where((l) => l.id.equals(loanId)))
          .getSingle();
      final payments = await (_db.select(_db.loanPayments)
            ..where((p) => p.loanId.equals(loanId)))
          .get();
      final remaining = loanRemaining(loan, payments, date);
      if (amount <= 0) {
        throw ArgumentError('El monto debe ser mayor a 0');
      }
      if (amount > remaining) {
        throw StateError(
          'El monto supera lo que falta (${remaining / 100})',
        );
      }

      await _db.into(_db.loanPayments).insert(
            LoanPaymentsCompanion.insert(
              loanId: loanId,
              accountId: accountId,
              amount: amount,
              date: date.toUtc(),
            ),
          );

      // lent + cobro: entra (loan_in); borrowed + pago: sale (loan_out)
      final kind = loan.direction == 'lent' ? 'loan_in' : 'loan_out';
      await _db.into(_db.transactions).insert(
            TransactionsCompanion.insert(
              accountId: accountId,
              kind: kind,
              amount: amount,
              date: date.toUtc(),
              note: Value(
                note ??
                    (loan.direction == 'lent'
                        ? 'Cobro a ${loan.person}'
                        : 'Pago a ${loan.person}'),
              ),
              loanId: Value(loanId),
            ),
          );

      final newRemaining = remaining - amount;
      if (newRemaining <= 0) {
        await (_db.update(_db.loans)..where((l) => l.id.equals(loanId))).write(
          const LoansCompanion(status: Value('closed')),
        );
        await _cancelDueEvents(loanId);
      }
    });
  }

  Future<void> closeLoan(int loanId) async {
    await (_db.update(_db.loans)..where((l) => l.id.equals(loanId))).write(
      const LoansCompanion(status: Value('closed')),
    );
    await _cancelDueEvents(loanId);
  }

  Future<void> _upsertDueEvent({
    required int loanId,
    required String person,
    required String direction,
    required DateTime dueDate,
  }) async {
    final existing = await (_db.select(_db.events)
          ..where((e) => e.sourceType.equals('loan'))
          ..where((e) => e.sourceId.equals(loanId)))
        .get();

    final title = direction == 'lent' ? 'Cobrar a $person' : 'Pagar a $person';
    final start = DateTime(
      dueDate.year,
      dueDate.month,
      dueDate.day,
      9,
    ).toUtc();

    late final int eventId;
    if (existing.isEmpty) {
      eventId = await _db.into(_db.events).insert(
            EventsCompanion.insert(
              title: title,
              type: 'task',
              start: start,
              allDay: const Value(true),
              notifyMinutesBefore: const Value(3 * 24 * 60), // 3 días
              isImportant: const Value(true),
              sourceType: const Value('loan'),
              sourceId: Value(loanId),
              notes: Value(
                direction == 'lent'
                    ? 'Vencimiento de préstamo (te deben)'
                    : 'Vencimiento de préstamo (tú debes)',
              ),
            ),
          );
    } else {
      eventId = existing.first.id;
      await (_db.update(_db.events)..where((e) => e.id.equals(eventId))).write(
        EventsCompanion(
          title: Value(title),
          start: Value(start),
          notifyMinutesBefore: const Value(3 * 24 * 60),
          isImportant: const Value(true),
          done: const Value(false),
        ),
      );
    }

    final event = await (_db.select(_db.events)
          ..where((e) => e.id.equals(eventId)))
        .getSingle();
    await _notifications.requestPermissions();
    await _alarms.requestPermissions();
    await _notifications.scheduleForEvent(event);
    await _alarms.scheduleForEvent(event);
  }

  Future<void> _cancelDueEvents(int loanId) async {
    final existing = await (_db.select(_db.events)
          ..where((e) => e.sourceType.equals('loan'))
          ..where((e) => e.sourceId.equals(loanId)))
        .get();
    for (final e in existing) {
      await _notifications.cancelForEvent(e.id);
      await _alarms.cancelForEvent(e.id);
      await (_db.update(_db.events)..where((x) => x.id.equals(e.id))).write(
        const EventsCompanion(done: Value(true)),
      );
    }
  }
}
