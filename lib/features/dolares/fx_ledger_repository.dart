import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/money/fx_lots.dart';

/// Errores del libro que se le muestran al usuario tal cual.
class FxLedgerException implements Exception {
  const FxLedgerException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Una salida junto con el lote del que salió (para el historial).
class FxDisposalView {
  const FxDisposalView(this.disposal, this.lot);
  final FxDisposal disposal;
  final FxLot lot;
}

/// Lo que se quitó del libro al borrar una transferencia, para poder deshacer.
class FxDetached {
  const FxDetached({this.lots = const [], this.disposals = const []});

  /// Lotes creados por la transferencia (sin ventas) que se eliminaron.
  final List<FxLot> lots;

  /// Salidas de la transferencia que se revirtieron.
  final List<FxDisposal> disposals;

  bool get isEmpty => lots.isEmpty && disposals.isEmpty;
}

/// Resumen del libro de un activo.
class FxSummary {
  const FxSummary({
    required this.asset,
    required this.bookCents,
    required this.knownCostCents,
    required this.unknownCents,
    required this.averageRateE4,
    required this.costBobCents,
    required this.valueBobCents,
    required this.gainBobCents,
  });

  final String asset;

  /// Lo que queda en el libro (con y sin costo conocido).
  final int bookCents;
  final int knownCostCents;

  /// Lo que queda sin costo conocido.
  final int unknownCents;
  final int? averageRateE4;

  /// Costo de lo que queda con costo conocido.
  final int costBobCents;

  /// Valor de hoy de lo que queda con costo conocido (nulo sin tipo de cambio).
  final int? valueBobCents;

  /// Ganancia no realizada (nula sin tipo de cambio o sin costo conocido).
  final int? gainBobCents;
}

/// Diferencia entre el libro y las cuentas en dólares: positiva si las
/// cuentas tienen más que el libro. Nunca se corrige sola.
int fxLedgerDifferenceCents({
  required int accountsCents,
  required int bookCents,
}) => accountsCents - bookCents;

class FxLedgerRepository {
  FxLedgerRepository(this._db);

  final AppDatabase _db;

  static const assets = ['USD', 'USDT'];

  Lot _toLot(FxLot l) => Lot(l.id, l.date, l.rateE4, l.remainingCents);

  Future<List<FxLot>> _rows(String asset) {
    return (_db.select(_db.fxLots)
          ..where((l) => l.asset.equals(asset))
          ..orderBy([
            (l) => OrderingTerm.asc(l.date),
            (l) => OrderingTerm.asc(l.id),
          ]))
        .get();
  }

  Stream<List<FxLot>> watchLots(String asset) {
    return (_db.select(_db.fxLots)
          ..where((l) => l.asset.equals(asset))
          ..orderBy([
            (l) => OrderingTerm.desc(l.date),
            (l) => OrderingTerm.desc(l.id),
          ]))
        .watch();
  }

  Stream<List<FxDisposalView>> watchDisposals(String asset) {
    final q =
        _db.select(_db.fxDisposals).join([
            innerJoin(
              _db.fxLots,
              _db.fxLots.id.equalsExp(_db.fxDisposals.lotId),
            ),
          ])
          ..where(_db.fxLots.asset.equals(asset))
          ..orderBy([
            OrderingTerm.desc(_db.fxDisposals.date),
            OrderingTerm.desc(_db.fxDisposals.id),
          ]);
    return q.watch().map(
      (rows) => [
        for (final r in rows)
          FxDisposalView(r.readTable(_db.fxDisposals), r.readTable(_db.fxLots)),
      ],
    );
  }

  /// ¿El libro de este activo ya se usa (tiene algún lote)?
  Future<bool> hasLots(String asset) async => (await _rows(asset)).isNotEmpty;

