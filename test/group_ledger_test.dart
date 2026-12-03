import 'dart:math';

import 'package:bitacora/core/share/group_events.dart';
import 'package:bitacora/core/share/group_ledger.dart';
import 'package:bitacora/core/share/group_package.dart';
import 'package:flutter_test/flutter_test.dart';

GroupEvent expense({
  required String id,
  required String payer,
  required int cents,
  required List<String> parts,
  DateTime? at,
  String eventId = '',
}) {
  final payload = GroupExpensePayload(
    expenseUuid: id,
    payerUuid: payer,
    amountCents: cents,
    currency: 'BOB',
    note: 'Prueba',
    participantUuids: parts,
  );
  return GroupEvent(
    eventUuid: eventId.isEmpty ? 'e-$id' : eventId,
    authorUuid: payer,
    kind: GroupEventKind.addExpense,
    payload: payload.toJson(),
    occurredAt: at ?? DateTime.utc(2026, 12, 1, 12),
  );
}

void main() {
  const ana = 'ana-uuid';
  const beto = 'beto-uuid';
  const cari = 'cari-uuid';

  test('100 Bs entre 3: 33,34 / 33,33 / 33,33 y el pagador queda a favor', () {
    final ledger = GroupLedger([
      expense(
        id: 'g1',
        payer: ana,
        cents: 10000,
        parts: [ana, beto, cari],
      ),
    ]);
    final bal = {
      for (final b in ledger.balances()) b.memberUuid: b.netCents,
    };
    // Ana pagó 100 y debe 33,34 → +66,66; Beto y Cari −33,33 cada uno.
    expect(bal[ana], 6666);
    expect(bal[beto], -3333);
    expect(bal[cari], -3333);
    expect(bal.values.fold(0, (a, b) => a + b), 0);
  });

  test('liquidación reduce la deuda', () {
    final events = [
      expense(id: 'g1', payer: ana, cents: 10000, parts: [ana, beto]),
      GroupEvent(
        eventUuid: 'settle-1',
        authorUuid: beto,
        kind: GroupEventKind.settle,
        payload: GroupSettlePayload(
          fromUuid: beto,
          toUuid: ana,
          amountCents: 5000,
          currency: 'BOB',
        ).toJson(),
        occurredAt: DateTime.utc(2026, 12, 2),
      ),
    ];
    final bal = {
      for (final b in GroupLedger(events).balances()) b.memberUuid: b.netCents,
    };
    // Antes: Ana +50, Beto −50. Tras pagar 50: ambos en 0.
    expect(bal[ana], isNull);
    expect(bal[beto], isNull);
  });

  test('borrar un gasto lo saca del saldo', () {
    final events = [
      expense(id: 'g1', payer: ana, cents: 9000, parts: [ana, beto]),
      GroupEvent(
        eventUuid: 'del-1',
        authorUuid: ana,
        kind: GroupEventKind.deleteExpense,
        payload: const {'expenseUuid': 'g1'},
        occurredAt: DateTime.utc(2026, 12, 3),
      ),
    ];
    expect(GroupLedger(events).balances(), isEmpty);
  });

  test('merge no duplica el mismo eventUuid', () {
    final a = expense(id: 'g1', payer: ana, cents: 2000, parts: [ana, beto]);
    final copy = expense(
      id: 'g1',
      payer: ana,
      cents: 2000,
      parts: [ana, beto],
      eventId: a.eventUuid,
    );
    final b = expense(
      id: 'g2',
      payer: beto,
      cents: 4000,
      parts: [ana, beto],
      at: DateTime.utc(2026, 12, 2),
    );
    final merged = mergeEvents([a], [copy, b]);
    expect(merged, hasLength(2));
    expect(merged.map((e) => e.eventUuid).toSet(), {a.eventUuid, b.eventUuid});
  });

  test('deudas simplificadas: un solo enlace Beto→Ana', () {
    final edges = GroupLedger([
      expense(id: 'g1', payer: ana, cents: 10000, parts: [ana, beto]),
    ]).simplifiedDebts();
    expect(edges, hasLength(1));
    expect(edges.single.fromUuid, beto);
    expect(edges.single.toUuid, ana);
    expect(edges.single.amountCents, 5000);
  });

  test('paquete: round-trip con MAC y rechazo con código malo', () {
    final events = [
      expense(id: 'g1', payer: ana, cents: 3000, parts: [ana, beto]),
    ];
    const invite = 'ABCD2345EFGH6789';
    final pkg = GroupPackage(
      groupUuid: 'group-1',
      fromMemberUuid: ana,
      exportedAt: DateTime.utc(2026, 12, 2, 18),
      events: events,
    );
    final bytes = pkg.encodePlain(invite);
    final back = GroupPackage.decodePlain(bytes, invite);
    expect(back.groupUuid, 'group-1');
    expect(back.events, hasLength(1));
    expect(back.events.single.payload['amountCents'], 3000);

    expect(
      () => GroupPackage.decodePlain(bytes, 'XXXX2345EFGH6789'),
      throwsA(isA<FormatException>()),
    );
  });

  test('inviteHint son los últimos 4', () {
    expect(inviteHint('ABCD2345EFGH6789'), '6789');
    expect(newInviteCode(RandomForTest()).length, 16);
    expect(newGroupUuid(RandomForTest()), contains('-'));
  });
}

/// Random fijo solo para que la prueba no dependa del SecureRandom del SO.
class RandomForTest implements Random {
  int _n = 1;
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0.5;
  @override
  int nextInt(int max) {
    _n = (_n * 1103515245 + 12345) & 0x7fffffff;
    return _n % max;
  }
}
