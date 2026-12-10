import 'money.dart';

/// Tipo de movimiento que se entendió en una frase dictada.
enum EntryKind {
  expense,
  income,
  loanLent,
  loanBorrowed,
  tabCharge,
  fuelFill,
}

/// Lo que se entendió de una frase. Nunca se guarda sin que el usuario lo vea
/// y lo confirme en la tarjeta.
class ParsedEntry {
  const ParsedEntry({
    required this.kind,
    this.amountCents,
    this.currency = 'BOB',
    this.rateE4,
    this.what,
    this.person,
    this.accountHint,
    this.daysAgo = 0,
    this.ambiguousAmount = false,
    this.dollarPurchase = false,
  });

  final EntryKind kind;
  final int? amountCents;
  final String currency;

  /// Solo si se dijo «a 11,80» junto con dólares.
  final int? rateE4;

  /// «mercado», «almuerzo»…
  final String? what;

  /// Solo en préstamos.
  final String? person;

  /// «efectivo», «qr», «banco»…
  final String? accountHint;
  final int daysAgo;

  /// Se oyó más de un número («3 almuerzos de 25»): no se adivina el monto.
  final bool ambiguousAmount;

  /// «Compré 100 dólares (a 11,80)»: es cambio de bolivianos a dólares.
  final bool dollarPurchase;

  bool get isComplete => (amountCents ?? 0) > 0;
}

/// Analizador de reglas en español (no es IA) y sin internet.
class QuickEntryParser {
  const QuickEntryParser._();

  static String plain(String s) => s
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ñ', 'n')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static final _number =
      RegExp(r'(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)');
  static final _clock = RegExp(r'\ba las \d{1,2}(?::\d{2})?\b');
  static final _thousand = RegExp(r'\b(\d{1,3})\s+mil\b');
  static final _usd = RegExp(r'(\bdolar(es)?\b|\busd\b|\$us\b|\bus\$)');
  static final _rate =
      RegExp(r'\b(?:a|cambio(?: de)?)\s+(\d{1,2}(?:[.,]\d{1,4})?)\b');
  static final _lent = RegExp(
    r'\bpreste\s+(?:[\d.,]+\s+)?(?:(?:bs|bolivianos|dolares)\s+)?a\s+([a-z]+)',
  );
  static final _borrowed =
      RegExp(r'\bme prest(?:o|aron)\s+(?:a\s+)?([a-z]+)?');
  /// «fié 25 en la tienda de doña Rosa» (tras plain: fie…).
  static final _tabCharge = RegExp(
    r'\bfie(?:ron)?\b',
  );
  /// «cargué 100 de gasolina» / «cargue diésel 80».
  static final _fuelFill = RegExp(
    r'\bcargue\b',
  );
  static final _fuelType = RegExp(
    r'\b(gasolina|diesel|diesels?|gnv|gas)\b',
  );
  static final _tabWhere = RegExp(
    r'\ben\s+(?:(?:el|la|los|las|un|una)\s+)?(.+?)'
    r'(?=\s+(?:con|ayer|anteayer|hoy|a las)\b|$)',
  );
  static final _income = RegExp(
    r'\b(cobre|gane|me pagaron|me pago|me depositaron|me deposito|recibi|vendi|ingreso|me transfirieron)\b',
  );
  static final _what = RegExp(
    r'\b(?:en|de|para)\s+(?:(?:el|la|los|las|un|una|mi)\s+)?([a-z][a-z ]{1,29}?)'
    r'(?=\s+(?:con|por|ayer|anteayer|hoy|a las|desde)\b|$)',
  );
  static final _dollarPurchase = RegExp(
    r'\b(?:compre|cambie)\s+(?:[\d.,]+(?:\s+mil)?\s+)(?:dolares|usd)\b',
  );
  static final _account = RegExp(
    r'\bcon\s+(efectivo|qr|banco|tarjeta|billetera|yape|[a-z]+)',
  );

  /// Palabras que no son el concepto: verbos de gasto/ingreso, moneda, fecha,
  /// artículos y preposiciones.
  static const _filler = {
    'gaste', 'gasto', 'gastos', 'gastamos', 'pague', 'pagamos', 'pago',
    'compre', 'compramos', 'cobre', 'gane', 'recibi', 'vendi', 'ingreso',
    'ingresos', 'ingresaron', 'me', 'pagaron', 'depositaron', 'deposito',
    'transfirieron',     'fie', 'fieron', 'cargue', 'un', 'una', 'el', 'la', 'los', 'las',
    'de', 'del', 'en', 'por', 'para', 'bs', 'boliviano', 'bolivianos', 'dolar',
    'dolares', 'usd', 'hoy', 'ayer', 'anteayer', 'a', 'mi', 'mis', 'mil', 'y',
    'que', 'fue', 'fueron', 'es', 'son', 'con', 'desde',
    'gasolina', 'diesel', 'gnv', 'gas',
  };

