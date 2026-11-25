import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'money.dart';

/// Tipo de cambio oficial leído de la página pública del BCB.
class BcbRate {
  const BcbRate({required this.rateE4, this.publishedOn});

  /// Bs por USD × 10.000 (11,78 → 117800).
  final int rateE4;

  /// Fecha que muestra la página, si se pudo leer.
  final DateTime? publishedOn;
}

class BcbRateException implements Exception {
  const BcbRateException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Lee el valor de la tarjeta «Tipo de cambio oficial» de https://www.bcb.gob.bo/.
///
/// Es la única consulta de red de la app y solo ocurre cuando el usuario
/// toca «Traer el oficial del BCB». La página puede cambiar de formato: si
/// no se reconoce, se devuelve nulo y el usuario lo escribe a mano.
class BcbRateClient {
  const BcbRateClient({
    this.url = 'https://www.bcb.gob.bo/',
    this.timeout = const Duration(seconds: 12),
  });

  final String url;
  final Duration timeout;

  Future<BcbRate> fetch() async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(timeout);
      req.headers.set(HttpHeaders.acceptHeader, 'text/html');
      final res = await req.close().timeout(timeout);
      if (res.statusCode != 200) {
        throw const BcbRateException('El BCB no respondió. Inténtalo luego.');
      }
      final body = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));
      final parsed = parseBcbHtml(body);
      if (parsed == null) {
        throw const BcbRateException(
          'No pude leer el valor en la página del BCB. Escríbelo a mano.',
        );
      }
      return parsed;
    } on BcbRateException {
      rethrow;
    } on TimeoutException {
      throw const BcbRateException('El BCB tardó demasiado. Inténtalo luego.');
    } on SocketException {
      throw const BcbRateException('Sin conexión a internet.');
    } on HandshakeException {
      throw const BcbRateException('No se pudo abrir una conexión segura.');
    } on HttpException {
      throw const BcbRateException('El BCB no respondió. Inténtalo luego.');
    } on FormatException {
      throw const BcbRateException(
        'No pude leer el valor en la página del BCB. Escríbelo a mano.',
      );
    } finally {
      client.close(force: true);
    }
  }
}

/// Extrae el tipo de cambio oficial del HTML de la portada del BCB.
/// Devuelve nulo si no lo reconoce con seguridad.
BcbRate? parseBcbHtml(String html) {
  // La página repite el nombre de la clase en su CSS (`.bcb-tco-num{`); solo
  // vale el elemento con el atributo class y una cifra adentro.
  final num = RegExp(
    r'''class=["'][^"']*\bbcb-tco-num\b[^"']*["'][^>]*>\s*([0-9][0-9.,]*)\s*<''',
  ).firstMatch(html);
  if (num == null) return null;
  // La fecha va en la cabecera de la misma tarjeta, poco antes de la cifra.
  final start = num.start > 2500 ? num.start - 2500 : 0;
  final before = html.substring(start, num.start);
  if (!before.contains('Tipo de cambio oficial')) return null;

  int rateE4;
  try {
    rateE4 = Money.parseRateE4(num.group(1)!);
  } catch (_) {
    return null;
  }
  // Bs por USD razonable (evita leer otra cifra por error).
  if (rateE4 < 10000 || rateE4 > 500000) return null;

  DateTime? date;
  final dates =
      RegExp(r'''datetime=["'](\d{4})-(\d{2})-(\d{2})''').allMatches(before);
  final d = dates.isEmpty ? null : dates.last;
  if (d != null) {
    date = DateTime(
      int.parse(d.group(1)!),
      int.parse(d.group(2)!),
      int.parse(d.group(3)!),
    );
  }
  return BcbRate(rateE4: rateE4, publishedOn: date);
}
