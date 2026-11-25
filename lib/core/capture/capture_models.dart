/// Modelos de la captura automática (1.6a). Sin red: solo hablan con el
/// servicio nativo de este mismo teléfono.
library;

/// Estado del servicio de captura, tal como lo informa el lado nativo.
class CaptureStatus {
  const CaptureStatus({
    this.permission = false,
    this.enabled = false,
    this.connected = false,
    this.queued = 0,
    this.selected = 0,
    this.lastEventAt,
    this.lastConnectedAt,
    this.diagnosticOn = false,
    this.diagnosticSecondsLeft = 0,
  });

  /// El usuario dio el acceso especial a notificaciones a Bitácora.
  final bool permission;

  /// El usuario activó la captura dentro de Bitácora.
  final bool enabled;

  /// El sistema tiene el servicio conectado ahora mismo.
  final bool connected;

  /// Notificaciones cifradas esperando ser procesadas.
  final int queued;

  /// Apps marcadas por el usuario.
  final int selected;

  /// Última notificación (de cualquier app) que el servicio vio.
  final DateTime? lastEventAt;

  /// Última vez que el sistema conectó el servicio.
  final DateTime? lastConnectedAt;

  final bool diagnosticOn;
  final int diagnosticSecondsLeft;

  /// Escuchando de verdad: activada, con permiso y servicio conectado.
  bool get listening => enabled && permission && connected;

  factory CaptureStatus.fromMap(Map<Object?, Object?> m) {
    DateTime? time(Object? v) {
      final ms = v is int ? v : (v is num ? v.toInt() : 0);
      return ms > 0 ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
    }

    int count(Object? v) => v is num ? v.toInt() : 0;
    return CaptureStatus(
      permission: m['permission'] == true,
      enabled: m['enabled'] == true,
      connected: m['connected'] == true,
      queued: count(m['queued']),
      selected: count(m['selected']),
      lastEventAt: time(m['lastEventAt']),
      lastConnectedAt: time(m['lastConnectedAt']),
      diagnosticOn: m['diagnosticOn'] == true,
      diagnosticSecondsLeft: count(m['diagnosticSecondsLeft']),
    );
  }
}

/// App que ya publicó una notificación desde que se activó la captura.
class SeenApp {
  const SeenApp({
    required this.package,
    this.label,
    this.lastSeen,
    this.selected = false,
  });

  final String package;

  /// Nombre visible, o nulo si Android no dejó resolverlo.
  final String? label;
  final DateTime? lastSeen;
  final bool selected;

  /// Lo que se muestra: el nombre, o el paquete si no hay nombre.
  String get displayName => (label == null || label!.trim().isEmpty)
      ? package
      : label!.trim();

  factory SeenApp.fromMap(Map<Object?, Object?> m) {
    final ms = m['lastSeen'];
    final t = ms is num ? ms.toInt() : 0;
    return SeenApp(
      package: (m['package'] as String?) ?? '',
      label: m['label'] as String?,
      lastSeen: t > 0 ? DateTime.fromMillisecondsSinceEpoch(t) : null,
      selected: m['selected'] == true,
    );
  }
}

/// Una notificación de una app marcada, descifrada de la cola nativa.
/// Vive solo el tiempo de procesarla: nunca se guarda en la base.
class QueuedNotification {
  const QueuedNotification({
    required this.id,
    required this.package,
    required this.title,
    required this.text,
    required this.time,
  });

  final String id;
  final String package;
  final String title;
  final String text;
  final DateTime time;

  factory QueuedNotification.fromMap(Map<Object?, Object?> m) {
    final ms = m['time'];
    final t = ms is num ? ms.toInt() : 0;
    return QueuedNotification(
      id: (m['id'] as String?) ?? '',
      package: (m['package'] as String?) ?? '',
      title: (m['title'] as String?) ?? '',
      text: (m['text'] as String?) ?? '',
      time: DateTime.fromMillisecondsSinceEpoch(t > 0 ? t : 0),
    );
  }
}

/// Una notificación vista en modo diagnóstico (solo en memoria).
class DiagnosticEntry {
  const DiagnosticEntry({
    required this.package,
    this.title,
    this.titleBig,
    this.text,
    this.bigText,
    this.category,
  });

  final String package;
  final String? title;
  final String? titleBig;
  final String? text;
  final String? bigText;
  final String? category;

  factory DiagnosticEntry.fromMap(Map<Object?, Object?> m) {
    return DiagnosticEntry(
      package: (m['package'] as String?) ?? '',
      title: m['title'] as String?,
      titleBig: m['titleBig'] as String?,
      text: m['text'] as String?,
      bigText: m['bigText'] as String?,
      category: m['category'] as String?,
    );
  }
}

/// «hace 5 min», para mostrar cuándo se vio la última notificación.
String captureAgo(DateTime? time, DateTime now) {
  if (time == null) return 'ninguna todavía';
  final d = now.difference(time);
  if (d.inSeconds < 60) return 'hace un momento';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24) return 'hace ${d.inHours} h';
  final days = d.inDays;
  return days == 1 ? 'hace 1 día' : 'hace $days días';
}
