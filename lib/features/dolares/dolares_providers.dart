import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../finanzas/providers.dart';
import 'fx_ledger_repository.dart';

final fxLedgerRepositoryProvider = Provider<FxLedgerRepository>((ref) {
  return FxLedgerRepository(ref.watch(databaseProvider));
});

final fxLotsProvider = StreamProvider.family<List<FxLot>, String>((ref, asset) {
  return ref.watch(fxLedgerRepositoryProvider).watchLots(asset);
});

final fxDisposalsProvider = StreamProvider.family<List<FxDisposalView>, String>(
  (ref, asset) {
    return ref.watch(fxLedgerRepositoryProvider).watchDisposals(asset);
  },
);

/// Tipo de cambio guardado que se usa para valorar el libro (nulo si no hay).
final fxLedgerRateProvider = Provider<int?>((ref) {
  final rates = ref.watch(fxRatesProvider).asData?.value;
  if (rates == null || !rates.hasAny) return null;
  final rate = rates.activeE4(ref.watch(financePrefsProvider).fxKind);
  return rate > 0 ? rate : null;
});

final fxSummaryProvider = Provider.family<AsyncValue<FxSummary>, String>((
  ref,
  asset,
) {
  final lots = ref.watch(fxLotsProvider(asset));
  final rate = ref.watch(fxLedgerRateProvider);
  return lots.whenData((l) => FxLedgerRepository.summarize(asset, l, rate));
});