  static final _withAccount = RegExp(
    r'\bcon\s+(?:efectivo|qr|banco|tarjeta|billetera|yape|[a-z]+)\b',
  );

  /// El concepto cuando la frase no trae «en/de/para»: de 1 a 3 palabras que
  /// quedan al quitar el relleno. Nulo si no queda nada claro.
  static String? _leftover(String rest) {
    final words = rest
        .replaceAll(_withAccount, ' ')
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length >= 3 && !_filler.contains(w))
        .where((w) => !RegExp(r'^\d+$').hasMatch(w))
        .toList();
    if (words.isEmpty || words.length > 3) return null;
    return words.join(' ');
  }

  static int? _cents(String raw) {
    try {
      final v = Money.parse(raw);
      return v > 0 ? v : null;
    } on FormatException {
      return null;
    }
  }

  static ParsedEntry parse(String input) {
    final t = plain(input);

    final isUsd = _usd.hasMatch(t);
    var rest = t;

    int? rateE4;
    if (isUsd) {
      final m = _rate.firstMatch(t);
      if (m != null) {
        try {
          final r = Money.parseRateE4(m.group(1)!);
          if (r > 0) rateE4 = r;
        } on FormatException {
          rateE4 = null;
        }
        rest = rest.replaceFirst(m.group(0)!, ' ');
      }
    }

    // La hora dicha («a las 3») no es un monto.
    rest = rest.replaceAll(_clock, ' ');

    // «2 mil» → 2.000. Solo enteros chicos; lo demás se escribe con cifras.
    int? amount;
    final thousand = _thousand.firstMatch(rest);
    if (thousand != null) {
      amount = int.parse(thousand.group(1)!) * 1000 * 100;
      rest = rest.replaceFirst(thousand.group(0)!, ' ');
    } else {
      final amountMatch = _number.firstMatch(rest);
      amount = amountMatch == null ? null : _cents(amountMatch.group(1)!);
      if (amountMatch != null) {
        rest = rest.replaceRange(amountMatch.start, amountMatch.end, ' ');
      }
    }
    final ambiguous = amount != null && _number.hasMatch(rest);
    if (ambiguous) amount = null;

    var kind = EntryKind.expense;
    String? person;
    String? what;
    final lent = _lent.firstMatch(t);
    final borrowed = _borrowed.firstMatch(t);
    final tab = _tabCharge.firstMatch(t);
    final fuel = _fuelFill.firstMatch(t);
    if (fuel != null && _fuelType.hasMatch(t)) {
      kind = EntryKind.fuelFill;
      final ft = _fuelType.firstMatch(t)?.group(1);
      what = switch (ft) {
        'diesel' || 'diesels' => 'diesel',
        'gnv' || 'gas' => 'gnv',
        _ => 'gasolina',
      };
    } else if (tab != null) {
      kind = EntryKind.tabCharge;
      final where = _tabWhere.firstMatch(t);
      person = where?.group(1)?.trim();
      if (person != null && person.isEmpty) person = null;
    } else if (lent != null) {
      kind = EntryKind.loanLent;
      person = lent.group(1);
    } else if (borrowed != null) {
      kind = EntryKind.loanBorrowed;
      // «me prestó Juan 500» o «me prestaron 500 de Juan».
      person = borrowed.group(1) ??
          RegExp(r'\bde\s+([a-z]+)').firstMatch(t)?.group(1);
    } else if (_income.hasMatch(t)) {
      kind = EntryKind.income;
    }

    if (kind == EntryKind.expense || kind == EntryKind.income) {
      final w = _what.firstMatch(rest);
      final candidate = w?.group(1)?.trim();
      if (candidate != null && !_usd.hasMatch(candidate)) what = candidate;
      // «taxi 15», «pagué el taxi 15 bolivianos»: sin «en/de/para», lo que
      // queda al quitar verbos, moneda y relleno es el concepto.
      what ??= _leftover(rest);
    }

    final acc = _account.firstMatch(t);
    final daysAgo = t.contains('anteayer') ? 2 : (RegExp(r'\bayer\b').hasMatch(t) ? 1 : 0);

    return ParsedEntry(
      kind: kind,
      amountCents: amount,
      currency: isUsd ? 'USD' : 'BOB',
      rateE4: rateE4,
      what: what,
      person: person,
      accountHint: acc?.group(1),
      daysAgo: daysAgo,
      ambiguousAmount: ambiguous,
      dollarPurchase: kind == EntryKind.expense && isUsd && _dollarPurchase.hasMatch(t),
    );
  }
}
