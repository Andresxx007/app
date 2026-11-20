import 'package:drift/drift.dart';

import '../db/database.dart';
import 'money.dart';

class FxRates {
  const FxRates({
    required this.officialE4,
    required this.parallelE4,
  });

  final int officialE4;
  final int parallelE4;

  int rateE4(String kind) => kind == 'parallel' ? parallelE4 : officialE4;

  String formatRate(String kind) => Money.formatRate(rateE4(kind));
}

class FxService {
  FxService(this._db);

  final AppDatabase _db;

  Stream<FxRates> watchRates() {
    return (_db.select(_db.exchangeRates)
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .watch()
        .map(_fromRows);
  }

  Future<FxRates> currentRates() async {
    final rows = await (_db.select(_db.exchangeRates)
          ..orderBy([(t) => OrderingTerm.desc(t.date)]))
        .get();
    return _fromRows(rows);
  }

  FxRates _fromRows(List<ExchangeRate> rows) {
    int official = 69600;
    int parallel = 100000;
    for (final r in rows) {
      if (r.kind == 'official') {
        official = r.bobPerUsdE4;
        break;
      }
    }
    for (final r in rows) {
      if (r.kind == 'parallel') {
        parallel = r.bobPerUsdE4;
        break;
      }
    }
    return FxRates(officialE4: official, parallelE4: parallel);
  }

  Future<void> setRate({
    required String kind,
    required int bobPerUsdE4,
  }) async {
    await _db.into(_db.exchangeRates).insert(
          ExchangeRatesCompanion.insert(
            kind: Value(kind),
            bobPerUsdE4: bobPerUsdE4,
            date: DateTime.now().toUtc(),
          ),
        );
  }
}
