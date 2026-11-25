import 'package:drift/drift.dart';

import '../db/database.dart';
import 'money.dart';

/// Origen que el usuario le pone a un tipo de cambio.
const fxSourceLabels = ['oficial', 'paralelo', 'otro'];

String fxSourceDisplay(String label) => switch (label) {
      'oficial' => 'Oficial',
      'paralelo' => 'Paralelo',
      _ => 'Otro',
    };

/// Tipos de cambio guardados por el usuario. No hay valores por defecto:
/// si no hay ninguno, [hasAny] es falso y hay que pedirlo.
class FxRates {
  const FxRates({
    this.officialE4,
    this.parallelE4,
    this.officialUpdatedAt,
    this.parallelUpdatedAt,
    this.officialSource = 'oficial',
    this.parallelSource = 'paralelo',
  });

  static const empty = FxRates();

  /// Después de estos días Resumen pide actualizar (el cambio se mueve a diario).
  static const staleAfterDays = 3;

  final int? officialE4;
  final int? parallelE4;
  final DateTime? officialUpdatedAt;
  final DateTime? parallelUpdatedAt;
  final String officialSource;
  final String parallelSource;

  bool get hasAny => (officialE4 ?? 0) > 0 || (parallelE4 ?? 0) > 0;

  int? _rate(String kind) {
    final v = kind == 'parallel' ? parallelE4 : officialE4;
    return (v ?? 0) > 0 ? v : null;
  }

  /// Tipo realmente usado: el preferido si existe; si no, el otro.
  String? activeKind(String preferredKind) {
    if (_rate(preferredKind) != null) return preferredKind;
    final other = preferredKind == 'parallel' ? 'official' : 'parallel';
    return _rate(other) != null ? other : null;
  }

  /// Bs por USD × 10.000 para convertir. 0 si todavía no hay ninguno.
  int activeE4(String preferredKind) {
    final k = activeKind(preferredKind);
    return k == null ? 0 : _rate(k)!;
  }

  DateTime? updatedAt(String kind) =>
      kind == 'parallel' ? parallelUpdatedAt : officialUpdatedAt;

  String sourceOf(String kind) =>
      kind == 'parallel' ? parallelSource : officialSource;

  /// Etiqueta del tipo que se está usando, p. ej. «oficial».
  String? activeSource(String preferredKind) {
    final k = activeKind(preferredKind);
    return k == null ? null : sourceOf(k);
  }

  /// Días (calendario local) desde que se guardó el tipo usado.
  int? ageDays(String preferredKind, [DateTime? now]) {
    final k = activeKind(preferredKind);
    if (k == null) return null;
    final at = updatedAt(k);
    if (at == null) return null;
    final n = (now ?? DateTime.now());
    final a = at.toLocal();
    final d = DateTime(n.year, n.month, n.day)
        .difference(DateTime(a.year, a.month, a.day))
        .inDays;
    return d < 0 ? 0 : d;
  }

  /// Días si el tipo usado está viejo (más de [staleAfterDays]); si no, nulo.
  int? staleDays(String preferredKind, [DateTime? now]) {
    final d = ageDays(preferredKind, now);
    return (d != null && d > staleAfterDays) ? d : null;
  }

  /// El otro tipo, solo si existe y difiere más de 2 % del usado.
  ({String kind, int rateE4})? meaningfulSecond(String preferredKind) {
    final used = activeKind(preferredKind);
    if (used == null) return null;
    final other = used == 'parallel' ? 'official' : 'parallel';
    final o = _rate(other);
    final u = _rate(used)!;
    if (o == null) return null;
    final diff = (o - u).abs();
    if (diff * 100 <= u * 2) return null;
    return (kind: other, rateE4: o);
  }

  String freshnessLabel(String preferredKind, [DateTime? now]) {
    final d = ageDays(preferredKind, now);
    if (d == null) return 'Sin fecha';
    if (d <= 0) return 'de hoy';
    if (d == 1) return 'de hace 1 día';
    return 'de hace $d días';
  }
}

class FxService {
  FxService(this._db);

  final AppDatabase _db;

  Stream<FxRates> watchRates() {
    return (_db.select(_db.exchangeRates)
          ..orderBy([
            (t) => OrderingTerm.desc(t.date),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .watch()
        .map(fromRows);
  }

  Future<FxRates> currentRates() async {
    final rows = await (_db.select(_db.exchangeRates)
          ..orderBy([
            (t) => OrderingTerm.desc(t.date),
            (t) => OrderingTerm.desc(t.id),
          ]))
        .get();
    return fromRows(rows);
  }

  /// [rows] debe venir de más nuevo a más viejo.
  static FxRates fromRows(List<ExchangeRate> rows) {
    int? official;
    int? parallel;
    DateTime? officialAt;
    DateTime? parallelAt;
    var officialSource = 'oficial';
    var parallelSource = 'paralelo';
    for (final r in rows) {
      if (r.kind == 'official' && official == null) {
        official = r.bobPerUsdE4;
        officialAt = r.date;
        officialSource = r.sourceLabel;
      } else if (r.kind == 'parallel' && parallel == null) {
        parallel = r.bobPerUsdE4;
        parallelAt = r.date;
        parallelSource = r.sourceLabel;
      }
    }
    return FxRates(
      officialE4: official,
      parallelE4: parallel,
      officialUpdatedAt: officialAt,
      parallelUpdatedAt: parallelAt,
      officialSource: officialSource,
      parallelSource: parallelSource,
    );
  }

  Future<void> setRate({
    required String kind,
    required int bobPerUsdE4,
    String? sourceLabel,
    DateTime? at,
  }) async {
    if (bobPerUsdE4 <= 0) {
      throw ArgumentError('El tipo de cambio debe ser mayor a 0');
    }
    final label = sourceLabel ?? (kind == 'parallel' ? 'paralelo' : 'oficial');
    await _db.into(_db.exchangeRates).insert(
          ExchangeRatesCompanion.insert(
            kind: Value(kind),
            bobPerUsdE4: bobPerUsdE4,
            date: (at ?? DateTime.now()).toUtc(),
            sourceLabel: Value(label),
          ),
        );
  }

  /// Texto «Bs 11,78» para mostrar un tipo.
  static String formatRate(int rateE4) => Money.formatRate(rateE4);
}
