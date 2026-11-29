/// Texto de pantalla cuando una lista o ficha no se pudo leer.
const loadErrorText = 'No se pudo cargar. Inténtalo de nuevo.';

/// Mensaje amable para mostrar al usuario cuando algo falla (AGENTS.md, regla
/// 12): nunca el `$e` crudo, que puede revelar rutas o nombres internos.
///
/// Solo deja pasar el texto de nuestras propias excepciones (frases en español
/// escritas a propósito, como «Ya existe una categoría con ese nombre»). Todo
/// lo demás (errores de base de datos, de plataforma, mensajes en inglés o con
/// rutas) se cambia por [fallback].
String friendlyError(
  Object error, {
  String fallback = 'No se pudo completar. Inténtalo de nuevo.',
}) {
  Object? raw;
  try {
    raw = (error as dynamic).message;
  } catch (_) {
    raw = null;
  }
  if (raw is! String) return fallback;
  final msg = raw.trim();
  return _isAuthoredMessage(msg) ? msg : fallback;
}

/// Señales de un mensaje del sistema o de una librería (en inglés).
final _englishMarkers = RegExp(
  r'unexpected|invalid|failed|cannot|null|bad state|expected|not found|'
  r'no such|type |illegal|unsupported|timed out|denied|exception',
  caseSensitive: false,
);

/// Una frase propia: empieza con mayúscula (o ¿ ¡), es corta y no trae rutas ni
/// nombres de clases.
bool _isAuthoredMessage(String m) {
  if (m.isEmpty || m.length > 160) return false;
  if (!RegExp(r'^[A-ZÁÉÍÓÚÑ¿¡]').hasMatch(m)) return false;
  if (m.contains('/') || m.contains(r'\')) return false;
  if (_englishMarkers.hasMatch(m)) return false;
  if (m.contains('Instance of') || m.contains('DriftRemote')) return false;
  return true;
}
