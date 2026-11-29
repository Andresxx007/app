import 'dart:io';

import 'package:bitacora/core/capture/payment_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Una muestra de `test/fixtures/notifications/*.txt`.
class Sample {
  Sample(this.file, this.app, this.package, this.title, this.text, this.expected);
  final String file;
  final String app;
  final String? package;
  final String title;
  final String text;
  final String expected;
  String get label => '$file · $app · «$text»';
}

/// Lee TODAS las muestras de la carpeta: para sumar una nueva basta con
/// agregar un archivo `.txt` con el mismo formato (ver el README de la carpeta).
List<Sample> loadSamples() {
  final dir = Directory('test/fixtures/notifications');
  final out = <Sample>[];
  final files = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.txt'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final name = f.uri.pathSegments.last;
    final blocks = f.readAsStringSync().split(RegExp(r'^---\s*$', multiLine: true));
    for (final b in blocks) {
      String? field(String key) {
        final m = RegExp('^$key:\\s*(.*)\$', multiLine: true).firstMatch(b);
        return m?.group(1)?.trim();
      }

      final text = field('texto');
      final expected = field('esperado');
      if (text == null || expected == null) continue;
      final pkg = field('paquete');
      out.add(
        Sample(
          name,
          field('app') ?? '',
          (pkg == null || pkg.startsWith('(?')) ? null : pkg,
          field('título') ?? '',
          text,
          expected,
        ),
      );
    }
  }
  return out;
}

/// «35,00 BOB recibido | NOMBRE» → pago esperado (nombre nulo si es «—»).
CapturedPayment parseExpected(String s) {
  final parts = s.split('|');
  final head = parts[0].trim().split(RegExp(r'\s+'));
  final who = parts.length > 1 ? parts[1].trim() : '—';
  return CapturedPayment(
    amountCents: int.parse(head[0].replaceAll('.', '').replaceAll(',', '')),
    currency: head[1],
    isIncoming: head[2] == 'recibido',
    counterparty: who == '—' ? null : who,
  );
}

