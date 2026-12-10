import '../../core/db/database.dart';
import '../../core/money/money.dart';

/// Filtro compartido: nombre, monto y rango de fechas.
bool movementMatches({
  required Transaction tx,
  required String query,
  required String currency,
  DateTime? from,
  DateTime? to,
  String? kindFilter,
  int? accountId,
  int? categoryId,
}) {
  if (accountId != null && tx.accountId != accountId) return false;
  if (categoryId != null && tx.categoryId != categoryId) return false;
  if (kindFilter != null) {
    if (kindFilter == 'transfer') {
      if (tx.kind != 'transfer_in' && tx.kind != 'transfer_out') return false;
    } else if (kindFilter == 'loan') {
      if (tx.kind != 'loan_in' && tx.kind != 'loan_out') return false;
    } else if (tx.kind != kindFilter) {
      return false;
    }
  }
  final local = tx.date.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  if (from != null && day.isBefore(DateTime(from.year, from.month, from.day))) {
    return false;
  }
  if (to != null && day.isAfter(DateTime(to.year, to.month, to.day))) {
    return false;
  }
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final note = (tx.note ?? '').toLowerCase();
  final label = movementKindLabel(tx.kind).toLowerCase();
  if (note.contains(q) || label.contains(q)) return true;
  return amountQueryHits(tx.amount, currency, query);
}

/// «50» coincide con 50,00 y 500,00, no con 150,00 ni con 1.500 por el «50» de adentro.
bool amountQueryHits(int cents, String currency, String query) {
  final q = query
      .trim()
      .toLowerCase()
      .replaceAll('bs', '')
      .replaceAll('usd', '')
      .replaceAll('\$', '')
      .replaceAll(' ', '');
  if (q.isEmpty) return false;
  try {
    if (Money.parse(query) == cents) return true;
  } catch (_) {}
  final formatted = Money.format(cents, currency)
      .toLowerCase()
      .replaceAll('bs', '')
      .replaceAll('usd', '')
      .replaceAll('\$', '')
      .replaceAll(' ', '');
  if (formatted == q || formatted.startsWith(q)) return true;
  if (q.contains(',') || q.contains('.')) return false;
  final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return false;
  final whole = (cents.abs() ~/ 100).toString();
  return whole == digits || whole.startsWith(digits);
}

String movementKindLabel(String kind) => switch (kind) {
      'income' => 'Ingreso',
      'expense' => 'Gasto',
      'transfer_in' => 'Transferencia entrante',
      'transfer_out' => 'Transferencia saliente',
      'loan_in' => 'Préstamo recibido',
      'loan_out' => 'Préstamo entregado',
      'invest_in' => 'Venta de inversión',
      'invest_out' => 'Inversión',
      'tab_charge' => 'Fiado',
      'tab_pay' => 'Pago de fiado',
      _ => kind,
    };

bool movementIsYield(Transaction tx) => tx.fxKind == 'yield';
