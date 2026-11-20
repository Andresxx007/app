import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Bloquea capturas y oculta la vista previa en apps recientes (Android).
class SecureScreen {
  SecureScreen._();

  static const _channel = MethodChannel('bo.jose.bitacora/secure_screen');
  static const _prefsKey = 'flag_secure_enabled';

  static Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefsKey) ?? true;
  }

  static Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, enabled);
    await apply(enabled);
  }

  static Future<void> applyFromPrefs() async {
    await apply(await isEnabled());
  }

  static Future<void> apply(bool enabled) async {
    if (kIsWeb) return;
    try {
      await _channel.invokeMethod(enabled ? 'enable' : 'disable');
    } catch (e) {
      debugPrint('SecureScreen: $e');
    }
  }
}
