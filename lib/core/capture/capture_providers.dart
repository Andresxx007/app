import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database.dart';
import '../providers.dart';
import 'capture_channel.dart';
import 'capture_inbox.dart';
import 'capture_models.dart';

final captureChannelProvider =
    Provider<CaptureChannel>((ref) => MethodCaptureChannel());

/// Pide reconectar el servicio y espera hasta [wait] a que Android lo conecte.
/// Devuelve el estado final (mirar `connected`).
Future<CaptureStatus> reconnectCapture(
  CaptureChannel ch, {
  Duration wait = const Duration(seconds: 6),
  Duration step = const Duration(milliseconds: 500),
}) async {
  await ch.rebind();
  var tries = wait.inMilliseconds ~/ step.inMilliseconds;
  var s = await ch.status();
  while (!s.connected && s.permission && tries-- > 0) {
    await Future<void>.delayed(step);
    s = await ch.status();
  }
  return s;
}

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

final captureInboxProvider = Provider<CaptureInbox>((ref) {
  return CaptureInbox(
    ref.watch(databaseProvider),
    ref.watch(captureChannelProvider),
  );
});

/// Propuestas de captura esperando «Aceptar», «Editar» o «Descartar».
final pendingProposalsProvider = StreamProvider<List<PendingEntry>>((ref) {
  return ref.watch(captureInboxProvider).watchPending();
});

/// Procesa la cola al abrir la app, al volver a primer plano y cada 20 s
/// mientras está abierta. Solo corre con la base abierta y la captura activada.
class CaptureIngestor {
  CaptureIngestor(this._ref);

  final Ref _ref;
  Timer? _timer;
  DateTime? _lastRebind;

  /// Cada cuánto, como máximo, se intenta reconectar el servicio solo.
  static const rebindEvery = Duration(minutes: 2);

  bool get running => _timer != null;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 20), (_) => run());
    run();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<int> run() async {
    try {
      if (_ref.read(authControllerProvider).phase != AuthPhase.unlocked) {
        return 0; // bloqueada: la base está cerrada
      }
      final ch = _ref.read(captureChannelProvider);
      final status = await ch.status();
      if (!status.enabled) return 0;
      // HyperOS suelta el servicio al cerrar la app: al volver se reconecta.
      if (status.permission && !status.connected) {
        final now = DateTime.now();
        final last = _lastRebind;
        if (last == null || now.difference(last) >= rebindEvery) {
          _lastRebind = now;
          await ch.rebind();
        }
      }
      return await _ref.read(captureInboxProvider).ingest();
    } catch (_) {
      return 0; // un fallo de captura nunca debe tumbar la app
    }
  }
}

final captureIngestorProvider = Provider<CaptureIngestor>((ref) {
  final i = CaptureIngestor(ref);
  ref.onDispose(i.stop);
  return i;
});