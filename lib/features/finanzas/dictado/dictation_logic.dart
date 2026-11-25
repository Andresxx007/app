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

/// Categoría cuyo nombre coincide con lo dicho («alquiler» → «Alquiler»).
int? matchDictationCategory(String? what, List<(int, String)> categories) {
  final w = QuickEntryParser.plain(what ?? '');
  if (w.isEmpty) return null;
  for (final (id, name) in categories) {
    if (QuickEntryParser.plain(name) == w) return id;
  }
  for (final (id, name) in categories) {
    final n = QuickEntryParser.plain(name);
    if (n.length >= 4 && (w.contains(n) || n.contains(w))) return id;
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
