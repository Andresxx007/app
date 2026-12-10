import '../../../core/money/money.dart';
import '../../../core/money/quick_entry_parser.dart';

const dictationNoAmount = 'No entendí el monto. Dilo de nuevo o escríbelo.';
const dictationAmbiguous =
    'Escuché más de un número. Escribe el monto correcto.';
const dictationNoSpanish =
    'El dictado en español no está disponible en este teléfono. '
    'Escribe el movimiento a mano.';
const dictationUsdFallback =
    'Se registra como gasto en USD. El libro de dólares llega en una versión '
    'posterior.';

/// Idioma del dictado de dinero: es_BO, si no es_MX, si no es_ES. Nulo si el
/// teléfono no tiene ninguno.
String? pickMoneyLocale(Iterable<String> ids) {
  String norm(String s) => s.replaceAll('-', '_').toLowerCase();
  final list = ids.toList();
  for (final want in const ['es_bo', 'es_mx', 'es_es']) {
    for (final id in list) {
      if (norm(id) == want) return id;
    }
  }
  return null;
}

/// Centavos → texto para un campo de monto («1500,50»).
String centsToField(int cents) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

DateTime dictationDate(DateTime now, int daysAgo) =>
    daysAgo == 0 ? now : now.subtract(Duration(days: daysAgo));

/// «alquiler» → «Alquiler».
String dictationConcept(String? what) {
  final w = what?.trim() ?? '';
  if (w.isEmpty) return '';
  return w[0].toUpperCase() + w.substring(1);
}

/// Datos mínimos de una cuenta para elegirla sin depender de la base.
class DictationAccount {
  const DictationAccount({
    required this.id,
    required this.name,
    required this.type,
    required this.currency,
  });
  final int id;
  final String name;
  final String type;
  final String currency;
}

bool _matchesHint(DictationAccount a, String hint) {
  switch (hint) {
    case 'efectivo':
      return a.type == 'cash';
    case 'qr':
    case 'banco':
    case 'tarjeta':
      return a.type == 'bank';
    case 'billetera':
    case 'yape':
      return a.type == 'wallet';
  }
  return QuickEntryParser.plain(a.name).contains(hint);
}

/// Cuenta para el movimiento dictado: la que se nombró («con efectivo/qr/
/// banco»), si no la última usada, si no la primera en esa moneda.
int? resolveDictationAccount({
  required List<DictationAccount> accounts,
  required String currency,
  String? hint,
  int? lastUsedId,
}) {
  if (accounts.isEmpty) return null;
  if (hint != null && hint.isNotEmpty) {
    var matches = accounts.where((a) => _matchesHint(a, hint)).toList();
    if (matches.isEmpty && hint == 'qr') {
      matches = accounts.where((a) => a.type == 'wallet').toList();
    }
    if (matches.isNotEmpty) {
      final sameCurrency = matches.where((a) => a.currency == currency);
      return (sameCurrency.isNotEmpty ? sameCurrency.first : matches.first).id;
    }
  }
  if (lastUsedId != null && accounts.any((a) => a.id == lastUsedId)) {
    return lastUsedId;
  }
  final sameCurrency = accounts.where((a) => a.currency == currency);
  return (sameCurrency.isNotEmpty ? sameCurrency.first : accounts.first).id;
}

/// Palabras dichas que apuntan a una categoría habitual. Cada grupo lista los
/// nombres de categoría que acepta (sin tildes) y las palabras que lo delatan.
const _categoryKeywords = <(List<String>, List<String>)>[
  (
    ['alimentacion', 'comida', 'alimentos', 'mercado', 'supermercado'],
    [
      'almuerzo', 'desayuno', 'cena', 'comida', 'mercado', 'super',
      'supermercado', 'pollo', 'carne', 'pan', 'panaderia', 'saltena',
      'tucumana', 'anticucho', 'restaurante', 'restaurant', 'cafe', 'api',
      'hamburguesa', 'pizza', 'fruta', 'verdura', 'abarrotes', 'refresco',
      'gaseosa', 'jugo', 'helado', 'sandwich', 'snack', 'galleta', 'menu', 'salchipapa', 'fricase', 'sopa', 'huevo', 'leche', 'arroz',
    ],
  ),
  (
    ['transporte', 'movilidad', 'pasajes'],
    [
      'taxi', 'micro', 'minibus', 'trufi', 'pasaje', 'gasolina', 'diesel',
      'combustible', 'uber', 'indriver', 'teleferico', 'bus', 'flota',
      'parqueo', 'garaje', 'peaje', 'mototaxi', 'radiotaxi', 'colectivo',
    ],
  ),
  (
    ['servicios', 'servicios basicos'],
    [
      'luz', 'agua', 'internet', 'gas', 'telefono', 'celular', 'recarga',
      'megas', 'entel', 'tigo', 'viva', 'cable', 'wifi', 'expensas', 'netflix',
      'spotify', 'factura',
    ],
  ),
  (
    ['salud'],
    [
      'farmacia', 'medicina', 'medicamento', 'remedio', 'doctor', 'medico',
      'consulta', 'clinica', 'hospital', 'dentista', 'pastilla', 'analisis',
      'laboratorio', 'vacuna', 'optica', 'lentes',
    ],
  ),
  (
    ['ocio', 'entretenimiento', 'diversion', 'salidas'],
    [
      'cine', 'fiesta', 'bar', 'cerveza', 'trago', 'juego', 'paseo', 'viaje',
      'concierto', 'discoteca', 'boliche', 'karaoke', 'entrada', 'partido',
    ],
  ),
  (
    ['educacion', 'estudios'],
    [
      'colegio', 'universidad', 'curso', 'libro', 'matricula', 'mensualidad',
      'cuaderno', 'fotocopia', 'utiles', 'clase', 'instituto', 'tesis',
    ],
  ),
  (
    ['sueldo', 'salario'],
    ['sueldo', 'salario', 'quincena', 'aguinaldo'],
  ),
  (
    ['otros ingresos', 'ventas', 'ingresos extra'],
    ['venta', 'vendi', 'propina', 'regalo', 'bono', 'comision'],
  ),
];

