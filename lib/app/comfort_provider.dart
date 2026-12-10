import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lectura más cómoda en el teléfono (escala de texto).
enum ComfortSize {
  normal(1.0, 'Normal'),
  cozy(1.12, 'Cómodo'),
  large(1.22, 'Grande');

  const ComfortSize(this.scale, this.label);
  final double scale;
  final String label;
}

class ComfortNotifier extends Notifier<ComfortSize> {
  static const _k = 'app_comfort_size';

  @override
  ComfortSize build() {
    Future.microtask(_hydrate);
    return ComfortSize.normal;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(milliseconds: 200));
      final raw = prefs.getString(_k);
      state = ComfortSize.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => ComfortSize.normal,
      );
    } catch (_) {
      // Sin prefs (pruebas): queda Normal.
    }
  }

  Future<void> setSize(ComfortSize size) async {
    state = size;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_k, size.name);
  }
}

final comfortProvider =
    NotifierProvider<ComfortNotifier, ComfortSize>(ComfortNotifier.new);
