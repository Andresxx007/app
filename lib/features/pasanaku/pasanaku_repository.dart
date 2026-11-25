import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/money/pasanaku.dart';
import '../finanzas/data/finance_repository.dart';

/// Cuaderno de pasanaku. Anota rondas, pagos y cobros; **no mueve dinero**.
/// Solo al confirmar una cuota o un cobro, y solo si el usuario lo acepta,
/// crea el movimiento correspondiente en la cuenta elegida del grupo.
class PasanakuRepository {
  PasanakuRepository(this._db, this._finance);

  final AppDatabase _db;
  final FinanceRepository _finance;

  DateTime _dayUtc(DateTime d) => DateTime(d.year, d.month, d.day).toUtc();

  /// Crea el grupo y genera todas sus rondas. Devuelve el id del grupo.
  Future<int> createGroup({
    required String name,
    required String currency,
    required int quotaCents,
    required PasanakuFrequency frequency,
    required DateTime startDate,
    required int participants,
    required int myTurn,
    int? accountId,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Ponle un nombre al pasanaku.');
    if (quotaCents <= 0) throw ArgumentError('La cuota debe ser mayor que cero.');
    if (participants < pasanakuMinPeople || participants > pasanakuMaxPeople) {
      throw ArgumentError(
        'Los participantes van de $pasanakuMinPeople a $pasanakuMaxPeople.',
      );
    }
    if (myTurn < 1 || myTurn > participants) {
      throw ArgumentError('Tu turno va de 1 a $participants.');
    }
    return await _db.transaction(() async {
      final id = await _db.into(_db.pasanakuGroups).insert(
            PasanakuGroupsCompanion.insert(
              name: clean,
              currency: currency,
              quotaCents: quotaCents,
              frequency: frequency.code,
              startDate: _dayUtc(startDate),
              participants: participants,
              myTurn: myTurn,
              accountId: Value(accountId),
              createdAt: DateTime.now().toUtc(),
            ),
          );
      for (var n = 1; n <= participants; n++) {
        await _db.into(_db.pasanakuRounds).insert(
              PasanakuRoundsCompanion.insert(
                groupId: id,
                roundNumber: n,
                date: _dayUtc(pasanakuRoundDate(startDate, frequency, n)),
                collectorName: Value(n == myTurn ? null : 'Participante $n'),
              ),
            );
      }
      return id;
    });
  }

  Stream<List<PasanakuGroup>> watchGroups({bool archived = false}) {
    return (_db.select(_db.pasanakuGroups)
          ..where((g) => g.archived.equals(archived))
          ..orderBy([(g) => OrderingTerm.desc(g.createdAt)]))
        .watch();
  }

  Stream<PasanakuGroup?> watchGroup(int id) {
    return (_db.select(_db.pasanakuGroups)..where((g) => g.id.equals(id)))
        .watchSingleOrNull();
  }

  Stream<List<PasanakuRound>> watchRounds(int groupId) {
    return (_db.select(_db.pasanakuRounds)
          ..where((r) => r.groupId.equals(groupId))
          ..orderBy([(r) => OrderingTerm.asc(r.roundNumber)]))
        .watch();
  }

  Future<PasanakuGroup> _group(int id) =>
      (_db.select(_db.pasanakuGroups)..where((g) => g.id.equals(id))).getSingle();

  Future<PasanakuRound> _round(int id) =>
      (_db.select(_db.pasanakuRounds)..where((r) => r.id.equals(id))).getSingle();

  /// Marca la cuota como pagada. Con [createMovement] y una cuenta en el
  /// grupo, anota también el gasto.
  Future<void> confirmPayment(
    int roundId, {
    bool createMovement = false,
    DateTime? now,
  }) {
    return _db.transaction(() async {
      final round = await _round(roundId);
      if (round.paid) return;
      final group = await _group(round.groupId);
      final at = (now ?? DateTime.now());
      int? txId;
      if (createMovement && group.accountId != null) {
        txId = await _finance.addTransaction(
          accountId: group.accountId!,
          kind: 'expense',
          amount: group.quotaCents,
          date: at,
          note: 'Pasanaku «${group.name}» · cuota de la ronda ${round.roundNumber}',
        );
      }
      await (_db.update(_db.pasanakuRounds)..where((r) => r.id.equals(roundId)))
          .write(
        PasanakuRoundsCompanion(
          paid: const Value(true),
          paidAt: Value(at.toUtc()),
          transactionId: Value(txId),
        ),
      );
    });
  }

  /// Marca mi cobro (solo en mi turno): cuota × participantes.
  Future<void> confirmCollection(
    int roundId, {
    bool createMovement = false,
    DateTime? now,
  }) {
    return _db.transaction(() async {
      final round = await _round(roundId);
      final group = await _group(round.groupId);
      if (round.roundNumber != group.myTurn) {
        throw StateError('Solo cobras en tu turno (ronda ${group.myTurn}).');
      }
      if (round.collected) return;
      final at = (now ?? DateTime.now());
      int? txId;
      if (createMovement && group.accountId != null) {
        txId = await _finance.addTransaction(
          accountId: group.accountId!,
          kind: 'income',
          amount: pasanakuPot(group.quotaCents, group.participants),
          date: at,
          note: 'Pasanaku «${group.name}» · cobro de la ronda ${round.roundNumber}',
        );
      }
      await (_db.update(_db.pasanakuRounds)..where((r) => r.id.equals(roundId)))
          .write(
        PasanakuRoundsCompanion(
          collected: const Value(true),
          collectedAt: Value(at.toUtc()),
          collectionTransactionId: Value(txId),
        ),
      );
    });
  }

  /// Deshace «Pagué»; si había creado un movimiento, también lo borra.
  Future<void> undoPayment(int roundId) {
    return _db.transaction(() async {
      final round = await _round(roundId);
      if (round.transactionId != null) {
        await _finance.deleteTransaction(round.transactionId!);
      }
      await (_db.update(_db.pasanakuRounds)..where((r) => r.id.equals(roundId)))
          .write(
        const PasanakuRoundsCompanion(
          paid: Value(false),
          paidAt: Value(null),
          transactionId: Value(null),
        ),
      );
    });
  }

  /// Deshace «Cobré»; si había creado un movimiento, también lo borra.
  Future<void> undoCollection(int roundId) {
    return _db.transaction(() async {
      final round = await _round(roundId);
      if (round.collectionTransactionId != null) {
        await _finance.deleteTransaction(round.collectionTransactionId!);
      }
      await (_db.update(_db.pasanakuRounds)..where((r) => r.id.equals(roundId)))
          .write(
        const PasanakuRoundsCompanion(
          collected: Value(false),
          collectedAt: Value(null),
          collectionTransactionId: Value(null),
        ),
      );
    });
  }

  /// Nombre de quien cobra una ronda ajena (para el recordatorio).
  Future<void> renameCollector(int roundId, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final round = await _round(roundId);
    final group = await _group(round.groupId);
    if (round.roundNumber == group.myTurn) return; // esa ronda cobro yo
    await (_db.update(_db.pasanakuRounds)..where((r) => r.id.equals(roundId)))
        .write(PasanakuRoundsCompanion(collectorName: Value(clean)));
  }

  Future<void> setArchived(int groupId, bool archived) async {
    await (_db.update(_db.pasanakuGroups)..where((g) => g.id.equals(groupId)))
        .write(PasanakuGroupsCompanion(archived: Value(archived)));
  }

  /// Borra el grupo y sus rondas. Los movimientos ya creados se quedan.
  Future<void> deleteGroup(int groupId) async {
    await (_db.delete(_db.pasanakuGroups)..where((g) => g.id.equals(groupId)))
        .go();
  }
}
