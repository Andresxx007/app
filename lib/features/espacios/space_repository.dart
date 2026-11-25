import 'package:drift/drift.dart';

import '../../core/db/database.dart';

/// Errores que se le muestran al usuario tal cual.
class SpaceException implements Exception {
  const SpaceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Un espacio y cuántas cosas lo usan (para decidir entre borrar y archivar).
class SpaceUsage {
  const SpaceUsage(this.space, this.movements, this.recurring);
  final Space space;
  final int movements;
  final int recurring;
  bool get isUsed => movements + recurring > 0;
  bool get isPersonal => space.id == AppDatabase.personalSpaceId;
}

/// Espacios: etiquetas para separar «Personal» de un negocio, etc. No separan
/// dinero: las cuentas siguen siendo únicas.
class SpaceRepository {
  SpaceRepository(this._db);

  final AppDatabase _db;

  Stream<List<Space>> watchSpaces({bool includeArchived = false}) {
    final q = _db.select(_db.spaces)
      ..orderBy([
        // «Personal» siempre primero.
        (s) => OrderingTerm.asc(
              CustomExpression<int>('CASE WHEN id = 1 THEN 0 ELSE 1 END'),
            ),
        (s) => OrderingTerm.asc(s.name),
      ]);
    if (!includeArchived) q.where((s) => s.archived.equals(false));
    return q.watch();
  }

  Stream<List<SpaceUsage>> watchUsage() {
    return _db
        .customSelect(
          '''
SELECT s.id AS id,
       (SELECT COUNT(*) FROM transactions t WHERE t.space_id = s.id) AS tx,
       (SELECT COUNT(*) FROM recurring_rules r WHERE r.space_id = s.id) AS rec
FROM spaces s
''',
          readsFrom: {_db.spaces, _db.transactions, _db.recurringRules},
        )
        .watch()
        .asyncMap((rows) async {
      final spaces = await (_db.select(_db.spaces)
            ..orderBy([(s) => OrderingTerm.asc(s.name)]))
          .get();
      final byId = {for (final s in spaces) s.id: s};
      final out = <SpaceUsage>[
        for (final r in rows)
          if (byId[r.read<int>('id')] != null)
            SpaceUsage(
              byId[r.read<int>('id')]!,
              r.read<int>('tx'),
              r.read<int>('rec'),
            ),
      ];
      out.sort((a, b) {
        if (a.isPersonal != b.isPersonal) return a.isPersonal ? -1 : 1;
        return a.space.name.toLowerCase().compareTo(b.space.name.toLowerCase());
      });
      return out;
    });
  }

  String _clean(String name) => name.trim().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _assertNameFree(String name, {int? exceptId}) async {
    final all = await _db.select(_db.spaces).get();
    final lower = name.toLowerCase();
    for (final s in all) {
      if (s.id != exceptId && s.name.toLowerCase() == lower) {
        throw const SpaceException('Ya tienes un espacio con ese nombre.');
      }
    }
  }

  Future<int> create(String name, {int? colorValue}) async {
    final n = _clean(name);
    if (n.isEmpty) {
      throw const SpaceException('Escribe un nombre para el espacio.');
    }
    if (n.length > 40) {
      throw const SpaceException('El nombre puede tener hasta 40 letras.');
    }
    await _assertNameFree(n);
    return _db.into(_db.spaces).insert(
          SpacesCompanion.insert(name: n, colorValue: Value(colorValue)),
        );
  }

  Future<void> rename(int id, String name) async {
    final n = _clean(name);
    if (n.isEmpty) {
      throw const SpaceException('El nombre no puede quedar vacío.');
    }
    if (n.length > 40) {
      throw const SpaceException('El nombre puede tener hasta 40 letras.');
    }
    await _assertNameFree(n, exceptId: id);
    await (_db.update(_db.spaces)..where((s) => s.id.equals(id)))
        .write(SpacesCompanion(name: Value(n)));
  }

  /// Archivar oculta el espacio de los selectores; sus movimientos se quedan.
  Future<void> archive(int id) async {
    if (id == AppDatabase.personalSpaceId) {
      throw const SpaceException('«Personal» no se puede archivar.');
    }
    await (_db.update(_db.spaces)..where((s) => s.id.equals(id)))
        .write(const SpacesCompanion(archived: Value(true)));
  }

  Future<void> unarchive(int id) async {
    await (_db.update(_db.spaces)..where((s) => s.id.equals(id)))
        .write(const SpacesCompanion(archived: Value(false)));
  }

  /// Borra solo un espacio sin nada dentro. Con movimientos se archiva.
  Future<bool> deleteIfUnused(int id) async {
    if (id == AppDatabase.personalSpaceId) {
      throw const SpaceException('«Personal» no se puede eliminar.');
    }
    final used = await usageOf(id);
    if (used.isUsed) return false;
    await (_db.delete(_db.spaces)..where((s) => s.id.equals(id))).go();
    return true;
  }

  Future<SpaceUsage> usageOf(int id) async {
    final space = await (_db.select(_db.spaces)..where((s) => s.id.equals(id)))
        .getSingle();
    final tx = await _db.customSelect(
      'SELECT COUNT(*) AS c FROM transactions WHERE space_id = ?',
      variables: [Variable.withInt(id)],
      readsFrom: {_db.transactions},
    ).getSingle();
    final rec = await _db.customSelect(
      'SELECT COUNT(*) AS c FROM recurring_rules WHERE space_id = ?',
      variables: [Variable.withInt(id)],
      readsFrom: {_db.recurringRules},
    ).getSingle();
    return SpaceUsage(space, tx.read<int>('c'), rec.read<int>('c'));
  }
}
