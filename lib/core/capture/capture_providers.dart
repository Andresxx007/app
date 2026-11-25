import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'capture_channel.dart';

final captureChannelProvider =
    Provider<CaptureChannel>((ref) => MethodCaptureChannel());

/// Cuánto dura el modo diagnóstico antes de apagarse solo.
const diagnosticDuration = Duration(minutes: 30);

/// Modo diagnóstico: el estado es la hora en que se apaga (nulo = apagado).
/// Los textos viven solo en la memoria del lado nativo; aquí no se guarda nada.
class DiagnosticController extends Notifier<DateTime?> {
  Timer? _timer;

  @override
  DateTime? build() {
    ref.onDispose(() => _timer?.cancel());
    return null;
  }

  Future<void> start() async {
    await ref.read(captureChannelProvider).diagnosticStart();
    _arm(DateTime.now().add(diagnosticDuration));
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    state = null;
    await ref.read(captureChannelProvider).diagnosticStop();
  }

  /// Si el lado nativo sigue en diagnóstico (p. ej. tras reabrir la pantalla),
  /// se alinea con él; si ya se apagó allá, se apaga aquí.
  void syncWith({required bool on, required int secondsLeft}) {
    if (on && secondsLeft > 0) {
      final end = DateTime.now().add(Duration(seconds: secondsLeft));
      if (state == null || (state!.difference(end).abs().inSeconds > 5)) {
        _arm(end);
      }
    } else if (state != null) {
      _timer?.cancel();
      _timer = null;
      state = null;
    }
  }

  void _arm(DateTime end) {
    _timer?.cancel();
    state = end;
    final left = end.difference(DateTime.now());
    _timer = Timer(left.isNegative ? Duration.zero : left, stop);
  }
}

final diagnosticProvider =
    NotifierProvider<DiagnosticController, DateTime?>(DiagnosticController.new);
