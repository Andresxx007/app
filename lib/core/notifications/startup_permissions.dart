import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../security/lock_timeout.dart';
import '../security/secure_screen.dart';

/// Al primer uso pide, uno tras otro, los permisos con los diálogos del
/// propio Android. Los que Android no ofrece como diálogo (hora exacta y
/// pantalla completa) abren directo su pantalla del sistema.
class StartupPermissions {
  const StartupPermissions._();

  static const _key = 'startup_permissions_v2';

  static Future<bool> pending() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) != true;
  }

  static Future<void> markDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }

  /// Una sola vez: se marca antes de empezar para no volver a insistir.
  static Future<void> requestOnce() async {
    if (kIsWeb || !await pending()) return;
    await markDone();
    await ExternalActivity.run(() async {
      try {
        await Permission.notification.request();
        await Permission.ignoreBatteryOptimizations.request();
        await Permission.microphone.request();
        if (!await Permission.scheduleExactAlarm.isGranted) {
          await Permission.scheduleExactAlarm.request();
        }
        if (!await AppWindow.canUseFullScreen()) {
          await AppWindow.openFullScreenSettings();
          // Abrir ajustes vuelve al instante; esperamos a que Android pause la app.
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      } catch (e) {
        if (kDebugMode) debugPrint('Permisos al inicio: $e');
      }
    });
  }
}
