import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/money/money.dart';
import 'loan_repository.dart';

class InvestmentView {
  const InvestmentView({
    required this.investment,
    required this.valuations,
  });

  final Investment investment;
  final List<InvestmentValuation> valuations;

  int get gain => displayValue - investment.amountInvested;

  double get gainRatio => investment.amountInvested <= 0
      ? 0
      : gain / investment.amountInvested;

  bool get isCrypto => investment.kind == 'crypto';
  bool get isYield => investment.kind == 'yield';
  bool get isActive => investment.status == 'active';

  /// Valor a mostrar: proyección por interés o valor manual.
  int get displayValue {
    if (!isYield || investment.interestBps <= 0) {
      return investment.currentValue;
    }
    return projectedValue(investment, DateTime.now());
  }

  String get kindLabel {
    if (isCrypto) return 'Cripto';
    if (isYield) {
      final period = investment.interestPeriod == 'daily' ? 'diaria' : 'mensual';
      final pct = Money.formatDecimal(
        investment.interestBps / 100,
        digits: investment.interestBps % 100 == 0 ? 0 : 2,
      );
      return 'Rendimiento $pct% $period';
    }
    return 'Valor manual';
  }
}

/// Proyecta el valor con interés simple según período.
int projectedValue(Investment inv, DateTime now) {
  if (inv.interestBps <= 0) return inv.currentValue;
  final days = now.toUtc().difference(inv.startDate).inDays;
  if (days <= 0) return inv.amountInvested;
  if (inv.interestPeriod == 'daily') {
    return inv.amountInvested +
        (inv.amountInvested * inv.interestBps * days / 10000).round();
  }
  if (inv.interestPeriod == 'monthly') {
    final months = days ~/ 30;
    if (months <= 0) return inv.amountInvested;
    return inv.amountInvested +
        (inv.amountInvested * inv.interestBps * months / 10000).round();
  }
  return inv.currentValue;
}

class NetWorthSnapshot {
  const NetWorthSnapshot({
    required this.accountsBob,
    required this.investmentsBob,
    required this.owedToMeBob,
    required this.iOweBob,
  });

  final int accountsBob;
  final int investmentsBob;
  final int owedToMeBob;
  final int iOweBob;

  int get totalBob =>
      accountsBob + investmentsBob + owedToMeBob - iOweBob;
}

class PortfolioPoint {
  const PortfolioPoint(this.date, this.valueBob);
  final DateTime date;
  final int valueBob;
}

class InvestmentRepository {
  InvestmentRepository(this._db);

  final AppDatabase _db;

  Stream<List<InvestmentView>> watchInvestments({bool includeClosed = false}) {
    return _db.select(_db.investments).watch().asyncMap((items) async {
      final vals = await _db.select(_db.investmentValuations).get();
      final views = <InvestmentView>[];
      for (final inv in items) {
        if (!includeClosed && inv.status != 'active') continue;
        final mine = vals.where((v) => v.investmentId == inv.id).toList()
          ..sort((a, b) => a.date.compareTo(b.date));
        views.add(InvestmentView(investment: inv, valuations: mine));
      }
      views.sort((a, b) =>
          b.investment.valueUpdatedAt.compareTo(a.investment.valueUpdatedAt));
      return views;
    });
  }

  Stream<InvestmentView?> watchInvestment(int id) {
    return watchInvestments(includeClosed: true).map((list) {
      for (final v in list) {
        if (v.investment.id == id) return v;
      }
      return null;
    });
  }

  Future<int> createInvestment({
    required String name,
    required String kind,
    required String currency,
    required int amountInvested,
    required DateTime startDate,
    String? symbol,
    double? quantity,
    int interestBps = 0,
    String? interestPeriod,
    int? accountId,
    bool touchAccount = true,
  }) {
    return _db.transaction(() async {
      final now = DateTime.now().toUtc();
      final id = await _db.into(_db.investments).insert(
            InvestmentsCompanion.insert(
              name: name,
              kind: kind,
              currency: currency,
              amountInvested: amountInvested,
              currentValue: amountInvested,
              symbol: Value(symbol),
              quantity: Value(quantity),
              interestBps: Value(interestBps),
              interestPeriod: Value(interestPeriod),
              startDate: startDate.toUtc(),
              valueUpdatedAt: now,
            ),
          );

      await _db.into(_db.investmentValuations).insert(
            InvestmentValuationsCompanion.insert(
              investmentId: id,
              value: amountInvested,
              date: startDate.toUtc(),
            ),
          );

      if (touchAccount && accountId != null && amountInvested > 0) {
        await _db.into(_db.transactions).insert(
              TransactionsCompanion.insert(
                accountId: accountId,
                kind: 'invest_out',
                amount: amountInvested,
                date: startDate.toUtc(),
                note: Value('Inversión: $name'),
                investmentId: Value(id),
              ),
            );
      }
      return id;
    });
  }

  Future<void> updateValue({
    required int investmentId,
    required int newValue,
    DateTime? date,
    double? quantity,
  }) {
    return _db.transaction(() async {
      final when = (date ?? DateTime.now()).toUtc();
      await (_db.update(_db.investments)
            ..where((i) => i.id.equals(investmentId)))
          .write(
        InvestmentsCompanion(
          currentValue: Value(newValue),
          valueUpdatedAt: Value(when),
          quantity: quantity != null ? Value(quantity) : const Value.absent(),
        ),
      );
      await _db.into(_db.investmentValuations).insert(
            InvestmentValuationsCompanion.insert(
              investmentId: investmentId,
              value: newValue,
              date: when,
            ),
          );
    });
  }

