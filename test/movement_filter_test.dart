import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/finanzas/movement_filters.dart';
import 'package:flutter_test/flutter_test.dart';

Transaction _tx({String? note, int amount = 5000, String kind = 'expense'}) {
  return Transaction(
    id: 1,
    accountId: 1,
    kind: kind,
    amount: amount,
    date: DateTime(2026, 11, 22, 19, 35),
    note: note,
  );
}

void main() {
  test('busca por nombre del gasto', () {
    final tx = _tx(note: 'Supermercado');
    expect(
      movementMatches(tx: tx, query: 'super', currency: 'BOB'),
      isTrue,
    );
    expect(
      movementMatches(tx: tx, query: 'alquiler', currency: 'BOB'),
      isFalse,
    );
  });

  test('50 no trae 150 ni mete el 50 de adentro de otro monto', () {
    expect(amountQueryHits(5000, 'BOB', '50'), isTrue);
    expect(amountQueryHits(15000, 'BOB', '50'), isFalse);
    expect(amountQueryHits(5000, 'BOB', '50,00'), isTrue);
  });

  test('filtro de fechas incluye el día elegido', () {
    final tx = _tx();
    expect(
      movementMatches(
        tx: tx,
        query: '',
        currency: 'BOB',
        from: DateTime(2026, 11, 22),
        to: DateTime(2026, 11, 22),
      ),
      isTrue,
    );
    expect(
      movementMatches(
        tx: tx,
        query: '',
        currency: 'BOB',
        from: DateTime(2026, 11, 23),
      ),
      isFalse,
    );
  });
}
