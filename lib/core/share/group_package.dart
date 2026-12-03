import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'group_events.dart';

/// Formato del paquete intercambiable (2.0).
///
/// Bytes en claro (antes de cifrar con la clave del grupo):
/// ```
/// BITACORA_GROUP_V1\n
/// <json>
/// ```
///
/// El JSON trae: groupUuid, fromMemberUuid, exportedAt, events[].
/// La integridad se comprueba con HMAC-SHA256 del JSON (campo `mac`), usando
/// la clave derivada del código de invitación. El cifrado AES del archivo lo
/// hace el canal nativo (igual que los recibos); aquí solo va el payload.
class GroupPackage {
  const GroupPackage({
    required this.groupUuid,
    required this.fromMemberUuid,
    required this.exportedAt,
    required this.events,
  });

  final String groupUuid;
  final String fromMemberUuid;
  final DateTime exportedAt;
  final List<GroupEvent> events;

  static const magic = 'BITACORA_GROUP_V1';

  /// Deriva 32 bytes de clave a partir del código de invitación (SHA-256).
  /// No es un KDF lento a propósito: el código es corto y se pasa en persona;
  /// el archivo además va cifrado en el teléfono con AES del Keystore local
  /// al guardarlo. Para el intercambio, la clave es el código.
  static Uint8List keyFromInvite(String inviteCode) {
    final normalized = inviteCode.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final digest = sha256.convert(utf8.encode('bitacora-group-v1|$normalized'));
    return Uint8List.fromList(digest.bytes);
  }

  Map<String, Object?> toJson() => {
        'groupUuid': groupUuid,
        'fromMemberUuid': fromMemberUuid,
        'exportedAt': exportedAt.toUtc().toIso8601String(),
        'events': events.map((e) => e.toJson()).toList(),
      };

  /// Serializa con MAC. [inviteCode] debe ser el del grupo.
  Uint8List encodePlain(String inviteCode) {
    final body = Map<String, Object?>.from(toJson());
    final mac = _mac(inviteCode, body);
    body['mac'] = mac;
    final json = jsonEncode(body);
    return Uint8List.fromList(utf8.encode('$magic\n$json'));
  }

  static GroupPackage decodePlain(Uint8List bytes, String inviteCode) {
    final text = utf8.decode(bytes);
    if (!text.startsWith('$magic\n')) {
      throw const FormatException('Este archivo no es un paquete de Bitácora');
    }
    final jsonText = text.substring(magic.length + 1);
    final raw = jsonDecode(jsonText);
    if (raw is! Map) {
      throw const FormatException('Paquete dañado');
    }
    final map = raw.map((k, v) => MapEntry(k.toString(), v));
    final claimed = map.remove('mac') as String?;
    if (claimed == null || claimed != _mac(inviteCode, map)) {
      throw const FormatException(
        'El código no abre este paquete o el archivo está alterado',
      );
    }
    final groupUuid = (map['groupUuid'] as String?)?.trim() ?? '';
    final from = (map['fromMemberUuid'] as String?)?.trim() ?? '';
    final when = DateTime.tryParse(map['exportedAt'] as String? ?? '');
    if (groupUuid.isEmpty || from.isEmpty || when == null) {
      throw const FormatException('Paquete incompleto');
    }
    final eventsRaw = map['events'];
    if (eventsRaw is! List) {
      throw const FormatException('Paquete sin eventos');
    }
    final events = <GroupEvent>[];
    for (final item in eventsRaw) {
      if (item is! Map) continue;
      events.add(GroupEvent.fromJson(
        item.map((k, v) => MapEntry(k.toString(), v)),
      ));
    }
    return GroupPackage(
      groupUuid: groupUuid,
      fromMemberUuid: from,
      exportedAt: when.toUtc(),
      events: events,
    );
  }

  static String _mac(String inviteCode, Map<String, Object?> body) {
    final key = keyFromInvite(inviteCode);
    final payload = utf8.encode(jsonEncode(_sorted(body)));
    final hmac = Hmac(sha256, key);
    return hmac.convert(payload).toString();
  }

  /// Orden estable de claves para que el MAC no dependa del orden del mapa.
  static Object? _sorted(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return {
        for (final k in keys) k: _sorted(value[k]),
      };
    }
    if (value is List) {
      return [for (final v in value) _sorted(v)];
    }
    return value;
  }
}
