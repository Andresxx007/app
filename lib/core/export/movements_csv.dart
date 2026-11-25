import 'dart:convert';

/// Una fila lista para exportar (sin depender de Drift para poder probarla).
class CsvMovement {
  const CsvMovement({
    required this.date,
    required this.account,
    required this.currency,
    required this.kindLabel,
    required this.category,
    required this.cents,
    required this.note,
    this.space = '',
  });

  final DateTime date;
  final String account;
  final String currency;
  final String kindLabel;
  final String category;

  /// Con signo: positivo entra dinero, negativo sale.
  final int cents;
  final String note;
  final String space;
}

/// CSV para Excel: separador `;`, coma decimal, UTF-8 con BOM, fin de línea CRLF.
class MovementsCsv {
  const MovementsCsv._();

  static const header = [
    'Fecha',
    'Cuenta',
    'Moneda',
    'Tipo',
    'Categoría',
    'Monto',
    'Nota',
    'Espacio',
  ];

  /// 123456 → `1234,56`; −5 → `-0,05`. Aritmética entera, sin miles.
  static String amount(int cents) {
    final neg = cents < 0;
    final abs = cents.abs();
    final whole = abs ~/ 100;
    final frac = (abs % 100).toString().padLeft(2, '0');
    return '${neg ? '-' : ''}$whole,$frac';
  }

  static String date(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  /// Escapa un campo. Además neutraliza fórmulas (`=`, `+`, `-`, `@`) que
  /// Excel ejecutaría al abrir el archivo, salvo que sea un número válido.
  static String field(String raw) {
    var v = raw.replaceAll('\r\n', ' ').replaceAll('\n', ' ').replaceAll('\r', ' ');
    if (v.isNotEmpty && '=+-@'.contains(v[0]) && !_looksNumeric(v)) {
      v = "'$v";
    }
    if (v.contains(';') || v.contains('"')) {
      v = '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }

  static bool _looksNumeric(String v) => RegExp(r'^-?\d+(,\d+)?$').hasMatch(v);

  static String build(Iterable<CsvMovement> rows) {
    final b = StringBuffer()..write(header.join(';'))..write('\r\n');
    for (final r in rows) {
      b
        ..write(
          [
            date(r.date),
            field(r.account),
            r.currency,
            field(r.kindLabel),
            field(r.category),
            amount(r.cents),
            field(r.note),
            field(r.space),
          ].join(';'),
        )
        ..write('\r\n');
    }
    return b.toString();
  }

  /// Bytes UTF-8 con BOM (Excel en Windows detecta bien los acentos).
  static List<int> bytes(Iterable<CsvMovement> rows) =>
      [0xEF, 0xBB, 0xBF, ...utf8.encode(build(rows))];
}