List<String> _words(String s) => QuickEntryParser.plain(s)
    .split(RegExp(r'[^a-z0-9]+'))
    .where((w) => w.isNotEmpty)
    .toList();

/// «pasajes» también es «pasaje»; «panes», «pan».
bool _sameWord(String said, String keyword) =>
    said == keyword || said == '${keyword}s' || said == '${keyword}es';

/// Categoría para lo dictado, de la más segura a la menos:
/// 1. la que usaste antes con ese mismo concepto ([historyId]);
/// 2. el nombre de la categoría es el concepto («alquiler» → «Alquiler»);
/// 3. el concepto contiene el nombre o al revés;
/// 4. el nombre de una categoría aparece en la frase ([transcript]);
/// 5. una palabra de la frase delata una categoría habitual («taxi» →
///    «Transporte»), solo si tienes una categoría con ese nombre.
int? matchDictationCategory(
  String? what,
  List<(int, String)> categories, {
  String? transcript,
  int? historyId,
}) {
  if (categories.isEmpty) return null;
  if (historyId != null && categories.any((c) => c.$1 == historyId)) {
    return historyId;
  }
  final w = QuickEntryParser.plain(what ?? '');
  if (w.isNotEmpty) {
    for (final (id, name) in categories) {
      if (QuickEntryParser.plain(name) == w) return id;
    }
    for (final (id, name) in categories) {
      final n = QuickEntryParser.plain(name);
      if (n.length >= 4 && (w.contains(n) || n.contains(w))) return id;
    }
  }
  final said = {..._words(transcript ?? ''), ..._words(what ?? '')};
  if (said.isEmpty) return null;
  for (final (id, name) in categories) {
    final nameWords = _words(name).where((n) => n.length >= 4).toList();
    if (nameWords.isEmpty) continue;
    if (nameWords.any((n) => said.any((s) => _sameWord(s, n)))) return id;
  }
  for (final (targets, keywords) in _categoryKeywords) {
    if (!keywords.any((k) => said.any((s) => _sameWord(s, k)))) continue;
    for (final (id, name) in categories) {
      if (targets.contains(QuickEntryParser.plain(name))) return id;
    }
  }
  return null;
}

/// «20,00 USD a 11,80», para la nota del movimiento convertido.
String dictationFxDetail(int cents, String currency, int rateE4) =>
    '${Money.format(cents, currency).replaceAll('\u00a0', ' ').trim()} '
    'a ${Money.formatRate(rateE4)}';

/// Lo que se guarda desde la tarjeta, ya en la moneda de la cuenta.
class DictationSave {
  const DictationSave({
    required this.amount,
    this.note,
    this.fxRateE4,
    this.fxKind,
  });
  final int amount;
  final String? note;
  final int? fxRateE4;
  final String? fxKind;
}

/// Revisa la tarjeta. Devuelve el texto del error o lo que se guarda.
/// Si la moneda dicha no es la de la cuenta, convierte con el tipo de cambio
/// escrito y lo anota en la nota («USD 100,00 a 11,80»).
({DictationSave? save, String? error}) prepareDictationSave({
  required String amountText,
  required String currency,
  required String accountCurrency,
  required String rateText,
  required String concept,
  required int savedRateE4,
  required String savedFxKind,
}) {
  if (amountText.trim().isEmpty) return (save: null, error: 'Escribe el monto.');
  int cents;
  try {
    cents = Money.parse(amountText);
  } on FormatException {
    return (save: null, error: 'Revisa el monto.');
  }
  if (cents <= 0) return (save: null, error: 'El monto debe ser mayor a 0.');
  final c = concept.trim();
  if (currency == accountCurrency) {
    return (save: DictationSave(amount: cents, note: c.isEmpty ? null : c), error: null);
  }
  int rate;
  try {
    rate = Money.parseRateE4(rateText);
  } on FormatException {
    rate = 0;
  }
  if (rate <= 0) {
    return (save: null, error: 'Escribe el tipo de cambio para convertir.');
  }
  final converted = Money.convert(cents, currency, accountCurrency, rate);
  final detail = dictationFxDetail(cents, currency, rate);
  return (
    save: DictationSave(
      amount: converted,
      note: c.isEmpty ? detail : '$c · $detail',
      fxRateE4: rate,
      fxKind: rate == savedRateE4 ? savedFxKind : 'manual',
    ),
    error: null,
  );
}

