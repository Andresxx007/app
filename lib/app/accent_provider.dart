import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'accent_palette.dart';

/// Acento del modo día. Por defecto: Bitácora (navy).
class DayAccentNotifier extends Notifier<AccentPreset> {
  static const _k = 'app_accent_day';
  static const _legacy = 'app_accent_palette';

  @override
  AccentPreset build() {
    Future.microtask(_hydrate);
    return accentBitacora;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(_k) ?? prefs.getString(_legacy);
      state = accentById(id);
    } catch (_) {}
  }

  Future<void> setPreset(AccentPreset preset) async {
    state = preset;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_k, preset.id);
    } catch (_) {}
  }

  Future<void> reset() => setPreset(accentBitacora);
}

/// Acento del modo noche. Por defecto: Luna (cian suave).
class NightAccentNotifier extends Notifier<AccentPreset> {
  static const _k = 'app_accent_night';
  static const _legacy = 'app_accent_palette';

  @override
  AccentPreset build() {
    Future.microtask(_hydrate);
    return accentLuna;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Si ya eligió noche, úsala; si solo hay legado, Luna (no el mismo del día).
      final id = prefs.getString(_k);
      if (id != null) {
        state = accentById(id);
        return;
      }
      // Primera vez tras la actualización: Luna, salvo que el legado sea otro.
      final legacy = prefs.getString(_legacy);
      if (legacy != null && legacy != accentBitacora.id) {
        state = accentById(legacy);
      } else {
        state = accentLuna;
      }
    } catch (_) {}
  }

  Future<void> setPreset(AccentPreset preset) async {
    state = preset;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_k, preset.id);
    } catch (_) {}
  }

  Future<void> reset() => setPreset(accentLuna);
}

final dayAccentProvider =
    NotifierProvider<DayAccentNotifier, AccentPreset>(DayAccentNotifier.new);

final nightAccentProvider =
    NotifierProvider<NightAccentNotifier, AccentPreset>(NightAccentNotifier.new);

/// Compat: acento del brillo actual (pantallas que solo necesitan uno).
final accentProvider = Provider<AccentPreset>((ref) {
  // Sin BuildContext: se resuelve en app.dart con day/night explícitos.
  return ref.watch(dayAccentProvider);
});
