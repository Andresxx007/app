import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/share/group_events.dart';
import 'package:bitacora/core/share/group_package.dart';
import 'package:bitacora/features/grupos/share_group_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late ShareGroupRepository repo;
  var seq = 0;
  String nextId() => 'id-${++seq}';

  setUp(() {
    seq = 0;
    db = AppDatabase(NativeDatabase.memory());
    repo = ShareGroupRepository(db);
  });

  tearDown(() async => db.close());

  test('crear grupo, publicar gasto e importar sin duplicar', () async {
    final created = await repo.createGroup(
      name: 'Casa',
      myDisplayName: 'Ana',
      clock: () => DateTime.utc(2026, 12, 1, 10),
      uuidFn: nextId,
      inviteFn: () => 'ABCD2345EFGH6789',
    );
    expect(created.inviteCode, 'ABCD2345EFGH6789');

    final self = await repo.selfMember(created.groupId);
    expect(self?.displayName, 'Ana');

    await repo.addExpense(
      groupId: created.groupId,
      authorUuid: created.memberUuid,
      clock: () => DateTime.utc(2026, 12, 1, 11),
      uuidFn: nextId,
      expense: GroupExpensePayload(
        expenseUuid: nextId(),
        payerUuid: created.memberUuid,
        amountCents: 8000,
        currency: 'BOB',
        note: 'Mercado',
        participantUuids: [created.memberUuid],
      ),
    );

    final pkg = await repo.exportPackage(
      groupId: created.groupId,
      fromMemberUuid: created.memberUuid,
      clock: () => DateTime.utc(2026, 12, 1, 12),
    );
    final bytes = pkg.encodePlain(created.inviteCode);
    final decoded = GroupPackage.decodePlain(bytes, created.inviteCode);

    // Segunda importación del mismo paquete: 0 nuevos.
    final first = await repo.importEvents(
      groupId: created.groupId,
      incoming: decoded.events,
    );
    expect(first, 0);

    final ledger = await repo.ledger(created.groupId);
    // Solo Ana participa y paga: neto 0.
    expect(ledger.balances(), isEmpty);
  });

  test('dos teléfonos: fusión suma el gasto del otro', () async {
    final a = await repo.createGroup(
      name: 'Pareja',
      myDisplayName: 'Ana',
      clock: () => DateTime.utc(2026, 12, 2),
      uuidFn: nextId,
      inviteFn: () => 'ZZZZ2345EFGH6789',
    );

    // Simula el teléfono de Beto: mismos eventos + uno nuevo.
    final beto = nextId();
    final remoteExpense = GroupEvent(
      eventUuid: nextId(),
      authorUuid: beto,
      kind: GroupEventKind.addExpense,
      payload: GroupExpensePayload(
        expenseUuid: nextId(),
        payerUuid: beto,
        amountCents: 6000,
        currency: 'BOB',
        note: 'Taxi',
        participantUuids: [a.memberUuid, beto],
      ).toJson(),
      occurredAt: DateTime.utc(2026, 12, 2, 15),
    );
    final joinBeto = GroupEvent(
      eventUuid: nextId(),
      authorUuid: beto,
      kind: GroupEventKind.memberJoin,
      payload: {'memberUuid': beto, 'displayName': 'Beto'},
      occurredAt: DateTime.utc(2026, 12, 2, 14),
    );

    final added = await repo.importEvents(
      groupId: a.groupId,
      incoming: [joinBeto, remoteExpense],
      clock: () => DateTime.utc(2026, 12, 2, 16),
    );
    expect(added, 2);

    final members = await repo.membersOf(a.groupId);
    expect(members.map((m) => m.displayName).toSet(), {'Ana', 'Beto'});

    final edges = (await repo.ledger(a.groupId)).simplifiedDebts();
    expect(edges, hasLength(1));
    expect(edges.single.fromUuid, a.memberUuid);
    expect(edges.single.toUuid, beto);
    expect(edges.single.amountCents, 3000);
  });
}