  Future<int> addLot({
    required String asset,
    required DateTime date,
    required int qtyCents,
    int? rateE4,
    int? accountId,
    String? note,
    int? transferGroup,
  }) async {
    if (!assets.contains(asset)) {
      throw const FxLedgerException('Elige dólares o USDT.');
    }
    if (qtyCents <= 0) {
      throw const FxLedgerException('La cantidad debe ser mayor a cero.');
    }
    if (rateE4 != null && rateE4 <= 0) {
      throw const FxLedgerException('El cambio debe ser mayor a cero.');
    }
    return _db
        .into(_db.fxLots)
        .insert(
          FxLotsCompanion.insert(
            asset: asset,
            date: date.toUtc(),
            qtyCents: qtyCents,
            remainingCents: qtyCents,
            rateE4: Value(rateE4),
            accountId: Value(accountId),
            note: Value(note),
            transferGroup: Value(transferGroup),
          ),
        );
  }

  /// Registra una salida (venta o gasto) y consume lotes por FIFO.
  Future<Disposal> sell({
    required String asset,
    required int qtyCents,
    required int sellRateE4,
    required DateTime date,
    int? transferGroup,
  }) async {
    if (qtyCents <= 0) {
      throw const FxLedgerException('La cantidad debe ser mayor a cero.');
    }
    if (sellRateE4 <= 0) {
      throw const FxLedgerException('El cambio debe ser mayor a cero.');
    }
    return await _db.transaction(() async {
      final rows = await _rows(asset);
      final lots = rows.map(_toLot).toList();
      final Disposal result;
      try {
        result = disposeFifo(lots, qtyCents, sellRateE4);
      } on InsufficientLotsError catch (e) {
        throw FxLedgerException(
          'El libro tiene menos de lo que quieres sacar: '
          'faltan ${_fmt(e.missingCents)} $asset.',
        );
      }
      for (final u in result.uses) {
        final lot = lots.firstWhere((l) => l.id == u.lotId);
        await (_db.update(_db.fxLots)..where((l) => l.id.equals(u.lotId)))
            .write(FxLotsCompanion(remainingCents: Value(lot.remainingCents)));
        await _db
            .into(_db.fxDisposals)
            .insert(
              FxDisposalsCompanion.insert(
                lotId: u.lotId,
                date: date.toUtc(),
                qtyCents: u.usedCents,
                sellRateE4: sellRateE4,
                costBobCents: Value(u.costBobCents),
                proceedsBobCents: u.proceedsBobCents,
                transferGroup: Value(transferGroup),
              ),
            );
      }
      return result;
    });
  }

  String _fmt(int cents) {
    final whole = cents ~/ 100;
    final frac = (cents % 100).toString().padLeft(2, '0');
    return '$whole,$frac';
  }

  Future<int> _disposalCount(int lotId) async {
    final r = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM fx_disposals WHERE lot_id = ?',
          variables: [Variable.withInt(lotId)],
          readsFrom: {_db.fxDisposals},
        )
        .getSingle();
    return r.read<int>('c');
  }

  /// Un lote con ventas no se puede eliminar.
  Future<void> deleteLot(int id) async {
    if (await _disposalCount(id) > 0) {
      throw const FxLedgerException(
        'Este lote ya tiene ventas o gastos registrados, por eso no se puede '
        'eliminar: el historial dejaría de cuadrar.',
      );
    }
    await (_db.delete(_db.fxLots)..where((l) => l.id.equals(id))).go();
  }

  /// Se llama al borrar una transferencia. Lanza [FxLedgerException] si la
  /// transferencia creó un lote que ya tiene ventas. Si no, quita del libro lo
  /// que la transferencia había registrado y lo devuelve para poder deshacer.
  /// Debe correr dentro de la transacción que borra la transferencia.
  Future<FxDetached> detachTransfer(int group) async {
    final lots = await (_db.select(
      _db.fxLots,
    )..where((l) => l.transferGroup.equals(group))).get();
    for (final l in lots) {
      if (await _disposalCount(l.id) > 0) {
        throw const FxLedgerException(
          'Esta transferencia creó un lote de dólares que ya tiene ventas o '
          'gastos en el libro, por eso no se puede eliminar.',
        );
      }
    }
    final disposals = await (_db.select(
      _db.fxDisposals,
    )..where((d) => d.transferGroup.equals(group))).get();
    for (final d in disposals) {
      final lot = await (_db.select(
        _db.fxLots,
      )..where((l) => l.id.equals(d.lotId))).getSingle();
      await (_db.update(_db.fxLots)..where((l) => l.id.equals(lot.id))).write(
        FxLotsCompanion(remainingCents: Value(lot.remainingCents + d.qtyCents)),
      );
    }
    if (disposals.isNotEmpty) {
      await (_db.delete(
        _db.fxDisposals,
      )..where((d) => d.transferGroup.equals(group))).go();
    }
    if (lots.isNotEmpty) {
      await (_db.delete(
        _db.fxLots,
      )..where((l) => l.transferGroup.equals(group))).go();
    }
    return FxDetached(lots: lots, disposals: disposals);
  }

