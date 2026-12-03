import 'group_events.dart';

/// Estado proyectado de un gasto (tras add/edit; delete lo quita).
class _LiveExpense {
  _LiveExpense(this.data);
  GroupExpensePayload data;
}

/// Saldo neto de un integrante en una moneda: positivo = le deben;
/// negativo = debe.
class MemberBalance {
  const MemberBalance({
    required this.memberUuid,
    required this.currency,
    required this.netCents,
  });

  final String memberUuid;
  final String currency;
  final int netCents;
}

/// Par «A le debe a B» ya simplificado (sin ciclos).
class DebtEdge {
  const DebtEdge({
    required this.fromUuid,
    required this.toUuid,
    required this.currency,
    required this.amountCents,
  });

  final String fromUuid;
  final String toUuid;
  final String currency;
  final int amountCents;
}

/// Proyecta el registro de eventos a saldos. Los eventos se aplican en orden
/// de [occurredAt] y, ante empate, por [eventUuid].
class GroupLedger {
  GroupLedger(Iterable<GroupEvent> events) {
    final sorted = events.toList()
      ..sort((a, b) {
        final c = a.occurredAt.compareTo(b.occurredAt);
        if (c != 0) return c;
        return a.eventUuid.compareTo(b.eventUuid);
      });
    for (final e in sorted) {
      _apply(e);
    }
  }

  final _expenses = <String, _LiveExpense>{};
  final _settles = <GroupSettlePayload>[];

  void _apply(GroupEvent e) {
    switch (e.kind) {
      case GroupEventKind.addExpense:
        final p = GroupExpensePayload.fromJson(e.payload);
        _expenses[p.expenseUuid] = _LiveExpense(p);
      case GroupEventKind.editExpense:
        final p = GroupExpensePayload.fromJson(e.payload);
        final cur = _expenses[p.expenseUuid];
        if (cur != null) cur.data = p;
      case GroupEventKind.deleteExpense:
        final id = (e.payload['expenseUuid'] as String?)?.trim();
        if (id != null) _expenses.remove(id);
      case GroupEventKind.settle:
        _settles.add(GroupSettlePayload.fromJson(e.payload));
      case GroupEventKind.memberJoin:
        break;
    }
  }

  /// Neto por integrante y moneda.
  List<MemberBalance> balances() {
    final net = <String, Map<String, int>>{};
    void add(String member, String currency, int delta) {
      final byCur = net.putIfAbsent(member, () => {});
      byCur[currency] = (byCur[currency] ?? 0) + delta;
    }

    for (final live in _expenses.values) {
      final e = live.data;
      final n = e.participantUuids.length;
      if (n == 0) continue;
      // Reparto: el resto (centavos) se reparte 1 a 1 desde el inicio de la lista.
      final base = e.amountCents ~/ n;
      var rem = e.amountCents % n;
      for (var i = 0; i < n; i++) {
        final share = base + (i < rem ? 1 : 0);
        add(e.participantUuids[i], e.currency, -share);
      }
      add(e.payerUuid, e.currency, e.amountCents);
    }

    for (final s in _settles) {
      // Quien paga reduce su deuda (sube su neto); quien cobra baja el suyo.
      add(s.fromUuid, s.currency, s.amountCents);
      add(s.toUuid, s.currency, -s.amountCents);
    }

    final out = <MemberBalance>[];
    for (final entry in net.entries) {
      for (final c in entry.value.entries) {
        if (c.value == 0) continue;
        out.add(MemberBalance(
          memberUuid: entry.key,
          currency: c.key,
          netCents: c.value,
        ));
      }
    }
    out.sort((a, b) {
      final c = a.currency.compareTo(b.currency);
      if (c != 0) return c;
      return a.memberUuid.compareTo(b.memberUuid);
    });
    return out;
  }

  /// Deudas simplificadas: cada moneda por separado, greedy acreedor/deudor.
  List<DebtEdge> simplifiedDebts() {
    final byCurrency = <String, Map<String, int>>{};
    for (final b in balances()) {
      byCurrency.putIfAbsent(b.currency, () => {})[b.memberUuid] = b.netCents;
    }
    final edges = <DebtEdge>[];
    for (final curEntry in byCurrency.entries) {
      final currency = curEntry.key;
      final creditors = <MapEntry<String, int>>[];
      final debtors = <MapEntry<String, int>>[];
      for (final e in curEntry.value.entries) {
        if (e.value > 0) creditors.add(MapEntry(e.key, e.value));
        if (e.value < 0) debtors.add(MapEntry(e.key, -e.value));
      }
      creditors.sort((a, b) => b.value.compareTo(a.value));
      debtors.sort((a, b) => b.value.compareTo(a.value));
      var i = 0;
      var j = 0;
      while (i < debtors.length && j < creditors.length) {
        final pay = debtors[i].value < creditors[j].value
            ? debtors[i].value
            : creditors[j].value;
        if (pay > 0) {
          edges.add(DebtEdge(
            fromUuid: debtors[i].key,
            toUuid: creditors[j].key,
            currency: currency,
            amountCents: pay,
          ));
        }
        debtors[i] = MapEntry(debtors[i].key, debtors[i].value - pay);
        creditors[j] =
            MapEntry(creditors[j].key, creditors[j].value - pay);
        if (debtors[i].value == 0) i++;
        if (creditors[j].value == 0) j++;
      }
    }
    return edges;
  }
}

/// Une dos listas de eventos: los [eventUuid] ya vistos se ignoran.
List<GroupEvent> mergeEvents(
  Iterable<GroupEvent> local,
  Iterable<GroupEvent> incoming,
) {
  final byId = <String, GroupEvent>{};
  for (final e in local) {
    byId[e.eventUuid] = e;
  }
  for (final e in incoming) {
    byId.putIfAbsent(e.eventUuid, () => e);
  }
  final out = byId.values.toList()
    ..sort((a, b) {
      final c = a.occurredAt.compareTo(b.occurredAt);
      if (c != 0) return c;
      return a.eventUuid.compareTo(b.eventUuid);
    });
  return out;
}
