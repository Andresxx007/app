import 'package:bitacora/core/capture/capture_channel.dart';
import 'package:bitacora/core/capture/capture_models.dart';

/// Canal falso para probar las pantallas sin el servicio nativo.
class FakeCaptureChannel implements CaptureChannel {
  FakeCaptureChannel({
    this.permission = false,
    this.enabled = false,
    this.connected = true,
    List<SeenApp>? apps,
    List<DiagnosticEntry>? entries,
  })  : apps = apps ?? [],
        entries = entries ?? [];

  bool permission;
  bool enabled;
  bool connected;
  bool diagnosticOn = false;
  int diagnosticStops = 0;
  int settingsOpened = 0;
  int rebinds = 0;
  final List<SeenApp> apps;
  final List<DiagnosticEntry> entries;
  final List<bool> enabledCalls = [];

  @override
  Future<CaptureStatus> status() async => CaptureStatus(
        permission: permission,
        enabled: enabled,
        connected: connected,
        selected: apps.where((a) => a.selected).length,
        lastEventAt: DateTime.now().subtract(const Duration(minutes: 5)),
        diagnosticOn: diagnosticOn,
        diagnosticSecondsLeft: diagnosticOn ? 1500 : 0,
      );

  @override
  Future<void> setEnabled(bool value) async {
    enabledCalls.add(value);
    enabled = value;
    if (!value) {
      // Lo que hace el lado nativo: borra marcas, lista y diagnóstico.
      apps.clear();
      entries.clear();
      queue.clear();
      diagnosticOn = false;
    }
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }

  /// Si es falso, «Reconectar» no logra que Android conecte el servicio.
  bool rebindWorks = true;
  int autostartOpened = 0;
  int batteryOpened = 0;

  @override
  Future<bool> rebind() async {
    rebinds++;
    if (rebindWorks) connected = true;
    return true;
  }

  @override
  Future<bool> openAutostart() async {
    autostartOpened++;
    return true;
  }

  @override
  Future<bool> openBattery() async {
    batteryOpened++;
    return true;
  }

  @override
  Future<List<SeenApp>> seenApps() async => List.of(apps);

  @override
  Future<void> setSelected(String package, bool selected) async {
    final i = apps.indexWhere((a) => a.package == package);
    if (i < 0) return;
    final a = apps[i];
    apps[i] = SeenApp(
      package: a.package,
      label: a.label,
      lastSeen: a.lastSeen,
      selected: selected,
    );
  }

  /// Cola cifrada simulada: lo que el servicio nativo guardaría.
  final List<QueuedNotification> queue = [];
  final List<String> acked = [];

  @override
  Future<List<QueuedNotification>> peekQueue() async =>
      enabled ? List.of(queue) : <QueuedNotification>[];

  @override
  Future<void> ackQueue(List<String> ids) async {
    acked.addAll(ids);
    queue.removeWhere((q) => ids.contains(q.id));
  }

  @override
  Future<void> diagnosticStart() async => diagnosticOn = true;

  @override
  Future<void> diagnosticStop() async {
    diagnosticOn = false;
    diagnosticStops++;
    entries.clear();
  }

  @override
  Future<List<DiagnosticEntry>> diagnosticEntries() async => List.of(entries);
}
