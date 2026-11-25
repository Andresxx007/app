import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money/money.dart';
import '../finanzas/providers.dart';
import 'dolares_providers.dart';
import 'fx_ledger_repository.dart';

/// Ganancia no realizada por el cambio del dólar (1.10 B3): lo que valen hoy
/// los dólares del libro con costo conocido, menos lo que costaron. No está
/// en las cuentas ni se cobra: es solo cuánto del patrimonio viene del cambio.
class FxUnrealized {
  const FxUnrealized({
    required this.gainBobCents,
    required this.rateE4,
    this.rateDate,
  });

  /// Positiva si el dólar subió respecto de lo que pagaste; negativa si bajó.
  final int gainBobCents;

  /// Tipo de cambio guardado con el que se valoró.
  final int rateE4;

  /// Fecha en que se guardó ese tipo de cambio.
  final DateTime? rateDate;
}

/// Suma la ganancia de los libros dados. Nulo si no hay tipo de cambio
/// guardado, si no hay lotes o si ningún lote tiene costo conocido: en esos
/// casos no se inventa ninguna cifra.
FxUnrealized? fxUnrealizedFrom(
  Iterable<FxSummary> summaries, {
  required int? rateE4,
  DateTime? rateDate,
}) {
  if (rateE4 == null || rateE4 <= 0) return null;
  var any = false;
  var gain = 0;
  for (final s in summaries) {
    final g = s.gainBobCents;
    if (g == null) continue;
    any = true;
    gain += g;
  }
  if (!any) return null;
  return FxUnrealized(gainBobCents: gain, rateE4: rateE4, rateDate: rateDate);
}

String _clean(String s) => s.replaceAll('\u00a0', ' ').trim();

/// «+610,00 Bs» o «-610,00 Bs».
String fxSignedBs(int cents) =>
    '${cents < 0 ? '-' : '+'}${_clean(Money.format(cents.abs(), 'BOB'))}';

String fxUnrealizedLabel(FxUnrealized u) =>
    'Ganancia por el cambio del dólar (no realizada): '
    '${fxSignedBs(u.gainBobCents)}';

/// «Con el cambio de Bs 6,96 del 23 nov 2026. Sin esa ganancia, tu patrimonio
/// sería 12.000,00 Bs.»: separa lo que tienes de lo que solo subió por el dólar.
String fxUnrealizedDetail(FxUnrealized u, {required int netWorthBobCents}) {
  final date = u.rateDate == null
      ? ''
      : ' del ${DateFormat('d MMM y', 'es_BO').format(u.rateDate!.toLocal())}';
  final without = netWorthBobCents - u.gainBobCents;
  return 'Con el cambio de Bs ${Money.formatRate(u.rateE4)}$date. '
      'Sin esa ganancia, tu patrimonio sería '
      '${without < 0 ? '-' : ''}${_clean(Money.format(without.abs(), 'BOB'))}.';
}

final fxUnrealizedProvider = Provider<FxUnrealized?>((ref) {
  final rate = ref.watch(fxLedgerRateProvider);
  if (rate == null) return null;
  final summaries = <FxSummary>[];
  for (final asset in FxLedgerRepository.assets) {
    final s = ref.watch(fxSummaryProvider(asset)).asData?.value;
    if (s != null) summaries.add(s);
  }
  final rates = ref.watch(fxRatesProvider).asData?.value;
  final kind = rates?.activeKind(ref.watch(financePrefsProvider).fxKind);
  return fxUnrealizedFrom(
    summaries,
    rateE4: rate,
    rateDate: kind == null ? null : rates?.updatedAt(kind),
  );
});
