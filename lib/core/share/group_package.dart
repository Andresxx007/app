import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'group_events.dart';
import 'group_file_cipher.dart';

/// Formato del paquete intercambiable (2.0).
///
/// Bytes en claro (antes de cifrar con la clave del grupo):
/// ```
/// BITACORA_GROUP_V1\n
/// <json>
/// ```
///
/// Archivo compartido (.btg), cifrado AES-GCM con la clave del código:
/// ```
/// BITACORA_GROUP_AES1\n
/// <blob AES-256-GCM>
/// ```
///
/// El JSON trae: groupUuid, fromMemberUuid, exportedAt, events[].
/// Integridad: HMAC-SHA256 (`mac`) + GCM. Se aceptan paquetes viejos en claro.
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
  static const aesMagic = 'BITACORA_GROUP_AES1';

  /// Deriva 32 bytes de clave a partir del código de invitación (SHA-256).
  /// No es un KDF lento a propósito: el código es corto y se pasa en persona;
  /// con esa clave se cifra el .btg (AES-GCM nativo) para el intercambio.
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

  /// Serializa, firma y cifra para compartir por archivo.
  Future<Uint8List> encodeFile(
    String inviteCode, {
    GroupFileCipher cipher = const NativeGroupFileCipher(),
  }) async {
    final plain = encodePlain(inviteCode);
    final blob = await cipher.encrypt(keyFromInvite(inviteCode), plain);
    return Uint8List.fromList([
      ...utf8.encode('$aesMagic\n'),
      ...blob,
    ]);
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

  /// Abre un .btg cifrado (o un paquete viejo en claro).
  static Future<GroupPackage> decodeFile(
    Uint8List bytes,
    String inviteCode, {
    GroupFileCipher cipher = const NativeGroupFileCipher(),
  }) async {
    final aesPrefix = utf8.encode('$aesMagic\n');
    final isAes = bytes.length > aesPrefix.length &&
        _startsWith(bytes, aesPrefix);
    if (!isAes) {
      return decodePlain(bytes, inviteCode);
    }
    final blob = Uint8List.sublistView(bytes, aesPrefix.length);
    try {
      final plain = await cipher.decrypt(keyFromInvite(inviteCode), blob);
      return decodePlain(plain, inviteCode);
    } on GroupFileException catch (e) {
      throw FormatException(e.message);
    }
  }

  static bool _startsWith(Uint8List bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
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
