import 'package:intl/intl.dart';

/// Dinero siempre en enteros (centavos). Nunca uses [double] para saldos.
class Money {
  const Money._();

  /// Parsea texto boliviano/latino a centavos.
  ///
  /// Ejemplos: `"182,40"` → 18240 · `"1.234,56"` → 123456 · `"1.234"` → 123400
  /// (un solo punto + 3 dígitos = miles).
  static int parse(String text) {
    var t = text
        .trim()
        .replaceAll('\u00a0', '')
        .replaceAll(' ', '')
        .replaceAll(RegExp(r'bs\.?', caseSensitive: false), '')
        .replaceAll(RegExp(r'usd', caseSensitive: false), '')
        .replaceAll('\$', '');
    if (t.isEmpty) return 0;

    final negative = t.startsWith('-');
    if (negative) t = t.substring(1);
    if (t.isEmpty) throw FormatException('Monto vacío');

    String normalized;
    final lastComma = t.lastIndexOf(',');
    final lastDot = t.lastIndexOf('.');

    if (lastComma >= 0 && lastDot >= 0) {
      // El último separador es el decimal.
      if (lastComma > lastDot) {
        normalized = t.replaceAll('.', '').replaceAll(',', '.');
      } else {
        normalized = t.replaceAll(',', '');
      }
    } else if (lastComma >= 0) {
      // En Bolivia la coma es decimal: "182,40" / "1,5".
      normalized = t.replaceAll(',', '.');
    } else if (lastDot >= 0) {
      final decimals = t.length - lastDot - 1;
      if (decimals == 3 && t.indexOf('.') == lastDot) {
        // "1.234" → miles en Bolivia.
        normalized = t.replaceAll('.', '');
      } else {
        normalized = t;
      }
    } else {
      normalized = t;
    }

    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(normalized)) {
      throw FormatException('Monto inválido');
    }

    final parts = normalized.split('.');
    final whole = int.parse(parts[0]);
    var frac = 0;
    if (parts.length > 1) {
      var dec = parts[1];
      if (dec.length > 2) {
        // Redondeo a 2 decimales (medio hacia arriba en positivos).
        final third = dec.length > 2 ? int.parse(dec[2]) : 0;
        dec = dec.substring(0, 2);
        frac = int.parse(dec.padRight(2, '0'));
        if (third >= 5) frac += 1;
        if (frac >= 100) {
          return (negative ? -1 : 1) * ((whole + 1) * 100);
        }
      } else {
        frac = int.parse(dec.padRight(2, '0'));
      }
    }

    final cents = whole * 100 + frac;
    return negative ? -cents : cents;
  }

  /// Tipo de cambio: "6,96" → 69600 (×10.000).
  static int parseRateE4(String text) {
    var t = text.trim().replaceAll(' ', '');
    if (t.isEmpty) return 0;
    if (t.contains(',') && t.contains('.')) {
      if (t.lastIndexOf(',') > t.lastIndexOf('.')) {
        t = t.replaceAll('.', '').replaceAll(',', '.');
      } else {
        t = t.replaceAll(',', '');
      }
    } else if (t.contains(',')) {
      t = t.replaceAll(',', '.');
    }
    final parts = t.split('.');
    final whole = int.parse(parts[0]);
    var frac = 0;
    if (parts.length > 1) {
      final dec = parts[1].padRight(4, '0').substring(0, 4);
      frac = int.parse(dec);
    }
    return whole * 10000 + frac;
  }

  static String formatRate(int rateE4) {
    final v = rateE4 / 10000;
    return NumberFormat('#,##0.00', 'es_BO').format(v);
  }

  /// Número con coma decimal y punto de miles (1.234,56). Para porcentajes y
  /// valores de gráficos que no llevan símbolo de moneda.
  static String formatDecimal(num value, {int digits = 2}) {
    final pattern = digits <= 0 ? '#,##0' : '#,##0.${'0' * digits}';
    return NumberFormat(pattern, 'es_BO').format(value);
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

  /// rateE4: Bs por 1 USD × 10.000 (6,96 → 69600). Aritmética entera.
  static int usdToBob(int usdCents, int rateE4) {
    if (rateE4 == 0) return 0;
    final neg = usdCents < 0;
    final v = usdCents.abs();
    final raw = v * rateE4;
    var out = raw ~/ 10000;
    final rem = raw % 10000;
    if (rem >= 5000) out += 1;
    return neg ? -out : out;
  }

  static int bobToUsd(int bobCents, int rateE4) {
    if (rateE4 == 0) return 0;
    final neg = bobCents < 0;
    final v = bobCents.abs();
    final raw = v * 10000;
    var out = raw ~/ rateE4;
    final rem = raw % rateE4;
    if (rem * 2 >= rateE4) out += 1;
    return neg ? -out : out;
  }

  static int convert(int cents, String from, String to, int rateE4) {
    if (from == to) return cents;
    return from == 'USD' ? usdToBob(cents, rateE4) : bobToUsd(cents, rateE4);
  }
}
