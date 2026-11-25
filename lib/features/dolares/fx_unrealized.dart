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
    required this.bookCents,
    required this.accountsCents,
    this.rateDate,
  });

  /// Positiva si el dólar subió respecto de lo que pagaste; negativa si bajó.
  final int gainBobCents;

  /// Tipo de cambio guardado con el que se valoró.
  final int rateE4;

  /// Fecha en que se guardó ese tipo de cambio.
  final DateTime? rateDate;

  /// Dólares que hay en el libro (centavos de USD).
  final int bookCents;

  /// Saldo en USD de tus cuentas (centavos de USD).
  final int accountsCents;

  /// El libro cubre justo lo que tienes en cuentas en dólares: solo entonces la
  /// ganancia del libro describe a tu patrimonio sin dudas.
  bool get coversAccounts => bookCents == accountsCents;
}

/// Suma la ganancia de los libros dados. Nulo si no hay tipo de cambio
/// guardado, si no hay lotes o si ningún lote tiene costo conocido: en esos
/// casos no se inventa ninguna cifra.
FxUnrealized? fxUnrealizedFrom(
  Iterable<FxSummary> summaries, {
  required int? rateE4,
  required int accountsCents,
  DateTime? rateDate,
}) {
  if (rateE4 == null || rateE4 <= 0) return null;
  var any = false;
  var gain = 0;
  var book = 0;
  for (final s in summaries) {
    book += s.bookCents;
    final g = s.gainBobCents;
    if (g == null) continue;
    any = true;
    gain += g;
  }
  if (!any) return null;
  return FxUnrealized(
    gainBobCents: gain,
    rateE4: rateE4,
    rateDate: rateDate,
    bookCents: book,
    accountsCents: accountsCents,
  );
}

String _clean(String s) => s.replaceAll('\u00a0', ' ').trim();

/// «+610,00 Bs» o «-610,00 Bs».
String fxSignedBs(int cents) =>
    '${cents < 0 ? '-' : '+'}${_clean(Money.format(cents.abs(), 'BOB'))}';

/// Cuando el libro no coincide con las cuentas en dólares no se muestra la
/// ganancia ni la frase del patrimonio: se dice cuánto cubre el libro.
String fxCoverageNote(FxUnrealized u) {
  String usd(int c) => _clean(Money.format(c, 'USD'));
  if (u.bookCents < u.accountsCents) {
    return 'Tu libro de dólares cubre ${usd(u.bookCents)} de ${usd(u.accountsCents)}';
  }
  return 'Tu libro de dólares tiene ${usd(u.bookCents)} y tus cuentas ${usd(u.accountsCents)}';
}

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
  final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
  final accountsUsd = accounts
      .where((b) => b.account.currency == 'USD' && !b.account.archived)
      .fold<int>(0, (s, b) => s + b.balance);
  final rates = ref.watch(fxRatesProvider).asData?.value;
  final kind = rates?.activeKind(ref.watch(financePrefsProvider).fxKind);
  return fxUnrealizedFrom(
    summaries,
    rateE4: rate,
    accountsCents: accountsUsd,
    rateDate: kind == null ? null : rates?.updatedAt(kind),
  );
});
