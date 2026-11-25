import 'dart:convert';

import 'package:bitacora/core/export/movements_csv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('monto con coma decimal y signo', () {
    expect(MovementsCsv.amount(123456), '1234,56');
    expect(MovementsCsv.amount(-5), '-0,05');
    expect(MovementsCsv.amount(0), '0,00');
    expect(MovementsCsv.amount(-10000), '-100,00');
  });

  test('campos con ; o comillas se escapan', () {
    expect(MovementsCsv.field('a;b'), '"a;b"');
    expect(MovementsCsv.field('dijo "hola"'), '"dijo ""hola"""');
    expect(MovementsCsv.field('línea1\nlínea2'), 'línea1 línea2');
  });

  test('neutraliza fórmulas pero no números', () {
    expect(MovementsCsv.field('=SUMA(A1)'), "'=SUMA(A1)");
    expect(MovementsCsv.field('@cmd'), "'@cmd");
    expect(MovementsCsv.field('-5,00'), '-5,00');
    expect(MovementsCsv.field('Pago'), 'Pago');
  });

  test('archivo con BOM, cabecera y CRLF', () {
    final rows = [
      CsvMovement(
        date: DateTime(2026, 11, 3),
        account: 'Efectivo',
        currency: 'BOB',
        kindLabel: 'Gasto',
        category: 'Comida',
        cents: -2550,
        note: 'Almuerzo; con Ana',
        space: 'Pris Studio',
      ),
    ];
    final bytes = MovementsCsv.bytes(rows);
    expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
    final text = utf8.decode(bytes.skip(3).toList());
    final lines = text.split('\r\n');
    expect(lines[0], 'Fecha;Cuenta;Moneda;Tipo;Categoría;Monto;Nota;Espacio');
    expect(
      lines[1],
      '2026-11-03;Efectivo;BOB;Gasto;Comida;-25,50;"Almuerzo; con Ana";Pris Studio',
    );
  });
}