void main() {
  group('muestras reales (todas las de la carpeta)', () {
    final samples = loadSamples();

    test('hay muestras', () => expect(samples.length, greaterThanOrEqualTo(7)));

    var amountDir = 0;
    var full = 0;
    for (final s in samples) {
      test('acierta: ${s.label}', () {
        final want = parseExpected(s.expected);
        final got = PaymentExtractor.extract(
          package: s.package,
          title: s.title,
          body: s.text,
        );
        expect(got, isNotNull, reason: 'no propuso nada');
        expect(got!.amountCents, want.amountCents);
        expect(got.currency, want.currency);
        expect(got.isIncoming, want.isIncoming);
        expect(got.counterparty, want.counterparty);
      });
    }

    test('resumen: aciertos «de N ejemplos»', () {
      for (final s in samples) {
        final want = parseExpected(s.expected);
        final got = PaymentExtractor.extract(
          package: s.package,
          title: s.title,
          body: s.text,
        );
        if (got != null &&
            got.amountCents == want.amountCents &&
            got.isIncoming == want.isIncoming &&
            got.currency == want.currency) {
          amountDir++;
          if (got.counterparty == want.counterparty) full++;
        }
      }
      // ignore: avoid_print
      print('EXTRACTOR: monto+dirección $amountDir de ${samples.length}; '
          'con contraparte $full de ${samples.length}');
      // Criterio del spec: al menos 90 % en monto y dirección.
      expect(amountDir / samples.length, greaterThanOrEqualTo(0.9));
    });

    test('con el paquete conocido igual acierta (el texto lo confirma)', () {
      for (final s in samples) {
        final got = PaymentExtractor.extract(
          package: 'com.ejemplo.app',
          title: s.title,
          body: s.text,
        );
        final want = parseExpected(s.expected);
        expect(got?.amountCents, want.amountCents, reason: s.label);
      }
    });
  });

  group('formatos de monto', () {
    int? p(String s) => parseAmountCents(s);
    test('formatos de las muestras y del spec', () {
      expect(p('1'), 100);
      expect(p('1,00'), 100);
      expect(p('35.00'), 3500);
      expect(p('1.00'), 100);
      expect(p('1.000'), 100000); // 3 dígitos = miles
      expect(p('1.000,50'), 100050);
      expect(p('1,000.50'), 100050);
      expect(p('12.345.678,9'), 1234567890);
      expect(p('0,5'), 50);
      expect(p('1,5'), 150);
      expect(p('1.'), 100); // punto de fin de frase
    });
    test('ambiguos o inválidos → nulo', () {
      expect(p('1.2345'), isNull);
      expect(p('0.500'), isNull);
      expect(p('1.000,500'), isNull);
      expect(p('1,00.00,00'), isNull);
      expect(p(''), isNull);
      expect(p('abc'), isNull);
    });

    CapturedPayment? e(String body, {String title = ''}) =>
        PaymentExtractor.extract(title: title, body: body);

    test('el monto sale con cualquier forma de escribirlo', () {
      expect(e('Recibiste Bs1')?.amountCents, 100);
      expect(e('Recibiste Bs 1,00')?.amountCents, 100);
      expect(e('Recibiste Bs.35.00')?.amountCents, 3500);
      expect(e('Recibiste Bs. 1.00')?.amountCents, 100);
      expect(e('Recibiste 1.00 bolivianos')?.amountCents, 100);
      expect(e('Recibiste Bs 1.000')?.amountCents, 100000);
      expect(e('Recibiste Bs 1.000,50')?.amountCents, 100050);
      expect(e('Recibiste 35.00 Bs')?.amountCents, 3500);
      expect(e('Recibiste Bs 1.00.')?.amountCents, 100);
    });
    test('dólares', () {
      final u = e('Recibiste USD 20.00 de ANA PEREZ');
      expect(u?.currency, 'USD');
      expect(u?.amountCents, 2000);
    });
  });

  group('pagos hechos (ejemplos escritos a mano, no son muestras reales)', () {
    test('pagaste con contraparte', () {
      final p = PaymentExtractor.extract(
        title: 'Pago realizado',
        body: 'Pagaste Bs 15.50 a TIENDA DON PEPE',
      );
      expect(p?.isIncoming, isFalse);
      expect(p?.amountCents, 1550);
      expect(p?.counterparty, 'TIENDA DON PEPE');
    });
    test('transferiste', () {
      final p = PaymentExtractor.extract(
        title: 'Transferencia',
        body: 'Transferiste Bs 200.00 a MARIA LOPEZ.',
      );
      expect(p?.isIncoming, isFalse);
      expect(p?.counterparty, 'MARIA LOPEZ');
    });
    test('otras formas de decir que salió dinero', () {
      for (final (title, body) in const [
        ('Transferencia exitosa', 'Bs 1.00 a la cuenta de MARIA LOPEZ'),
        ('Yape', 'Yapeaste Bs. 1.00 a MARIA LOPEZ'),
        ('Pago enviado', 'Se envió Bs 1,00 desde tu cuenta'),
        ('Banco', 'Realizaste una transferencia de Bs 1.00'),
        ('Banco', 'Has pagado Bs 1.00 con QR'),
        ('Banco', 'Se ha debitado Bs 1.00 de tu cuenta'),
      ]) {
        final p = PaymentExtractor.extract(title: title, body: body);
        expect(p?.isIncoming, isFalse, reason: '$title | $body');
        expect(p?.amountCents, 100, reason: '$title | $body');
      }
    });
    test('otras formas de decir que entró dinero', () {
      for (final (title, body) in const [
        ('Banco', 'Has recibido Bs 1.00 de MARIA LOPEZ'),
        ('Yape', 'MARIA LOPEZ te yapeó Bs. 1.00'),
        ('Banco', 'Se ha acreditado Bs 1.00 en tu cuenta'),
      ]) {
        final p = PaymentExtractor.extract(title: title, body: body);
        expect(p?.isIncoming, isTrue, reason: '$title | $body');
        expect(p?.amountCents, 100, reason: '$title | $body');
      }
    });
  });

  group('ambigüedad: NO se crea propuesta', () {
    test('sin monto', () {
      expect(
        PaymentExtractor.extract(title: 'Recibiste un pago', body: 'de ANA'),
        isNull,
      );
    });
    test('sin dirección', () {
      expect(
        PaymentExtractor.extract(title: 'Movimiento', body: 'Bs 50.00 en tu cuenta'),
        isNull,
      );
    });
    test('dirección contradictoria', () {
      expect(
        PaymentExtractor.extract(
          title: 'Recibiste y pagaste',
          body: 'Recibiste Bs 5.00 y pagaste Bs 5.00',
        ),
        isNull,
      );
    });
    test('monto ambiguo o cero', () {
      expect(PaymentExtractor.extract(title: '', body: 'Recibiste Bs 0.00'), isNull);
      expect(PaymentExtractor.extract(title: '', body: 'Recibiste Bs 1.2345'), isNull);
    });
    test('publicidad o claves no proponen nada', () {
      expect(
        PaymentExtractor.extract(
          title: 'Tu clave',
          body: 'Tu código de verificación es 483920',
        ),
        isNull,
      );
    });
  });

  group('nombres para aprender comercios', () {
    test('ordena palabras, sin tildes ni mayúsculas', () {
      expect(
        normalizeMerchant('QUISPE MAMANI ANA MARIA'),
        normalizeMerchant('Ana María Quispe Mamani'),
      );
      expect(normalizeMerchant('  Tienda  «Don José» '), 'don jose tienda');
      expect(normalizeMerchant('---'), '');
    });
  });
}
