import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/db/database.dart';
import '../../../core/money/bank_yield.dart';
import 'finance_repository.dart';

/// Interés de un mes cerrado, calculado y a la espera de que el usuario
/// decida. Nada se inserta hasta que toque «Registrar».
class YieldProposal {
  const YieldProposal({
    required this.accountId,
    required this.periodStart,
    required this.periodEnd,
    required this.days,
    required this.grossCents,
    required this.taxCents,
    required this.netCents,
    required this.rateBps,
    required this.taxBps,
  });

  final int accountId;
  final DateTime periodStart;
  final DateTime periodEnd;
  final int days;
  final int grossCents;
  final int taxCents;
  final int netCents;
  final int rateBps;
  final int taxBps;
}

/// Propone el interés de cuentas con interés activado. La marca de agua
/// (hasta qué día ya se decidió) vive en preferencias.
class BankYieldService {
  BankYieldService(this._repo, this._prefs);

  final FinanceRepository _repo;
  final SharedPreferences _prefs;

  static String _key(int id) => 'bank_yield_through_$id';
  static String _noticeKey(int id) => 'bank_yield_notice_$id';

  /// Tasa efectiva de la cuenta: la suya o, si no tiene, la de referencia.
  static int rateBpsFor(Account a) =>
      a.yieldRateBps ?? BankYield.referenceRateBps(a.currency);

  /// Avisa de que el interés empieza a contar desde hoy (no reescribe el pasado).
  Future<void> startTracking(int accountId, DateTime now) async {
    final today = BankYield.dateOnly(now);
    await _prefs.setString(
      _key(accountId),
      _fmt(today.subtract(const Duration(days: 1))),
    );
  }

  bool noticeSeen(int accountId) =>
      _prefs.getBool(_noticeKey(accountId)) ?? false;

  Future<void> ackNotice(int accountId) =>
      _prefs.setBool(_noticeKey(accountId), true);

  /// Primer mes cerrado con interés por decidir, o nulo.
  Future<YieldProposal?> pendingFor(Account account, DateTime now) async {
    if (account.type != 'bank' || !account.yieldEnabled) return null;
    final closed = BankYield.lastClosedMonthEnd(now);
    final key = _key(account.id);
    if (!_prefs.containsKey(key)) {
      // Primera vez: no reescribe el pasado. Empieza desde el mes en curso.
      await _prefs.setString(key, _fmt(closed));
      return null;
    }
    var through = _parse(_prefs.getString(key)) ?? closed;
    final floor = account.declaredAt == null
        ? null
        : BankYield.dateOnly(account.declaredAt!.toLocal());
    final rate = rateBpsFor(account);
    final tax = account.yieldTaxBps;

    List<({DateTime date, String kind, int amount})>? txs;
    while (through.isBefore(closed)) {
      final next = through.add(const Duration(days: 1));
      final monthEnd = DateTime(next.year, next.month + 1, 0);
      final until = monthEnd.isAfter(closed) ? closed : monthEnd;
      txs ??= [
        for (final t in await _repo.loadAccountTransactions(account.id))
          (date: t.date, kind: t.kind, amount: t.amount),
      ];
      final closings = <int>[];
      for (final day in BankYield.daysAfterUntil(through, until)) {
        if (floor != null && day.isBefore(floor)) continue;
        closings.add(
          BankYield.closingBalance(
            initialCents: account.initialBalance,
            txs: txs,
            day: day,
            signed: signedAmount,
          ),
        );
      }
      final r = BankYield.compute(closings, rateBps: rate, taxBps: tax);
      if (r.netCents >= 1) {
        return YieldProposal(
          accountId: account.id,
          periodStart: next,
          periodEnd: until,
          days: closings.length,
          grossCents: r.grossCents,
          taxCents: r.taxCents,
          netCents: r.netCents,
          rateBps: rate,
          taxBps: tax,
        );
      }
      // Mes sin interés: se da por visto sin crear nada.
      through = until;
      await _prefs.setString(key, _fmt(through));
    }
    return null;
  }

  /// El usuario confirmó: crea el ingreso «Interés» y avanza la marca.
  Future<bool> register(YieldProposal p) async {
    if (!_isStillPending(p)) return false;
    final end = p.periodEnd;
    await _repo.addTransaction(
      accountId: p.accountId,
      kind: 'income',
      amount: p.netCents,
      date: DateTime(end.year, end.month, end.day, 23, 59),
      note: 'Interés',
      fxKind: 'yield',
    );
    await _prefs.setString(_key(p.accountId), _fmt(end));
    return true;
  }

  /// El usuario no lo quiere: no se crea nada y se avanza la marca.
  Future<void> ignore(YieldProposal p) async {
    if (!_isStillPending(p)) return;
    await _prefs.setString(_key(p.accountId), _fmt(p.periodEnd));
  }

  /// Corrige con el interés real del banco: registra ese monto, avanza la
  /// marca y actualiza la tasa de la cuenta a la efectiva.
  Future<int> correctWithActual({
    required YieldProposal p,
    required int actualNetCents,
    required Account account,
  }) async {
    if (!_isStillPending(p) || actualNetCents < 0) return 0;
    final end = p.periodEnd;
    if (actualNetCents > 0) {
      await _repo.addTransaction(
        accountId: p.accountId,
        kind: 'income',
        amount: actualNetCents,
        date: DateTime(end.year, end.month, end.day, 23, 59),
        note: 'Interés',
        fxKind: 'yield',
      );
    }
    await _prefs.setString(_key(p.accountId), _fmt(end));

    // Capital aproximado: interés propuesto / fórmula inversa con la tasa vieja.
    final capital = p.rateBps > 0 && p.days > 0
        ? (p.grossCents * 10000 * 360) ~/ (p.rateBps * p.days)
        : 0;
    final effective = BankYield.effectiveAnnualBps(
      capitalCents: capital > 0 ? capital : 1,
      interestCents: actualNetCents,
      days: p.days,
    );
    if (effective > 0) {
      await _repo.patchAccount(
        id: account.id,
        yieldRateBps: effective,
      );
      await _prefs.setInt(_effectiveKey(p.accountId), effective);
    }
    return effective;
  }

  int? storedEffectiveBps(int accountId) =>
      _prefs.getInt(_effectiveKey(accountId));

  static String _effectiveKey(int id) => 'bank_yield_effective_bps_$id';

  bool _isStillPending(YieldProposal p) {
    final through = _parse(_prefs.getString(_key(p.accountId)));
    if (through == null) return false;
    return through.isBefore(BankYield.dateOnly(p.periodEnd));
  }

  static String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parse(String? raw) {
    if (raw == null || raw.length < 10) return null;
    final p = raw.split('-');
    if (p.length < 3) return null;
    final y = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    final d = int.tryParse(p[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }
}