  Future<void> closeInvestment({
    required int investmentId,
    required int sellValue,
    int? accountId,
    bool touchAccount = true,
  }) {
    return _db.transaction(() async {
      final inv = await (_db.select(_db.investments)
            ..where((i) => i.id.equals(investmentId)))
          .getSingle();
      final now = DateTime.now().toUtc();
      await (_db.update(_db.investments)
            ..where((i) => i.id.equals(investmentId)))
          .write(
        InvestmentsCompanion(
          currentValue: Value(sellValue),
          valueUpdatedAt: Value(now),
          status: const Value('closed'),
        ),
      );
      await _db.into(_db.investmentValuations).insert(
            InvestmentValuationsCompanion.insert(
              investmentId: investmentId,
              value: sellValue,
              date: now,
            ),
          );
      if (touchAccount && accountId != null && sellValue > 0) {
        await _db.into(_db.transactions).insert(
              TransactionsCompanion.insert(
                accountId: accountId,
                kind: 'invest_in',
                amount: sellValue,
                date: now,
                note: Value('Venta: ${inv.name}'),
                investmentId: Value(investmentId),
              ),
            );
      }
    });
  }

  Future<void> deleteInvestment(int id) {
    return _db.transaction(() async {
      // Quita también movimientos ligados para no dejar saldos fantasmas.
      await (_db.delete(_db.transactions)
            ..where((t) => t.investmentId.equals(id)))
          .go();
      await (_db.delete(_db.investmentValuations)
            ..where((v) => v.investmentId.equals(id)))
          .go();
      await (_db.delete(_db.investments)..where((i) => i.id.equals(id))).go();
    });
  }

  Future<NetWorthSnapshot> netWorth(int rateE4) async {
    final balRows = await _db.customSelect(
      '''
SELECT a.currency AS currency,
       a.initial_balance + COALESCE(SUM(
         CASE
           WHEN t.kind IN ('income','transfer_in','loan_in','invest_in') THEN t.amount
           WHEN t.kind = 'tab_charge' THEN 0
           ELSE -t.amount
         END), 0) AS balance
FROM accounts a
LEFT JOIN transactions t ON t.account_id = a.id
WHERE a.archived = 0
  AND (a.bank_code IS NULL OR a.bank_code != 'system_tab')
GROUP BY a.id
''',
      readsFrom: {_db.accounts, _db.transactions},
    ).get();
    var accountsBob = 0;
    for (final r in balRows) {
      accountsBob += Money.convert(
        r.read<int>('balance'),
        r.read<String>('currency'),
        'BOB',
        rateE4,
      );
    }

    final invs = await (_db.select(_db.investments)
          ..where((i) => i.status.equals('active')))
        .get();
    var investmentsBob = 0;
    for (final i in invs) {
      final value = i.kind == 'yield' ? projectedValue(i, DateTime.now()) : i.currentValue;
      investmentsBob += Money.convert(value, i.currency, 'BOB', rateE4);
    }

    final loans = await (_db.select(_db.loans)
          ..where((l) => l.status.equals('open')))
        .get();
    final paidRows = await _db.customSelect(
      '''
SELECT loan_id AS loan_id, COALESCE(SUM(amount), 0) AS paid
FROM loan_payments
GROUP BY loan_id
''',
      readsFrom: {_db.loanPayments},
    ).get();
    final paidMap = {
      for (final r in paidRows) r.read<int>('loan_id'): r.read<int>('paid'),
    };
    final now = DateTime.now();
    var owedToMe = 0;
    var iOwe = 0;
    for (final loan in loans) {
      final paid = paidMap[loan.id] ?? 0;
      final owed = loanTotalOwed(loan, now);
      final rem = (owed - paid).clamp(0, 1 << 62);
      final bob = Money.convert(rem, loan.currency, 'BOB', rateE4);
      if (loan.direction == 'lent') {
        owedToMe += bob;
      } else {
        iOwe += bob;
      }
    }

    return NetWorthSnapshot(
      accountsBob: accountsBob,
      investmentsBob: investmentsBob,
      owedToMeBob: owedToMe,
      iOweBob: iOwe,
    );
  }

  /// Evolución del portafolio activo (suma en BOB de valores conocidos por fecha).
  Future<List<PortfolioPoint>> portfolioHistory(int rateE4) async {
    final invs = await (_db.select(_db.investments)
          ..where((i) => i.status.equals('active')))
        .get();
    if (invs.isEmpty) return [];

    final vals = await _db.select(_db.investmentValuations).get();
    final byInv = <int, List<InvestmentValuation>>{};
    for (final v in vals) {
      byInv.putIfAbsent(v.investmentId, () => []).add(v);
    }
    for (final list in byInv.values) {
      list.sort((a, b) => a.date.compareTo(b.date));
    }

    final dates = <DateTime>{};
    for (final inv in invs) {
      dates.add(DateTime(
        inv.startDate.toLocal().year,
        inv.startDate.toLocal().month,
        inv.startDate.toLocal().day,
      ));
      for (final v in byInv[inv.id] ?? const <InvestmentValuation>[]) {
        final d = v.date.toLocal();
        dates.add(DateTime(d.year, d.month, d.day));
      }
    }
    final ordered = dates.toList()..sort();

    int valueAsOf(Investment inv, DateTime day) {
      final list = byInv[inv.id] ?? const <InvestmentValuation>[];
      InvestmentValuation? last;
      for (final v in list) {
        final vd = v.date.toLocal();
        final vDay = DateTime(vd.year, vd.month, vd.day);
        if (!vDay.isAfter(day)) last = v;
      }
      final cents = last?.value ?? inv.amountInvested;
      return Money.convert(cents, inv.currency, 'BOB', rateE4);
    }

    return [
      for (final day in ordered)
        PortfolioPoint(
          day,
          invs.fold<int>(0, (s, inv) => s + valueAsOf(inv, day)),
        ),
    ];
  }
}