  /// Deshace [detachTransfer]. Si el libro cambió y ya no se puede repetir una
  /// salida, no la vuelve a registrar (el libro queda como estaba al borrar).
  Future<void> reattachTransfer(FxDetached d) async {
    for (final l in d.lots) {
      await _db
          .into(_db.fxLots)
          .insert(
            FxLotsCompanion(
              id: Value(l.id),
              asset: Value(l.asset),
              date: Value(l.date),
              qtyCents: Value(l.qtyCents),
              remainingCents: Value(l.remainingCents),
              rateE4: Value(l.rateE4),
              accountId: Value(l.accountId),
              note: Value(l.note),
              transferGroup: Value(l.transferGroup),
            ),
          );
    }
    // Una salida solo se repite si todos sus lotes siguen con saldo.
    final lotsById = <int, FxLot>{};
    var ok = true;
    for (final x in d.disposals) {
      final lot = await (_db.select(
        _db.fxLots,
      )..where((l) => l.id.equals(x.lotId))).getSingleOrNull();
      if (lot == null) {
        ok = false;
        break;
      }
      lotsById[x.lotId] = lot;
    }
    if (!ok) return;
    final need = <int, int>{};
    for (final x in d.disposals) {
      need[x.lotId] = (need[x.lotId] ?? 0) + x.qtyCents;
    }
    for (final e in need.entries) {
      if (lotsById[e.key]!.remainingCents < e.value) return;
    }
    for (final e in need.entries) {
      await (_db.update(_db.fxLots)..where((l) => l.id.equals(e.key))).write(
        FxLotsCompanion(
          remainingCents: Value(lotsById[e.key]!.remainingCents - e.value),
        ),
      );
    }
    for (final x in d.disposals) {
      await _db
          .into(_db.fxDisposals)
          .insert(
            FxDisposalsCompanion(
              id: Value(x.id),
              lotId: Value(x.lotId),
              date: Value(x.date),
              qtyCents: Value(x.qtyCents),
              sellRateE4: Value(x.sellRateE4),
              costBobCents: Value(x.costBobCents),
              proceedsBobCents: Value(x.proceedsBobCents),
              transferGroup: Value(x.transferGroup),
            ),
          );
    }
  }

  /// Cuentas y valor de hoy del libro de [asset]. [currentRateE4] nulo = sin
  /// tipo de cambio guardado: no se calcula valor ni ganancia.
  static FxSummary summarize(
    String asset,
    List<FxLot> rows,
    int? currentRateE4,
  ) {
    final lots = rows.map((l) => Lot(l.id, l.date, l.rateE4, l.remainingCents));
    final list = lots.toList();
    final known = knownCostRemainingCents(list);
    final cost = remainingCostBobCents(list);
    final hasRate = currentRateE4 != null && currentRateE4 > 0;
    return FxSummary(
      asset: asset,
      bookCents: remainingCents(list),
      knownCostCents: known,
      unknownCents: remainingCents(list) - known,
      averageRateE4: averageRateE4(list),
      costBobCents: cost,
      valueBobCents: hasRate && known > 0
          ? remainingValueBobCents(list, currentRateE4)
          : null,
      gainBobCents: hasRate && known > 0
          ? unrealizedGainBobCents(list, currentRateE4)
          : null,
    );
  }

  Future<FxSummary> summary(String asset, int? currentRateE4) async =>
      summarize(asset, await _rows(asset), currentRateE4);
}
