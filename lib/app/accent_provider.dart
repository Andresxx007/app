import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'accent_palette.dart';

class AccentNotifier extends Notifier<AccentPreset> {
  static const _k = 'app_accent_palette';

  @override
  AccentPreset build() {
    Future.microtask(_hydrate);
    return accentBitacora;
  }

  Future<void> _hydrate() async {
    final prefs = await SharedPreferences.getInstance();
    state = accentById(prefs.getString(_k));
  }

  Future<void> setPreset(AccentPreset preset) async {
    state = preset;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_k, preset.id);
  }
}

final accentProvider =
    NotifierProvider<AccentNotifier, AccentPreset>(AccentNotifier.new);
