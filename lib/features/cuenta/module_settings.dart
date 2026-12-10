import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Módulos opcionales (Ajustes → Módulos). Por defecto todo está visible.
class ModuleSettings {
  ModuleSettings._();

  static const libretaKey = 'module_libreta_enabled';
  static const garajeKey = 'module_garaje_enabled';

  static Future<SharedPreferences?> _prefs() async {
    try {
      // Sin mock de prefs (algunas pruebas) getInstance puede colgarse.
      return await SharedPreferences.getInstance()
          .timeout(const Duration(milliseconds: 200));
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isLibretaEnabled() async {
    final p = await _prefs();
    return p?.getBool(libretaKey) ?? true;
  }

  static Future<void> setLibretaEnabled(bool enabled) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(libretaKey, enabled);
  }

  static Future<bool> isGarajeEnabled() async {
    final p = await _prefs();
    return p?.getBool(garajeKey) ?? true;
  }

  static Future<void> setGarajeEnabled(bool enabled) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(garajeKey, enabled);
  }
}

final libretaModuleEnabledProvider =
    FutureProvider.autoDispose<bool>((ref) async {
  return ModuleSettings.isLibretaEnabled();
});

final garajeModuleEnabledProvider =
    FutureProvider.autoDispose<bool>((ref) async {
  return ModuleSettings.isGarajeEnabled();
});
