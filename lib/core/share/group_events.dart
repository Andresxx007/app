import 'dart:convert';
import 'dart:math';

/// Tipos de evento del grupo compartido (2.0). Solo se agregan; nunca se
/// sobrescribe un evento anterior.
abstract final class GroupEventKind {
  static const addExpense = 'add_expense';
  static const editExpense = 'edit_expense';
  static const deleteExpense = 'delete_expense';
  static const settle = 'settle';
  static const memberJoin = 'member_join';

  static const all = {
    addExpense,
    editExpense,
    deleteExpense,
    settle,
    memberJoin,
  };
}

/// Un evento ya normalizado (listo para guardar o empaquetar).
class GroupEvent {
  const GroupEvent({
    required this.eventUuid,
    required this.authorUuid,
    required this.kind,
    required this.payload,
    required this.occurredAt,
  });

  final String eventUuid;
  final String authorUuid;
  final String kind;
  final Map<String, Object?> payload;
  final DateTime occurredAt;

  Map<String, Object?> toJson() => {
        'eventUuid': eventUuid,
        'authorUuid': authorUuid,
        'kind': kind,
        'payload': payload,
        'occurredAt': occurredAt.toUtc().toIso8601String(),
      };

  static GroupEvent fromJson(Map<String, Object?> json) {
    final kind = json['kind'] as String? ?? '';
    if (!GroupEventKind.all.contains(kind)) {
      throw FormatException('Tipo de evento desconocido: $kind');
    }
    final payloadRaw = json['payload'];
    final payload = payloadRaw is Map
        ? payloadRaw.map((k, v) => MapEntry(k.toString(), v))
        : <String, Object?>{};
    final when = DateTime.tryParse(json['occurredAt'] as String? ?? '');
    if (when == null) {
      throw const FormatException('Falta la fecha del evento');
    }
    final uuid = (json['eventUuid'] as String?)?.trim() ?? '';
    final author = (json['authorUuid'] as String?)?.trim() ?? '';
    if (uuid.isEmpty || author.isEmpty) {
      throw const FormatException('Evento incompleto');
    }
    return GroupEvent(
      eventUuid: uuid,
      authorUuid: author,
      kind: kind,
      payload: payload,
      occurredAt: when.toUtc(),
    );
  }

  String encodePayload() => jsonEncode(payload);
}

/// Genera un UUID v4 en minúsculas (sin dependencias nuevas).
String newGroupUuid([Random? random]) {
  final r = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String h(int b) => b.toRadixString(16).padLeft(2, '0');
  final s = bytes.map(h).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-'
      '${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

/// Código de invitación del grupo: 16 caracteres del mismo alfabeto que el
/// código de recuperación (fácil de dictar). La clave del paquete se deriva
/// de este código; en el Keystore se guarda aparte.
String newInviteCode([Random? random]) {
  const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = random ?? Random.secure();
  return List.generate(16, (_) => alphabet[r.nextInt(alphabet.length)]).join();
}

String inviteHint(String code) {
  final t = code.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  if (t.length < 4) return t;
  return t.substring(t.length - 4);
}

/// Gasto publicado al grupo (payload de add/edit).
class GroupExpensePayload {
  const GroupExpensePayload({
    required this.expenseUuid,
    required this.payerUuid,
    required this.amountCents,
    required this.currency,
    required this.note,
    required this.participantUuids,
  });

  final String expenseUuid;
  final String payerUuid;
  final int amountCents;
  final String currency;
  final String note;

  /// Quiénes parten el gasto (incluye al pagador si también consume).
  final List<String> participantUuids;

  Map<String, Object?> toJson() => {
        'expenseUuid': expenseUuid,
        'payerUuid': payerUuid,
        'amountCents': amountCents,
        'currency': currency,
        'note': note,
        'participants': participantUuids,
      };

  static GroupExpensePayload fromJson(Map<String, Object?> json) {
    final cents = json['amountCents'];
    final amount = cents is int ? cents : int.tryParse('$cents') ?? 0;
    if (amount <= 0) {
      throw const FormatException('El monto debe ser mayor a 0');
    }
    final currency = (json['currency'] as String?)?.toUpperCase() ?? 'BOB';
    if (currency != 'BOB' && currency != 'USD') {
      throw FormatException('Moneda no soportada: $currency');
    }
    final parts = (json['participants'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    if (parts.isEmpty) {
      throw const FormatException('El gasto necesita participantes');
    }
    final expense = (json['expenseUuid'] as String?)?.trim() ?? '';
    final payer = (json['payerUuid'] as String?)?.trim() ?? '';
    if (expense.isEmpty || payer.isEmpty) {
      throw const FormatException('Gasto incompleto');
    }
    return GroupExpensePayload(
      expenseUuid: expense,
      payerUuid: payer,
      amountCents: amount,
      currency: currency,
      note: (json['note'] as String?)?.trim() ?? '',
      participantUuids: parts,
    );
  }
}

/// Liquidación: A le pagó a B (reduce la deuda).
class GroupSettlePayload {
  const GroupSettlePayload({
    required this.fromUuid,
    required this.toUuid,
    required this.amountCents,
    required this.currency,
  });

  final String fromUuid;
  final String toUuid;
  final int amountCents;
  final String currency;

  Map<String, Object?> toJson() => {
        'fromUuid': fromUuid,
        'toUuid': toUuid,
        'amountCents': amountCents,
        'currency': currency,
      };

  static GroupSettlePayload fromJson(Map<String, Object?> json) {
    final cents = json['amountCents'];
    final amount = cents is int ? cents : int.tryParse('$cents') ?? 0;
    if (amount <= 0) {
      throw const FormatException('El monto debe ser mayor a 0');
    }
    return GroupSettlePayload(
      fromUuid: (json['fromUuid'] as String?)?.trim() ?? '',
      toUuid: (json['toUuid'] as String?)?.trim() ?? '',
      amountCents: amount,
      currency: ((json['currency'] as String?) ?? 'BOB').toUpperCase(),
    );
  }
}
