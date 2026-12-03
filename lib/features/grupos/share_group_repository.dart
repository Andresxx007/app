import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/share/group_events.dart';
import '../../core/share/group_ledger.dart';
import '../../core/share/group_package.dart';

/// Persistencia local de grupos por archivo (2.0).
class ShareGroupRepository {
  ShareGroupRepository(this._db);

  final AppDatabase _db;

  Stream<List<ShareGroup>> watchGroups({bool includeArchived = false}) {
    final q = _db.select(_db.shareGroups);
    if (!includeArchived) {
      q.where((g) => g.archived.equals(false));
    }
    q.orderBy([(g) => OrderingTerm.asc(g.name)]);
    return q.watch();
  }

  Future<ShareGroup?> getById(int id) {
    return (_db.select(_db.shareGroups)..where((g) => g.id.equals(id)))
        .getSingleOrNull();
  }

  Future<ShareGroup?> getByUuid(String uuid) {
    return (_db.select(_db.shareGroups)..where((g) => g.uuid.equals(uuid)))
        .getSingleOrNull();
  }

  /// Crea el grupo, me agrega como integrante y guarda el evento de alta.
  /// Devuelve el id local y el código de invitación (muéstralo una vez).
  Future<({int groupId, String inviteCode, String memberUuid})> createGroup({
    required String name,
    required String myDisplayName,
    DateTime Function()? clock,
    String Function()? uuidFn,
    String Function()? inviteFn,
  }) async {
    final now = (clock ?? DateTime.now)().toUtc();
    final newUuid = uuidFn ?? newGroupUuid;
    final groupUuid = newUuid();
    final memberUuid = newUuid();
    final invite = (inviteFn ?? newInviteCode)();
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('El nombre del grupo no puede quedar vacío');
    }
    final myName = myDisplayName.trim().isEmpty ? 'Yo' : myDisplayName.trim();

