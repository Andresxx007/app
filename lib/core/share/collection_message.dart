import 'package:intl/intl.dart';

import '../money/money.dart';

/// «Bs 3.150,00» o «USD 50,00» (el símbolo va antes, como en los textos de la
/// sección 6). Sin espacios duros, para que se vea igual en cualquier aplicación
/// de mensajes.
String plainMoney(int cents, String currency) {
  final sign = cents < 0 ? '-' : '';
  final number = Money.formatDecimal(cents.abs() / 100)
      .replaceAll('\u00a0', ' ')
      .trim();
  return '$sign${currency == 'USD' ? 'USD' : 'Bs'} $number';
}

String longDate(DateTime date) =>
    DateFormat("d 'de' MMMM 'de' y", 'es_BO').format(date.toLocal());

/// Texto de cobro (sección 6 del spec). El usuario lo puede editar antes de
/// compartirlo; la app nunca lo envía sola.
///
/// [date] es la fecha en que se prestó el dinero.
String collectionMessage({
  required String person,
  required int cents,
  required String currency,
  required DateTime date,
}) {
  final name = person.trim();
  return 'Hola $name, te escribo para recordarte los '
      '${plainMoney(cents, currency)} que quedaron pendientes del '
      '${longDate(date)}. ¿Cuándo puedes hacerme la transferencia? Gracias.';
}
