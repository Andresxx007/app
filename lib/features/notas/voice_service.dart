import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Texto en español para un código de error del reconocimiento de voz.
/// Nunca se muestra el código ni el texto crudo del sistema.
String voiceErrorMessage(String? code) {
  final c = (code ?? '').toLowerCase();
  if (c.contains('no_match') || c.contains('speech_timeout')) {
    return 'No te escuché. Habla cerca del teléfono e inténtalo de nuevo.';
  }
  if (c.contains('permission')) return 'Necesitas permiso de micrófono';
  if (c.contains('language')) {
    return 'El dictado en español no está disponible en este teléfono.';
  }
  if (c.contains('network')) {
    return 'El dictado necesita el idioma español instalado en el teléfono. '
        'Revisa los ajustes de voz de Android.';
  }
  if (c.contains('busy')) {
    return 'El reconocimiento de voz está ocupado. Espera un momento.';
  }
  if (c.contains('audio')) return 'No se pudo usar el micrófono.';
  return 'No se pudo usar el dictado de voz.';
}

/// Dictado continuo → texto. No guarda audio.
class VoiceService {
  VoiceService();

  final SpeechToText _stt = SpeechToText();
  String _base = '';
  String _session = '';
  bool _wantListening = false;
  bool _ready = false;
  String? _localeId;
  String? _sessionLocale;
  bool _once = false;
  String? lastError;
  double soundLevel = 0;
  String status = 'idle';

  void Function(String text)? _onText;
  void Function(double level)? _onLevel;
  void Function(String status)? _onStatus;

  bool get isListening => _wantListening;
  bool get engineListening => _stt.isListening;
  bool get isAvailable => _ready;
  String get currentText => '$_base $_session'.trim();

  Future<bool> ensureReady() async {
    lastError = null;
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      lastError = 'Necesitas permiso de micrófono';
      return false;
    }

    if (_ready) return true;

    _ready = await _stt.initialize(
      onError: (e) {
        lastError = voiceErrorMessage(e.errorMsg);
        status = 'error';
        _onStatus?.call(status);
      },
      onStatus: (s) {
        status = s;
        if (_once && (s == 'done' || s == 'notListening') && !_stt.isListening) {
          _wantListening = false;
        }
        _onStatus?.call(s);
        if (_wantListening &&
            (s == 'done' || s == 'notListening') &&
            !_stt.isListening) {
          Future<void>.delayed(const Duration(milliseconds: 280), () {
            if (_wantListening && !_stt.isListening) {
              _listen();
            }
          });
        }
      },
      options: [SpeechToText.androidNoBluetooth],
    );
    if (!_ready) {
      lastError ??= 'Reconocimiento de voz no disponible en este teléfono';
      return false;
    }

    _localeId = await _pickLocale();
    return true;
  }

  Future<String?> _pickLocale() async {
    final locales = await _stt.locales();
    const preferred = ['es_BO', 'es_ES', 'es_MX', 'es_US', 'es_AR', 'es'];
    for (final id in preferred) {
      for (final l in locales) {
        if (l.localeId == id ||
            l.localeId.toLowerCase().startsWith(id.toLowerCase())) {
          return l.localeId;
        }
      }
    }
    for (final l in locales) {
      if (l.localeId.toLowerCase().startsWith('es')) return l.localeId;
    }
    return locales.isEmpty ? null : locales.first.localeId;
  }

  /// Ids de los idiomas de reconocimiento instalados en el teléfono.
  Future<List<String>> localeIds() async {
    if (!_ready) return const [];
    final locales = await _stt.locales();
    return [for (final l in locales) l.localeId];
  }

  /// [seed] = texto ya escrito que se conserva al dictar encima.
  /// [once]: una sola frase; se detiene sola al callar (dictado de dinero).
  Future<void> start({
    String seed = '',
    required void Function(String text) onText,
    void Function(double level)? onLevel,
    void Function(String status)? onStatus,
    String? localeId,
    bool once = false,
  }) async {
    final ok = await ensureReady();
    if (!ok) return;

    _sessionLocale = localeId ?? _localeId;
    _once = once;
    _onText = onText;
    _onLevel = onLevel;
    _onStatus = onStatus;
    _wantListening = true;
    _base = seed.trim();
    _session = '';
    soundLevel = 0;
    status = 'listening';
    _onStatus?.call(status);
    _onText?.call(currentText);
    await _listen();
  }

  Future<void> _listen() async {
    if (!_wantListening) return;
    try {
      await _stt.listen(
        onResult: (r) {
          _session = r.recognizedWords.trim();
          if (r.finalResult && _session.isNotEmpty) {
            _base = currentText;
            _session = '';
          }
          _onText?.call(currentText);
        },
        onSoundLevelChange: (level) {
          // Android suele dar dB negativos; normalizamos ~[-50, 0] → [0, 1]
          final norm = ((level + 50) / 50).clamp(0.0, 1.0);
          soundLevel = norm;
          _onLevel?.call(norm);
        },
        listenOptions: SpeechListenOptions(
          localeId: _sessionLocale,
          listenFor: _once ? const Duration(seconds: 30) : const Duration(minutes: 30),
          pauseFor: Duration(seconds: _once ? 3 : 8),
          partialResults: true,
          cancelOnError: _once,
          listenMode: _once ? ListenMode.confirmation : ListenMode.dictation,
        ),
      );
    } catch (e) {
      lastError = voiceErrorMessage(null);
      status = 'error';
      _onStatus?.call(status);
    }
  }

  Future<String> stop() async {
    _wantListening = false;
    await _stt.stop();
    soundLevel = 0;
    status = 'stopped';
    _onStatus?.call(status);
    _onLevel?.call(0);
    final text = currentText;
    _onText?.call(text);
    return text;
  }

  Future<void> cancel() async {
    _wantListening = false;
    await _stt.cancel();
    soundLevel = 0;
    status = 'idle';
    _onStatus?.call(status);
  }
}
