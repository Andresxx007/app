import 'package:shared_preferences/shared_preferences.dart';

/// Cuánto tiempo puede estar la app en segundo plano antes de pedir
/// contraseña otra vez. Se elige en Privacidad.
enum LockTimeout {
  immediately(Duration.zero, 'Al instante'),
  oneMinute(Duration(minutes: 1), '1 minuto'),
  fiveMinutes(Duration(minutes: 5), '5 minutos');

  const LockTimeout(this.duration, this.label);

  final Duration duration;
  final String label;

  static const defaultValue = LockTimeout.oneMinute;
  static const prefKey = 'lock_timeout_secs';

  /// Valor en memoria para decidir sin esperar al disco al volver a la app.
  static LockTimeout current = defaultValue;

  static LockTimeout fromSeconds(int? secs) {
    for (final v in values) {
      if (v.duration.inSeconds == secs) return v;
    }
    return defaultValue;
  }

  static Future<LockTimeout> load() async {
    final prefs = await SharedPreferences.getInstance();
    return current = fromSeconds(prefs.getInt(prefKey));
  }

  static Future<void> save(LockTimeout value) async {
    current = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(prefKey, value.duration.inSeconds);
  }

  /// ¿Hay que bloquear tras [away] en segundo plano?
  bool shouldLock(Duration away) =>
      this == LockTimeout.immediately ? true : away >= duration;
}

/// Pantallas del sistema que abre la propia app (elegir archivo o carpeta,
/// compartir). Salir a ellas no cuenta como «salir de la app» para el bloqueo.
class ExternalActivity {
  const ExternalActivity._();

  static int _depth = 0;

  static bool get active => _depth > 0;

  static Future<T> run<T>(Future<T> Function() action) async {
    _depth++;
    try {
      return await action();
    } finally {
      _depth--;
    }
  }
}
