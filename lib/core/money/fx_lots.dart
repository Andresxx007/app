/// Libro de dólares y USDT: lotes con costo propio y salida por FIFO.
///
/// Solo enteros. Cantidades en centavos de dólar; cambios en Bs por unidad
/// × 10.000 (6,96 → 69600); montos en centavos de Bs. Los redondeos son «mitad
/// hacia afuera del cero» y se hacen por lote, de modo que el total del libro
/// siempre es la suma de sus partes.
library;

/// Centavos × cambio ÷ 10.000, redondeado a la mitad hacia afuera del cero.
int fxBobCents(int unitCents, int rateE4) {
  final raw = unitCents * rateE4;
  final abs = raw.abs();
  final q = abs ~/ 10000;
  final r = abs % 10000;
  final rounded = r * 2 >= 10000 ? q + 1 : q;
  return raw < 0 ? -rounded : rounded;
}

/// Un lote: lo comprado, a qué cambio y cuánto queda.
///
/// [rateE4] nulo = «sin costo conocido» (saldo que ya existía antes del libro).
class Lot {
  Lot(this.id, this.date, this.rateE4, this.remainingCents);

  final int id;
  final DateTime date;
  final int? rateE4;
  int remainingCents;
}

/// Lo que una salida sacó de un lote.
class LotUse {
  const LotUse({
    required this.lotId,
    required this.usedCents,
    required this.proceedsBobCents,
    required this.costBobCents,
  });

  final int lotId;
  final int usedCents;

  /// Lo que se recibió por esta parte, al cambio de venta.
  final int proceedsBobCents;

  /// Costo en Bs de esta parte; nulo si el lote no tiene costo conocido.
  final int? costBobCents;

  /// Ganancia o pérdida realizada de esta parte; nula si no se conoce el costo.
  int? get gainBobCents =>
      costBobCents == null ? null : proceedsBobCents - costBobCents!;
}

/// Resultado de una salida de dólares.
class Disposal {
  const Disposal(this.uses);

  final List<LotUse> uses;

  int get usedCents => uses.fold(0, (s, u) => s + u.usedCents);
  int get proceedsBobCents => uses.fold(0, (s, u) => s + u.proceedsBobCents);

  /// Costo de las partes con costo conocido.
  int get knownCostBobCents =>
      uses.fold(0, (s, u) => s + (u.costBobCents ?? 0));

  /// Dólares que salieron de lotes sin costo conocido.
  int get unknownCostCents => uses
      .where((u) => u.costBobCents == null)
      .fold(0, (s, u) => s + u.usedCents);

  /// Ganancia o pérdida realizada, solo de lo que tiene costo conocido.
  int get gainBobCents => uses.fold(0, (s, u) => s + (u.gainBobCents ?? 0));
}

/// El libro no tiene tantos dólares como los que se quieren sacar.
class InsufficientLotsError extends StateError {
  InsufficientLotsError(this.missingCents)
    : super('No hay suficientes dólares en el libro');

  final int missingCents;
}

/// Saca [sellUsdCents] de los lotes más antiguos primero. **Modifica**
/// `remainingCents` de [lots]. Lanza [InsufficientLotsError] sin tocar nada si
/// no alcanza.
Disposal disposeFifo(List<Lot> lots, int sellUsdCents, int sellRateE4) {
  if (sellUsdCents <= 0) {
    throw ArgumentError('La cantidad debe ser mayor a cero');
  }
  final ordered = lots.where((l) => l.remainingCents > 0).toList()
    ..sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  final available = ordered.fold<int>(0, (s, l) => s + l.remainingCents);
  if (available < sellUsdCents) {
    throw InsufficientLotsError(sellUsdCents - available);
  }
  var left = sellUsdCents;
  final uses = <LotUse>[];
  for (final lot in ordered) {
    if (left == 0) break;
    final take = left < lot.remainingCents ? left : lot.remainingCents;
    uses.add(
      LotUse(
        lotId: lot.id,
        usedCents: take,
        proceedsBobCents: fxBobCents(take, sellRateE4),
        costBobCents: lot.rateE4 == null ? null : fxBobCents(take, lot.rateE4!),
      ),
    );
    lot.remainingCents -= take;
    left -= take;
  }
  return Disposal(uses);
}

/// Dólares que quedan en el libro.
int remainingCents(Iterable<Lot> lots) =>
    lots.fold(0, (s, l) => s + l.remainingCents);

/// Dólares que quedan con costo conocido.
int knownCostRemainingCents(Iterable<Lot> lots) =>
    lots.where((l) => l.rateE4 != null).fold(0, (s, l) => s + l.remainingCents);

/// Costo en Bs de lo que queda (solo lotes con costo conocido), sumado por lote.
int remainingCostBobCents(Iterable<Lot> lots) => lots
    .where((l) => l.rateE4 != null)
    .fold(0, (s, l) => s + fxBobCents(l.remainingCents, l.rateE4!));

/// Cambio promedio ponderado de lo que queda con costo conocido (× 10.000).
/// Nulo si no hay nada con costo conocido.
int? averageRateE4(Iterable<Lot> lots) {
  var qty = 0;
  var weighted = 0;
  for (final l in lots) {
    if (l.rateE4 == null || l.remainingCents <= 0) continue;
    qty += l.remainingCents;
    weighted += l.remainingCents * l.rateE4!;
  }
  if (qty == 0) return null;
  // Redondeo a la mitad hacia arriba, con enteros.
  return (weighted * 2 + qty) ~/ (qty * 2);
}

/// Valor en Bs de lo que queda (solo lotes con costo conocido) al cambio de
/// hoy, sumado por lote para que coincida con el costo y la ganancia.
int remainingValueBobCents(Iterable<Lot> lots, int currentRateE4) => lots
    .where((l) => l.rateE4 != null)
    .fold(0, (s, l) => s + fxBobCents(l.remainingCents, currentRateE4));

/// Ganancia no realizada en centavos de Bs con el cambio de hoy, solo de lo
/// que tiene costo conocido. Negativa si el dólar bajó.
int unrealizedGainBobCents(Iterable<Lot> lots, int currentRateE4) =>
    remainingValueBobCents(lots, currentRateE4) - remainingCostBobCents(lots);
