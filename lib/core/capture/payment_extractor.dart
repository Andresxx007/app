/// Extracción de pagos desde el texto de una notificación (1.6b).
///
/// Todo es local y sin red. Principio: es preferible no proponer a proponer mal;
/// si falta el monto o la dirección (pagaste/recibiste) no se devuelve nada.
/// Experimental: los formatos salen de las muestras reales de
/// `test/fixtures/notifications/` y se prueban con TODAS las muestras que haya.
library;

/// Un pago entendido a partir de una notificación.
class CapturedPayment {
  const CapturedPayment({
    required this.amountCents,
    required this.currency,
    required this.isIncoming,
    this.counterparty,
  });

  /// Centavos enteros, siempre positivos.
  final int amountCents;

  /// `BOB` o `USD`.
  final String currency;

  /// `true` = recibiste dinero; `false` = pagaste.
  final bool isIncoming;

  /// Quién pagó o a quién se pagó. Nulo si la notificación no lo dice
  /// (un pago sin contraparte es válido).
  final String? counterparty;

  @override
  String toString() =>
      'CapturedPayment($amountCents $currency ${isIncoming ? 'in' : 'out'} '
      '| $counterparty)';
}

/// Minúsculas, sin tildes, solo letras y números.
String foldText(String s) {
  const from = 'áàäâãéèëêíìïîóòöôõúùüûñÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÑ';
  const to = 'aaaaaeeeeiiiiooooouuuunAAAAAEEEEIIIIOOOOOUUUUN';
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().toLowerCase();
}

/// Nombre de comercio o persona normalizado para aprender reglas: minúsculas,
/// sin tildes ni signos, palabras **ordenadas** (así «QUISPE MAMANI ANA» y
/// «ANA QUISPE MAMANI» son el mismo). Vacío si no queda nada.
String normalizeMerchant(String name) {
  final words = foldText(name)
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .split(' ')
      .where((w) => w.isNotEmpty)
      .toList()
    ..sort();
  return words.join(' ');
}

/// Convierte un monto escrito («1», «1,00», «35.00», «1.000», «1.000,50»,
/// «1,000.50») a centavos enteros. Regla: 1 o 2 dígitos tras el último
/// separador = decimales; 3 = miles. Devuelve nulo si es ambiguo o inválido.
int? parseAmountCents(String raw) {
  var s = raw.trim().replaceAll(RegExp(r'[.,]+$'), '');
  if (s.isEmpty || !RegExp(r'^\d[\d.,]*$').hasMatch(s)) return null;
  final last = s.lastIndexOf(RegExp(r'[.,]'));
  String whole;
  String frac;
  if (last < 0) {
    whole = s;
    frac = '';
  } else {
    final after = s.substring(last + 1);
    final before = s.substring(0, last);
    if (after.length >= 4) return null;
    if (after.length == 3) {
      // Miles: los separadores del entero deben ser del mismo tipo.
      final sepIsDot = s[last] == '.';
      if (before.contains(sepIsDot ? ',' : '.')) return null;
      final cleaned = before.replaceAll(RegExp(r'[.,]'), '');
      if (cleaned == '0' || cleaned.isEmpty) return null; // «0.500»: dudoso
      whole = cleaned + after;
      frac = '';
    } else {
      // Decimales: lo anterior solo puede ser miles del otro tipo.
      final decIsDot = s[last] == '.';
      final other = decIsDot ? ',' : '.';
      if (before.contains(decIsDot ? '.' : ',')) return null;
      if (before.contains(other) &&
          !RegExp('^\\d{1,3}(\\$other\\d{3})+\$').hasMatch(before)) {
        return null;
      }
      whole = before.replaceAll(other, '');
      frac = after;
    }
  }
  if (whole.isEmpty) return null;
  final w = int.tryParse(whole);
  if (w == null) return null;
  final f = frac.isEmpty ? 0 : int.parse(frac.padRight(2, '0'));
  return w * 100 + f;
}

/// Un formato conocido: sirve para sacar la contraparte con más certeza.
class _Format {
  const _Format(this.id, this.packages, this.hint, this.counterparty);

  final String id;

  /// Paquetes Android conocidos. Vacío hasta que el modo diagnóstico los dé.
  final Set<String> packages;

  /// Rasgo del texto (ya sin tildes y en minúsculas) que lo confirma.
  final RegExp hint;

  /// Extrae la contraparte del texto **original**; `null` si no hay.
  final String? Function(String text) counterparty;
}

String? _clean(String? s) {
  if (s == null) return null;
  var t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  t = t.replaceAll(RegExp(r'[.,;:]+$'), '').trim();
  if (t.isEmpty) return null;
  final f = foldText(t);
  if (f == 'sin nombre' || f == 'sin titular' || f == 'anonimo') return null;
  return t;
}

String? _group(RegExp re, String text) {
  final m = re.firstMatch(text);
  return m == null ? null : _clean(m.group(1));
}

