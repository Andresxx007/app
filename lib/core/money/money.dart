import 'package:intl/intl.dart';

/// Dinero siempre en enteros (centavos). Nunca uses [double] para saldos.
class Money {
  const Money._();

  /// "182,40", "1.234,56" o "182.40" → centavos.
  static int parse(String text) {
    var t = text
        .trim()
        .replaceAll(' ', '')
        .replaceAll('Bs', '')
        .replaceAll('USD', '')
        .replaceAll('\$', '');
    if (t.isEmpty) return 0;
    if (t.contains(',') && t.contains('.')) {
      t = t.replaceAll('.', '').replaceAll(',', '.');
    } else if (t.contains(',')) {
      t = t.replaceAll(',', '.');
    }
    return (double.parse(t) * 100).round();
  }

  /// Tipo de cambio: "6,96" → 69600 (×10.000).
  static int parseRateE4(String text) {
    var t = text.trim().replaceAll(' ', '');
    if (t.isEmpty) return 0;
    if (t.contains(',')) t = t.replaceAll('.', '').replaceAll(',', '.');
    return (double.parse(t) * 10000).round();
  }

  static String formatRate(int rateE4) {
    final v = rateE4 / 10000;
    return NumberFormat('#,##0.00', 'es_BO').format(v);
  }

  static String format(int cents, String currency) {
    final f = NumberFormat.currency(
      locale: 'es_BO',
      symbol: currency == 'USD' ? 'USD ' : 'Bs ',
      decimalDigits: 2,
    );
    return f.format(cents / 100);
  }

  /// Con signo explícito para no depender solo del color.
  static String formatSigned(int cents, String currency, {required bool income}) {
    final abs = format(cents.abs(), currency);
    return income ? '+ $abs' : '− $abs';
  }

  /// rateE4: Bs por 1 USD × 10.000 (6,96 → 69600)
  static int usdToBob(int usdCents, int rateE4) =>
      (usdCents * rateE4 / 10000).round();

  static int bobToUsd(int bobCents, int rateE4) =>
      (bobCents * 10000 / rateE4).round();

  static int convert(int cents, String from, String to, int rateE4) {
    if (from == to) return cents;
    return from == 'USD' ? usdToBob(cents, rateE4) : bobToUsd(cents, rateE4);
  }
}
