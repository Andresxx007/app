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
      if (kDebugMode) debugPrint('SecureScreen: $e');
    }
  }
}

/// Control de la ventana de la app sobre la pantalla de bloqueo (Android).
class AppWindow {
  AppWindow._();

  static const _channel = MethodChannel('bo.jose.bitacora/secure_screen');

  /// Manda la app al fondo sin cerrarla. `false` si no se pudo.
  static Future<bool> moveToBack() async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>('moveToBack') ?? false;
    } catch (e) {
      if (kDebugMode) debugPrint('AppWindow: $e');
      return false;
    }
  }

  /// Android 14+: ¿puede la alarma abrirse a pantalla completa?
  static Future<bool> canUseFullScreen() async {
    if (kIsWeb) return true;
    try {
      return await _channel.invokeMethod<bool>('canUseFullScreen') ?? true;
    } catch (e) {
      if (kDebugMode) debugPrint('AppWindow: $e');
      return true;
    }
  }

  /// Abre el ajuste del sistema para la pantalla completa (o los de la app).
  static Future<bool> openFullScreenSettings() async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>('openFullScreenSettings') ??
          false;
    } catch (e) {
      if (kDebugMode) debugPrint('AppWindow: $e');
      return false;
    }
  }

  /// ¿El teléfono está con su bloqueo puesto?
  static Future<bool> isDeviceLocked() async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>('isDeviceLocked') ?? false;
    } catch (e) {
      if (kDebugMode) debugPrint('AppWindow: $e');
      return false;
    }
  }
}