    return _db.transaction(() async {
      final groupId = await _db.into(_db.shareGroups).insert(
            ShareGroupsCompanion.insert(
              uuid: groupUuid,
              name: trimmed,
              inviteHint: Value(inviteHint(invite)),
              createdAt: now,
            ),
          );
      await _db.into(_db.shareGroupMembers).insert(
            ShareGroupMembersCompanion.insert(
              groupId: groupId,
              memberUuid: memberUuid,
              displayName: myName,
              isSelf: const Value(true),
              joinedAt: now,
            ),
          );
      final join = GroupEvent(
        eventUuid: newUuid(),
        authorUuid: memberUuid,
        kind: GroupEventKind.memberJoin,
        payload: {
          'memberUuid': memberUuid,
          'displayName': myName,
        },
        occurredAt: now,
      );
      await _insertEvent(groupId, join, receivedAt: now);
      return (groupId: groupId, inviteCode: invite, memberUuid: memberUuid);
    });
  }

  Future<List<ShareGroupMember>> membersOf(int groupId) {
    return (_db.select(_db.shareGroupMembers)
          ..where((m) => m.groupId.equals(groupId))
          ..orderBy([(m) => OrderingTerm.asc(m.displayName)]))
        .get();
  }

  Future<ShareGroupMember?> selfMember(int groupId) {
    return (_db.select(_db.shareGroupMembers)
          ..where((m) => m.groupId.equals(groupId) & m.isSelf.equals(true)))
        .getSingleOrNull();
  }

  Future<List<GroupEvent>> eventsOf(int groupId) async {
    final rows = await (_db.select(_db.shareGroupEvents)
          ..where((e) => e.groupId.equals(groupId)))
        .get();
    return [
      for (final r in rows)
        GroupEvent(
          eventUuid: r.eventUuid,
          authorUuid: r.authorUuid,
          kind: r.kind,
          payload: _payloadMap(r.payloadJson),
          occurredAt: r.occurredAt.toUtc(),
        ),
    ];
  }

  Map<String, Object?> _payloadMap(String raw) {
    if (raw.trim().isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    return decoded.map((k, v) => MapEntry(k.toString(), v));
  }

  Future<int> _insertEvent(
    int groupId,
    GroupEvent event, {
    required DateTime receivedAt,
  }) {
    return _db.into(_db.shareGroupEvents).insert(
          ShareGroupEventsCompanion.insert(
            groupId: groupId,
            eventUuid: event.eventUuid,
            authorUuid: event.authorUuid,
            kind: event.kind,
            payloadJson: event.encodePayload(),
            occurredAt: event.occurredAt.toUtc(),
            receivedAt: receivedAt.toUtc(),
          ),
        );
  }

  /// Publica un gasto al grupo (solo el registro compartido; no mueve cuentas).
  Future<void> addExpense({
    required int groupId,
    required GroupExpensePayload expense,
    required String authorUuid,
    DateTime Function()? clock,
    String Function()? uuidFn,
  }) async {
    final now = (clock ?? DateTime.now)().toUtc();
    final event = GroupEvent(
      eventUuid: (uuidFn ?? newGroupUuid)(),
      authorUuid: authorUuid,
      kind: GroupEventKind.addExpense,
      payload: expense.toJson(),
      occurredAt: now,
    );
    await _insertEvent(groupId, event, receivedAt: now);
  }

  Future<GroupLedger> ledger(int groupId) async {
    return GroupLedger(await eventsOf(groupId));
  }

  /// Importa eventos de un paquete; ignora los ya vistos. Devuelve cuántos nuevos.
  Future<int> importEvents({
    required int groupId,
    required Iterable<GroupEvent> incoming,
    DateTime Function()? clock,
  }) async {
    final now = (clock ?? DateTime.now)().toUtc();
    final existing = await eventsOf(groupId);
    final known = {for (final e in existing) e.eventUuid};
    final merged = mergeEvents(existing, incoming);
    var added = 0;
    await _db.transaction(() async {
      for (final e in merged) {
        if (known.contains(e.eventUuid)) continue;
        await _insertEvent(groupId, e, receivedAt: now);
        if (e.kind == GroupEventKind.memberJoin) {
          await _ensureMember(groupId, e);
        }
        added++;
      }
    });
    return added;
  }

  Future<void> _ensureMember(int groupId, GroupEvent e) async {
    final uuid = (e.payload['memberUuid'] as String?)?.trim() ?? '';
    final name =
        (e.payload['displayName'] as String?)?.trim() ?? 'Integrante';
    if (uuid.isEmpty) return;
    final there = await (_db.select(_db.shareGroupMembers)
          ..where(
            (m) => m.groupId.equals(groupId) & m.memberUuid.equals(uuid),
          ))
        .getSingleOrNull();
    if (there != null) return;
    await _db.into(_db.shareGroupMembers).insert(
          ShareGroupMembersCompanion.insert(
            groupId: groupId,
            memberUuid: uuid,
            displayName: name.isEmpty ? 'Integrante' : name,
            joinedAt: e.occurredAt,
          ),
        );
  }

  Future<GroupPackage> exportPackage({
    required int groupId,
    required String fromMemberUuid,
    DateTime Function()? clock,
  }) async {
    final group = await getById(groupId);
    if (group == null) {
      throw StateError('Ese grupo ya no está.');
    }
    return GroupPackage(
      groupUuid: group.uuid,
      fromMemberUuid: fromMemberUuid,
      exportedAt: (clock ?? DateTime.now)().toUtc(),
      events: await eventsOf(groupId),
    );
  }

  /// Une este teléfono a un grupo a partir de un paquete + código.
  /// Si el grupo ya existe, solo importa eventos nuevos.
  Future<({int groupId, String memberUuid, int added})> joinFromPackage({
    required GroupPackage package,
    required String inviteCode,
    required String myDisplayName,
    DateTime Function()? clock,
    String Function()? uuidFn,
  }) async {
    // Valida MAC antes de tocar la base.
    GroupPackage.decodePlain(package.encodePlain(inviteCode), inviteCode);
    final now = (clock ?? DateTime.now)().toUtc();
    final newUuid = uuidFn ?? newGroupUuid;
    final myName = myDisplayName.trim().isEmpty ? 'Yo' : myDisplayName.trim();

    final existing = await getByUuid(package.groupUuid);
    if (existing != null) {
      final added = await importEvents(
        groupId: existing.id,
        incoming: package.events,
        clock: () => now,
      );
      final self = await selfMember(existing.id);
      return (
        groupId: existing.id,
        memberUuid: self?.memberUuid ?? '',
        added: added,
      );
    }

    final memberUuid = newUuid();
    return _db.transaction(() async {
      final groupId = await _db.into(_db.shareGroups).insert(
            ShareGroupsCompanion.insert(
              uuid: package.groupUuid,
              name: 'Grupo', // se puede renombrar luego; el paquete no trae nombre
              inviteHint: Value(inviteHint(inviteCode)),
              createdAt: now,
            ),
          );
      await _db.into(_db.shareGroupMembers).insert(
            ShareGroupMembersCompanion.insert(
              groupId: groupId,
              memberUuid: memberUuid,
              displayName: myName,
              isSelf: const Value(true),
              joinedAt: now,
            ),
          );
      // Eventos del paquete (incluye a los demás).
      for (final e in package.events) {
        try {
          await _insertEvent(groupId, e, receivedAt: now);
          if (e.kind == GroupEventKind.memberJoin) {
            await _ensureMember(groupId, e);
          }
        } catch (_) {
          // Duplicado improbable en grupo nuevo: se ignora.
        }
      }
      // Mi alta local.
      final join = GroupEvent(
        eventUuid: newUuid(),
        authorUuid: memberUuid,
        kind: GroupEventKind.memberJoin,
        payload: {
          'memberUuid': memberUuid,
          'displayName': myName,
        },
        occurredAt: now,
      );
      await _insertEvent(groupId, join, receivedAt: now);
      return (groupId: groupId, memberUuid: memberUuid, added: package.events.length + 1);
    });
  }

  Future<void> renameGroup(int groupId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('El nombre no puede quedar vacío');
    }
    await (_db.update(_db.shareGroups)..where((g) => g.id.equals(groupId)))
        .write(ShareGroupsCompanion(name: Value(trimmed)));
  }

  Future<void> archiveGroup(int groupId) async {
    await (_db.update(_db.shareGroups)..where((g) => g.id.equals(groupId)))
        .write(const ShareGroupsCompanion(archived: Value(true)));
  }
}