final _formats = <_Format>[
  // Banco BISA: «…en tu cuenta XXXX, de NOMBRE, por Bs.35.00»
  _Format(
    'bisa',
    const {},
    RegExp(r'abono, en tu cuenta'),
    (t) => _group(RegExp(r',\s*de\s+(.+?),\s*por\b', caseSensitive: false), t),
  ),
  // Banco Económico: «Recibiste un pago por Bs1, de NOMBRE en la cuenta: …»
  _Format(
    'economico',
    const {},
    RegExp(r'pago por .+, de .+ en la cuenta'),
    (t) => _group(
      RegExp(r',\s*de\s+(.+?)\s+en la cuenta', caseSensitive: false),
      t,
    ),
  ),
  // Banco Ganadero (GanaMóvil): sin contraparte.
  _Format(
    'ganadero',
    const {},
    RegExp(r'en la cuenta que termina'),
    (t) => null,
  ),
  // BNB: «Recibiste un abono de NOMBRE por 1.00 bolivianos.»
  _Format(
    'bnb',
    const {},
    RegExp(r'abono de .+ por .+ bolivianos'),
    (t) => _group(
      RegExp(r'abono de\s+(.+?)\s+por\b', caseSensitive: false),
      t,
    ),
  ),
  // Yape: «QR DE NOMBRE te envió Bs. 1.00»
  _Format(
    'yape',
    const {},
    RegExp(r'te envio\b'),
    (t) => _group(
      RegExp(
        r'^(?:.*?\bqr\s+de\s+)?(.+?)\s+te\s+envi[óo]',
        caseSensitive: false,
      ),
      t,
    ),
  ),
  // Yolo Pago: «Recibiste Bs 1.00 de sin nombre» (o el texto cortado en «de»).
  _Format(
    'yolo',
    const {},
    RegExp(r'recibiste bs\s*[\d.,]+\s+de\b'),
    (t) => _group(
      RegExp(r'\bde\s+(.+)$', caseSensitive: false),
      t.replaceFirst(RegExp(r'^.*?bs\.?\s*[\d.,]+', caseSensitive: false), ''),
    ),
  ),
];

/// Contrapartes en textos de formato desconocido (se prueba en orden).
final _genericCounterparty = <RegExp>[
  RegExp(r'\b(?:de|desde)\s+([A-ZÁÉÍÓÚÑ][A-ZÁÉÍÓÚÑa-záéíóúñ ]{2,60}?)'
      r'(?=\s*(?:,|\.|\bpor\b|\ben\b|\bcon\b|$))'),
  RegExp(r'\b(?:a|para)\s+([A-ZÁÉÍÓÚÑ][A-ZÁÉÍÓÚÑa-záéíóúñ ]{2,60}?)'
      r'(?=\s*(?:,|\.|\bpor\b|\ben\b|\bcon\b|$))'),
];

class PaymentExtractor {
  const PaymentExtractor._();

  static final _amountBefore = RegExp(
    r'(?<![A-Za-z])(?:bs\.?|bob|usd|\$us|us\$)\s*(\d[\d.,]*)',
    caseSensitive: false,
  );
  static final _amountAfter = RegExp(
    r'(\d[\d.,]*)\s*(?:bolivianos?\b|bs\b|bob\b|usd\b|d[oó]lares\b)',
    caseSensitive: false,
  );
  static final _in = RegExp(
    r'\b(recibiste|recibido|recibida|has recibido|abono|abonado|abonaron|'
    r'deposito|te envio|te enviaron|te transfirieron|te pago|credito|'
    r'acreditaron|acreditado|te yapeo|te yapearon)\b',
  );
  static final _out = RegExp(
    r'\b(pagaste|pago realizado|pago exitoso|pago enviado|compra|enviaste|'
    r'transferiste|transferencia exitosa|transferencia realizada|'
    r'transferencia enviada|realizaste|yapeaste|has pagado|has enviado|'
    r'has transferido|debito|se debito|debitado|retiro)\b',
  );
  static final _usd = RegExp(r'\b(usd|\$us|us\$|dolar|dolares)\b');

  /// Devuelve `null` si el monto o la dirección no son claros.
  ///
  /// [package] ayuda a elegir el formato; el texto lo confirma. Sin paquete
  /// (o con uno desconocido) el formato se reconoce solo por el texto.
  static CapturedPayment? extract({
    String? package,
    required String title,
    required String body,
  }) {
    final text = '$title $body'.trim();
    final folded = foldText(text);
    final m = _amountBefore.firstMatch(text) ?? _amountAfter.firstMatch(text);
    if (m == null) return null;
    final cents = parseAmountCents(m.group(1)!);
    if (cents == null || cents <= 0) return null;

    final incoming = _in.hasMatch(folded);
    final outgoing = _out.hasMatch(folded);
    if (incoming == outgoing) return null; // sin dirección, o contradictoria

    final fmt = _pick(package, folded);
    String? who;
    if (fmt != null) {
      who = fmt.counterparty(body.isEmpty ? text : body);
    } else {
      for (final re in _genericCounterparty) {
        who = _group(re, body.isEmpty ? text : body);
        if (who != null) break;
      }
    }
    return CapturedPayment(
      amountCents: cents,
      currency: _usd.hasMatch(folded) ? 'USD' : 'BOB',
      isIncoming: incoming,
      counterparty: who,
    );
  }

  /// Si el paquete es conocido manda; el texto es la segunda verificación.
  static _Format? _pick(String? package, String folded) {
    if (package != null && package.isNotEmpty) {
      for (final f in _formats) {
        if (f.packages.contains(package) && f.hint.hasMatch(folded)) return f;
      }
    }
    for (final f in _formats) {
      if (f.hint.hasMatch(folded)) return f;
    }
    return null;
  }

  /// Nombre del formato reconocido (para pruebas y diagnóstico), o nulo.
  static String? formatOf({String? package, required String text}) =>
      _pick(package, foldText(text))?.id;
}
