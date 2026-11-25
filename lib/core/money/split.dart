import '../share/collection_message.dart';

/// Reparto de una cuenta entre varias personas. Todo en centavos enteros.
///
/// Regla acordada: «mi parte» siempre está incluida y va primero; el centavo
/// que sobra del reparto igual se entrega al primero de la lista (yo), y si
/// sobran varios, uno a cada uno desde el primero. Así 100 entre 3 da
/// 33,34 / 33,33 / 33,33 y la suma siempre es el total.
List<int> splitEqual(int totalCents, int people) {
  if (people < 1) throw ArgumentError.value(people, 'people', 'Al menos 1');
  if (totalCents < 0) throw ArgumentError.value(totalCents, 'totalCents');
  final base = totalCents ~/ people;
  final extra = totalCents % people;
  return [for (var i = 0; i < people; i++) base + (i < extra ? 1 : 0)];
}

/// Texto del error si el reparto por montos no es válido; `null` si lo es.
/// [parts] va en el mismo orden que la lista (la primera es mi parte).
String? validateSplit({required int totalCents, required List<int> parts}) {
  if (parts.length < 2) return 'Agrega al menos a una persona.';
  if (parts.any((p) => p < 0)) return 'Ningún monto puede ser negativo.';
  if (parts.first <= 0) return 'Tu parte debe ser mayor que cero.';
  final sum = parts.fold<int>(0, (s, p) => s + p);
  if (sum != totalCents) {
    final diff = totalCents - sum;
    return diff > 0
        ? 'Faltan ${_cents(diff)} para llegar al total.'
        : 'Te pasas por ${_cents(-diff)} del total.';
  }
  return null;
}

String _cents(int cents) {
  final whole = cents ~/ 100;
  final frac = (cents % 100).toString().padLeft(2, '0');
  return '$whole,$frac';
}

/// Una persona del reparto. La primera siempre es quien registra el gasto.
class SplitShare {
  const SplitShare({required this.name, required this.cents, this.isMe = false});

  final String name;
  final int cents;
  final bool isMe;
}

/// Reparto ya validado, listo para guardar.
class SplitPlan {
  SplitPlan({required this.totalCents, required this.currency, required this.shares}) {
    final problem = validateSplit(
      totalCents: totalCents,
      parts: [for (final s in shares) s.cents],
    );
    if (problem != null) throw ArgumentError(problem);
    if (!shares.first.isMe) {
      throw ArgumentError('La primera parte es la mía.');
    }
  }

  final int totalCents;
  final String currency;
  final List<SplitShare> shares;

  SplitShare get mine => shares.first;

  /// Los demás (con monto mayor que cero: quien queda en cero no debe nada).
  List<SplitShare> get owing => [
    for (final s in shares.skip(1))
      if (s.cents > 0) s,
  ];
}

/// Texto del detalle que se comparte por el menú de compartir. El usuario lo
/// puede editar antes de enviarlo.
String splitMessage({
  required String concept,
  required SplitPlan plan,
}) {
  final what = concept.trim().isEmpty ? 'la cuenta' : '«${concept.trim()}»';
  final b = StringBuffer()
    ..writeln(
      'Dividimos $what (${plainMoney(plan.totalCents, plan.currency)}) '
      'entre ${plan.shares.length}:',
    );
  for (final s in plan.shares) {
    b.writeln(
      '• ${s.isMe ? 'Yo' : s.name}: ${plainMoney(s.cents, plan.currency)}',
    );
  }
  final owing = plan.owing;
  if (owing.isNotEmpty) {
    final names = owing.map((s) => s.name).toList();
    final who = names.length == 1
        ? names.first
        : '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';
    b.write('$who, ¿me pueden transferir lo suyo? Gracias.');
  }
  return b.toString().trimRight();
}