/// Lo que abre «Pasar de una cuenta a otra» ya llenado.
class TransferPrefill {
  const TransferPrefill({
    required this.fromId,
    required this.toId,
    this.amountFrom,
    this.amountTo,
    this.rateE4,
    this.note,
  });
  final int fromId;
  final int toId;
  final int? amountFrom;
  final int? amountTo;

  /// Solo si se dijo el tipo de cambio; si no, se usa el guardado.
  final int? rateE4;
  final String? note;
}

/// «Compré 100 dólares a 11,80»: de una cuenta en bolivianos a una en dólares.
/// Nulo si falta alguna de las dos cuentas o el monto.
TransferPrefill? dollarPurchasePrefill({
  required ParsedEntry entry,
  required List<DictationAccount> accounts,
  required int savedRateE4,
  int? lastUsedId,
}) {
  final usdCents = entry.amountCents;
  if (!entry.dollarPurchase || usdCents == null) return null;
  final usd = accounts.where((a) => a.currency == 'USD').toList();
  final bob = accounts.where((a) => a.currency == 'BOB').toList();
  if (usd.isEmpty || bob.isEmpty) return null;
  final fromId = resolveDictationAccount(
    accounts: bob,
    currency: 'BOB',
    hint: entry.accountHint,
    lastUsedId: lastUsedId,
  )!;
  final rate = entry.rateE4 ?? savedRateE4;
  return TransferPrefill(
    fromId: fromId,
    toId: usd.first.id,
    amountTo: usdCents,
    amountFrom: rate > 0 ? Money.usdToBob(usdCents, rate) : null,
    rateE4: entry.rateE4,
    note: 'Compra de dólares',
  );
}

/// Lo que abre el formulario de préstamo ya llenado.
class LoanPrefill {
  const LoanPrefill({
    required this.direction,
    this.person,
    this.amountCents,
    this.currency = 'BOB',
  });
  final String direction;
  final String? person;
  final int? amountCents;
  final String currency;

  static LoanPrefill? fromEntry(ParsedEntry e) {
    if (e.kind != EntryKind.loanLent && e.kind != EntryKind.loanBorrowed) {
      return null;
    }
    return LoanPrefill(
      direction: e.kind == EntryKind.loanLent ? 'lent' : 'borrowed',
      person: e.person == null ? null : dictationConcept(e.person),
      amountCents: e.amountCents,
      currency: e.currency,
    );
  }
}

/// «fié 25 en doña Rosa»: cargo de fiado a confirmar.
class TabChargePrefill {
  const TabChargePrefill({
    this.storeHint,
    this.amountCents,
    this.currency = 'BOB',
    this.daysAgo = 0,
  });
  final String? storeHint;
  final int? amountCents;
  final String currency;
  final int daysAgo;

  static TabChargePrefill? fromEntry(ParsedEntry e) {
    if (e.kind != EntryKind.tabCharge) return null;
    return TabChargePrefill(
      storeHint: e.person == null ? null : dictationConcept(e.person),
      amountCents: e.amountCents,
      currency: e.currency,
      daysAgo: e.daysAgo,
    );
  }
}

/// «cargué 100 de gasolina»: abre el formulario de carga.
class FuelFillPrefill {
  const FuelFillPrefill({
    this.amountCents,
    this.fuelType = 'gasolina',
  });
  final int? amountCents;

  /// gasolina | diesel | gnv
  final String fuelType;

  static FuelFillPrefill? fromEntry(ParsedEntry e) {
    if (e.kind != EntryKind.fuelFill) return null;
    final ft = e.what;
    return FuelFillPrefill(
      amountCents: e.amountCents,
      fuelType: ft == 'diesel' || ft == 'gnv' ? ft! : 'gasolina',
    );
  }
}

/// Elige el fiado cuyo nombre contiene la pista (sin tildes).
int? matchTabByHint(String? hint, List<(int, String)> tabs) {
  if (hint == null || hint.trim().isEmpty || tabs.isEmpty) return null;
  final h = QuickEntryParser.plain(hint);
  for (final (id, name) in tabs) {
    if (QuickEntryParser.plain(name) == h) return id;
  }
  for (final (id, name) in tabs) {
    final n = QuickEntryParser.plain(name);
    if (n.contains(h) || h.contains(n)) return id;
  }
  return null;
}
