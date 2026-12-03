import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Guarda el código de invitación de cada grupo en el Keystore (nunca en Drift).
class GroupInviteStore {
  GroupInviteStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static String _key(String groupUuid) => 'group_invite_v1_$groupUuid';

  Future<void> save(String groupUuid, String inviteCode) async {
    final normalized = inviteCode.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    await _storage.write(key: _key(groupUuid), value: normalized);
  }

  Future<String?> read(String groupUuid) => _storage.read(key: _key(groupUuid));

  Future<void> delete(String groupUuid) => _storage.delete(key: _key(groupUuid));
}
