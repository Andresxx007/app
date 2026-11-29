import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'capture_models.dart';

/// Puerta única hacia el servicio nativo de captura. Todo es local: no hay red.
abstract class CaptureChannel {
  Future<CaptureStatus> status();

  /// Activar no da el permiso del sistema; eso lo hace el usuario en ajustes.
  /// Desactivar borra la cola, las marcas, la lista de apps y el diagnóstico.
  Future<void> setEnabled(bool enabled);

  /// Abre la pantalla del sistema «Acceso a notificaciones».
  Future<bool> openSettings();

  /// Obliga al sistema a soltar y volver a conectar el servicio. La conexión
  /// llega después: hay que mirar [status].
  Future<bool> rebind();

  /// Abre «Inicio automático» (Xiaomi) o la ficha de la app.
  Future<bool> openAutostart();

  /// Pide batería sin restricciones o abre la ficha de la app.
  Future<bool> openBattery();

  Future<List<SeenApp>> seenApps();
  Future<void> setSelected(String package, bool selected);

  /// Notificaciones de apps marcadas que esperan ser procesadas (vacío si la
  /// captura está apagada).
  Future<List<QueuedNotification>> peekQueue();

  /// Quita de la cola lo que ya se procesó.
  Future<void> ackQueue(List<String> ids);

  Future<void> diagnosticStart();
  Future<void> diagnosticStop();
  Future<List<DiagnosticEntry>> diagnosticEntries();
}

/// Implementación real sobre el canal `bo.jose.bitacora/capture` (Android).
class MethodCaptureChannel implements CaptureChannel {
  MethodCaptureChannel([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel('bo.jose.bitacora/capture');

  final MethodChannel _channel;

  bool get _supported => !kIsWeb;

  @override
  Future<CaptureStatus> status() async {
    if (!_supported) return const CaptureStatus();
    try {
      final m = await _channel.invokeMapMethod<Object?, Object?>('status');
      return m == null ? const CaptureStatus() : CaptureStatus.fromMap(m);
    } on PlatformException {
      return const CaptureStatus();
    } on MissingPluginException {
      return const CaptureStatus();
    }
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    if (!_supported) return;
    await _channel.invokeMethod<bool>('setEnabled', {'enabled': enabled});
  }

  @override
  Future<bool> openSettings() async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>('openSettings') ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> rebind() => _call('rebind');

  @override
  Future<bool> openAutostart() => _call('openAutostart');

  @override
  Future<bool> openBattery() => _call('openBattery');

  Future<bool> _call(String method) async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<List<SeenApp>> seenApps() async {
    if (!_supported) return const [];
    try {
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'seenApps',
      );
      return [
        for (final m in list ?? const <Map<Object?, Object?>>[])
          SeenApp.fromMap(m),
      ];
    } on PlatformException {
      return const [];
    }
  }

  @override
  Future<void> setSelected(String package, bool selected) async {
    if (!_supported) return;
    await _channel.invokeMethod<bool>('setSelected', {
      'package': package,
      'selected': selected,
    });
  }

  @override
  Future<List<QueuedNotification>> peekQueue() async {
    if (!_supported) return const [];
    try {
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'peekQueue',
      );
      return [
        for (final m in list ?? const <Map<Object?, Object?>>[])
          QueuedNotification.fromMap(m),
      ];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Future<void> ackQueue(List<String> ids) async {
    if (!_supported || ids.isEmpty) return;
    try {
      await _channel.invokeMethod<bool>('ackQueue', {'ids': ids});
    } on PlatformException {
      // Se reintentará: el dedupeKey evita duplicar.
    }
  }

  @override
  Future<void> diagnosticStart() async {
    if (!_supported) return;
    await _channel.invokeMethod<bool>('diagnosticStart');
  }

  @override
  Future<void> diagnosticStop() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<bool>('diagnosticStop');
    } on PlatformException {
      // Ya estaba apagado.
    }
  }

  @override
  Future<List<DiagnosticEntry>> diagnosticEntries() async {
    if (!_supported) return const [];
    try {
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'diagnosticEntries',
      );
      return [
        for (final m in list ?? const <Map<Object?, Object?>>[])
          DiagnosticEntry.fromMap(m),
      ];
    } on PlatformException {
      return const [];
    }
  }
}
