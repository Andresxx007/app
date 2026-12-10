import 'package:bitacora/core/money/quick_entry_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ParsedEntry p(String s) => QuickEntryParser.parse(s);

  test('gasté 20 en el mercado', () {
    final r = p('gasté 20 en el mercado');
    expect(r.kind, EntryKind.expense);
    expect(r.amountCents, 2000);
    expect(r.currency, 'BOB');
    expect(r.what, 'mercado');
  });

  test('gasté 35,50 en almuerzo con efectivo', () {
    final r = p('gasté 35,50 en almuerzo con efectivo');
    expect(r.kind, EntryKind.expense);
    expect(r.amountCents, 3550);
    expect(r.what, 'almuerzo');
    expect(r.accountHint, 'efectivo');
  });

  test('cobré 200 de Carlos', () {
    final r = p('cobré 200 de Carlos');
    expect(r.kind, EntryKind.income);
    expect(r.amountCents, 20000);
    expect(r.what, 'carlos');
  });

  test('presté 300 a María', () {
    final r = p('presté 300 a María');
    expect(r.kind, EntryKind.loanLent);
    expect(r.amountCents, 30000);
    expect(r.person, 'maria');
  });

  test('fié 25 en la tienda de doña Rosa', () {
    final r = p('fié 25 en la tienda de doña Rosa');
    expect(r.kind, EntryKind.tabCharge);
    expect(r.amountCents, 2500);
    expect(r.person, 'tienda de dona rosa');
  });

  test('fié 100 ayer', () {
    final r = p('fié 100 ayer');
    expect(r.kind, EntryKind.tabCharge);
    expect(r.amountCents, 10000);
    expect(r.daysAgo, 1);
  });

  test('cargué 100 de gasolina', () {
    final r = p('cargué 100 de gasolina');
    expect(r.kind, EntryKind.fuelFill);
    expect(r.amountCents, 10000);
    expect(r.what, 'gasolina');
  });

  test('cargue 80 de gnv', () {
    final r = p('cargue 80 de gnv');
    expect(r.kind, EntryKind.fuelFill);
    expect(r.amountCents, 8000);
    expect(r.what, 'gnv');
  });

  test('cargué diésel 150', () {
    final r = p('cargué diésel 150');
    expect(r.kind, EntryKind.fuelFill);
    expect(r.amountCents, 15000);
    expect(r.what, 'diesel');
  });

  test('me prestó Juan 500', () {
    final r = p('me prestó Juan 500');
    expect(r.kind, EntryKind.loanBorrowed);
    expect(r.amountCents, 50000);
    expect(r.person, 'juan');
  });

  test('compré 50 dólares a 11,80', () {
    final r = p('compré 50 dólares a 11,80');
    expect(r.kind, EntryKind.expense);
    expect(r.currency, 'USD');
    expect(r.amountCents, 5000);
    expect(r.rateE4, 118000);
  });

  test('gasté 1.500 en el alquiler ayer', () {
    final r = p('gasté 1.500 en el alquiler ayer');
    expect(r.kind, EntryKind.expense);
    expect(r.amountCents, 150000);
    expect(r.what, 'alquiler');
    expect(r.daysAgo, 1);
  });

  test('hola: sin monto, no se puede guardar', () {
    final r = p('hola');
    expect(r.amountCents, isNull);
    expect(r.isComplete, isFalse);
  });

  test('anteayer cuenta dos días', () {
    expect(p('gasté 10 en pan anteayer').daysAgo, 2);
  });

  test('«a 11,80» da rateE4 == 118000 y no se confunde con el monto', () {
    final r = p('compré 50 dólares a 11,80');
    expect(r.rateE4, 118000);
    expect(r.amountCents, 5000);
    expect(p('vendí 100 dólares a 11,8').rateE4, 118000);
    expect(p('compré 20 dólares cambio de 11,75').rateE4, 117500);
  });

  test('dólares sin cambio dicho: no inventa un tipo de cambio', () {
    final r = p('compré 50 dólares');
    expect(r.currency, 'USD');
    expect(r.amountCents, 5000);
    expect(r.rateE4, isNull);
  });

  test('monto con miles y decimales: 1.500,50', () {
    final r = p('gasté 1.500,50 en el alquiler');
    expect(r.amountCents, 150050);
    expect(r.what, 'alquiler');
    expect(p('gasté 12.345,60 en repuestos').amountCents, 1234560);
    expect(p('gasté 1500 en el alquiler').amountCents, 150000);
  });

  test('«2 mil» son 2.000 y la hora no es un monto', () {
    expect(p('gasté 2 mil en el alquiler').amountCents, 200000);
    expect(p('a las 3 gasté 20 en taxi').amountCents, 2000);
    expect(p('gasté 20 en taxi a las 15:30').amountCents, 2000);
  });

  test('me prestaron 500 de Juan: persona y monto', () {
    final r = p('me prestaron 500 de Juan');
    expect(r.kind, EntryKind.loanBorrowed);
    expect(r.amountCents, 50000);
    expect(r.person, 'juan');
  });

  group('1.5b: frases del dictado', () {
    test('gasté 1.500,50 en el alquiler', () {
      final r = p('gasté 1.500,50 en el alquiler');
      expect(r.kind, EntryKind.expense);
      expect(r.amountCents, 150050);
      expect(r.what, 'alquiler');
      expect(r.ambiguousAmount, isFalse);
    });

    test('cobré 5 mil de Carlos', () {
      final r = p('cobré 5 mil de Carlos');
      expect(r.kind, EntryKind.income);
      expect(r.amountCents, 500000);
      expect(r.what, 'carlos');
    });

    test('compré 100 dólares a 11,80: compra de dólares', () {
      final r = p('Compré 100 dólares a 11,80');
      expect(r.currency, 'USD');
      expect(r.amountCents, 10000);
      expect(r.rateE4, 118000);
      expect(r.dollarPurchase, isTrue);
      expect(r.ambiguousAmount, isFalse);
    });

    test('gastar dólares en algo no es compra de dólares', () {
      expect(p('gasté 20 dólares en la cena').dollarPurchase, isFalse);
      expect(p('compré pan por 20 dólares').dollarPurchase, isFalse);
    });

    test('gasté 20 con QR ayer', () {
      final r = p('gasté 20 con QR ayer');
      expect(r.amountCents, 2000);
      expect(r.accountHint, 'qr');
      expect(r.daysAgo, 1);
    });

    test('frase sin monto', () {
      final r = p('gasté en el mercado');
      expect(r.amountCents, isNull);
      expect(r.ambiguousAmount, isFalse);
      expect(r.isComplete, isFalse);
    });

    test('«3 almuerzos de 25» es ambiguo: no adivina el monto', () {
      final r = p('3 almuerzos de 25');
      expect(r.amountCents, isNull);
      expect(r.ambiguousAmount, isTrue);
      expect(r.isComplete, isFalse);
    });
  });

  group('concepto sin «en/de/para»', () {
    test('«taxi 15» y «15 taxi»', () {
      expect(p('taxi 15').what, 'taxi');
      expect(p('taxi 15').amountCents, 1500);
      expect(p('15 taxi').what, 'taxi');
    });

    test('«pagué el taxi 15 bolivianos»', () {
      final r = p('pagué el taxi 15 bolivianos');
      expect(r.what, 'taxi');
      expect(r.amountCents, 1500);
      expect(r.currency, 'BOB');
    });

    test('quita la cuenta y la fecha: «almuerzo 25 con efectivo ayer»', () {
      final r = p('almuerzo 25 con efectivo ayer');
      expect(r.what, 'almuerzo');
      expect(r.accountHint, 'efectivo');
      expect(r.daysAgo, 1);
    });

    test('ingresos: «sueldo 4500»', () {
      final r = p('recibí sueldo 4500');
      expect(r.kind, EntryKind.income);
      expect(r.what, 'sueldo');
    });

    test('si hay «en/de/para», manda eso', () {
      expect(p('gasté 20 en el mercado').what, 'mercado');
    });

    test('sin concepto claro no inventa nada', () {
      expect(p('gasté 20').what, isNull);
      expect(p('compré 50 dólares').what, isNull);
      expect(p('gasté 20 con QR').what, isNull);
    });

    test('demasiadas palabras sueltas: no adivina', () {
      expect(p('gasté 20 pan leche huevos queso arroz').what, isNull);
    });
  });

  test('el cambio sin dólares no se toma como cambio', () {
    final r = p('gasté 50 a las 3 en taxi');
    expect(r.currency, 'BOB');
    expect(r.rateE4, isNull);
    expect(r.amountCents, 5000);
  });
}
