import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/capture/capture_inbox.dart';
import '../../core/capture/capture_models.dart';
import '../../core/capture/capture_providers.dart';
import '../../core/security/lock_timeout.dart';
import '../finanzas/providers.dart';
import 'por_confirmar_providers.dart';
import 'diagnostic_strip.dart';

/// Texto de la primera vez (spec, sección 6).
const capturaIntroText =
    'Bitácora leerá solo las notificaciones de las apps que elijas, en tu '
    'teléfono. No guarda el texto original.';

/// Mi cuenta → Captura automática: permiso, lista de apps y modo diagnóstico.
class CapturaScreen extends ConsumerStatefulWidget {
  const CapturaScreen({super.key});

  @override
  ConsumerState<CapturaScreen> createState() => _CapturaScreenState();
}

class _CapturaScreenState extends ConsumerState<CapturaScreen>
    with WidgetsBindingObserver {
  CaptureStatus? _status;
  List<SeenApp> _apps = const [];
  Map<String, int> _appAccounts = const {};
  Timer? _poll;
  var _busy = false;
  var _reconnecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final ch = ref.read(captureChannelProvider);
    final s = await ch.status();
    final apps = s.enabled && s.permission ? await ch.seenApps() : <SeenApp>[];
    final accounts = await const CaptureAccountPrefs().all();
    if (!mounted) return;
    ref
        .read(diagnosticProvider.notifier)
        .syncWith(on: s.diagnosticOn, secondsLeft: s.diagnosticSecondsLeft);
    setState(() {
      _status = s;
      _apps = apps;
      _appAccounts = accounts;
    });
  }

  Future<void> _openSettings() async {
    final ch = ref.read(captureChannelProvider);
    await ExternalActivity.run(() async {
      await ch.openSettings();
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await _refresh();
  }

  Future<void> _activate() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ch = ref.read(captureChannelProvider);
    await ch.setEnabled(true);
    final s = await ch.status();
    if (!s.permission) await _openSettings();
    if (mounted) setState(() => _busy = false);
    await _refresh();
  }

  Future<void> _reconnect() async {
    if (_reconnecting) return;
    setState(() => _reconnecting = true);
    final s = await reconnectCapture(ref.read(captureChannelProvider));
    if (!mounted) return;
    setState(() => _reconnecting = false);
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.connected
              ? 'Captura reconectada.'
              : 'Android no la reconectó. Sigue los pasos de abajo.',
        ),
      ),
    );
  }

  Future<void> _openSystem(Future<bool> Function() open) async {
    await ExternalActivity.run(() async {
      await open();
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await _refresh();
  }

  Future<void> _toggleApp(SeenApp app, bool value) async {
    await ref.read(captureChannelProvider).setSelected(app.package, value);
    if (!value) await const CaptureAccountPrefs().set(app.package, null);
    await _refresh();
  }

  Future<void> _setAppAccount(SeenApp app, int? accountId) async {
    await const CaptureAccountPrefs().set(app.package, accountId);
    await _refresh();
  }

  Future<void> _deactivate() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Desactivar la captura?'),
        content: const Text(
          'Se borran las notificaciones que esperaban ser procesadas y la '
          'lista de apps que marcaste. Los movimientos que ya registraste no '
          'cambian.\n\nPara quitar también el acceso del sistema, apágalo en '
          'los ajustes del teléfono.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desactivar y borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(diagnosticProvider.notifier).stop();
    await ref.read(captureChannelProvider).setEnabled(false);
    await ref.read(captureInboxProvider).clearAppAccounts();
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = _status;
    return Scaffold(
      appBar: AppBar(title: const Text('Captura automática')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                const DiagnosticStrip(margin: EdgeInsets.only(bottom: 12)),
                _Box(
                  icon: Icons.lock_outline_rounded,
                  child: Text(
                    '$capturaIntroText\n\nCaptura experimental: lo que entienda '
                    'aparece en «Por confirmar». Nada se registra hasta que '
                    'lo aceptes.',
                    style: TextStyle(color: t.text, height: 1.35),
                  ),
                ),
                const SizedBox(height: 12),
                _statusCard(context, s),
                if (s.enabled && s.permission) ...[
                  const SizedBox(height: 12),
                  _keepAliveCard(context, s),
                ],
                if (s.enabled) ...[
                  const SizedBox(height: 12),
                  _pendingTile(context),
                ],
                if (s.enabled && s.permission) ...[
                  const SizedBox(height: 18),
                  Text(
                    'Apps que ya publicaron una notificación',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: t.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Marca solo las apps de tu banco o de pagos y dile a qué '
                    'cuenta corresponden. De las demás no se guarda nada.',
                    style: TextStyle(color: t.mutedText),
                  ),
                  const SizedBox(height: 10),
                  if (_apps.isEmpty)
                    _Box(
                      icon: Icons.hourglass_empty_rounded,
                      child: Text(
                        'Todavía no apareció ninguna app. Cuando una app '
                        'publique una notificación, la verás aquí.',
                        style: TextStyle(color: t.mutedText),
                      ),
                    )
                  else
                    for (final app in _apps) _appTile(context, app),
                  const SizedBox(height: 8),
                  _diagnosticTile(context),
                ],
                if (s.enabled) ...[
                  const SizedBox(height: 18),
                  OutlinedButton(
                    onPressed: _deactivate,
                    child: const Text('Desactivar y borrar'),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _statusCard(BuildContext context, CaptureStatus s) {
    final t = context.tokens;
    final now = DateTime.now();
    late final IconData icon;
    late final Color color;
    late final String title;
    late final String body;
    Widget? action;

    if (!s.enabled) {
      icon = Icons.notifications_off_outlined;
      color = t.mutedText;
      title = 'Desactivada';
      body = 'Bitácora no lee ninguna notificación.';
      action = FilledButton(
        onPressed: _busy ? null : _activate,
        child: const Text('Activar captura'),
      );
    } else if (!s.permission) {
      icon = Icons.error_outline;
      color = t.warning;
      title = 'Falta el acceso a notificaciones';
      body = 'En la pantalla que se abre, busca Bitácora y activa «Permitir '
          'acceso a notificaciones». Vuelve aquí al terminar.';
      action = FilledButton(
        onPressed: _openSettings,
        child: const Text('Dar acceso'),
      );
    } else if (!s.connected) {
      icon = Icons.sync_problem_rounded;
      color = t.warning;
      title = 'El teléfono detuvo el servicio';
      body = 'Tienes el acceso, pero Android no tiene conectado el servicio. '
          'Pasa en Xiaomi cuando cierra la app. Toca «Reconectar». Si sigue '
          'igual, haz los pasos de abajo.';
      action = FilledButton(
        onPressed: _reconnecting ? null : _reconnect,
        child: Text(_reconnecting ? 'Reconectando…' : 'Reconectar'),
      );
    } else {
      icon = Icons.check_circle_outline_rounded;
      color = t.income;
      title = 'Captura activa';
      body = 'Última notificación vista: '
          '${captureAgo(s.lastEventAt, now)}.\n'
          'Apps marcadas: ${s.selected} · En cola cifrada: ${s.queued}.';
    }

    return _Box(
      icon: icon,
      iconColor: color,
      borderColor: color.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: t.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(body, style: TextStyle(color: t.mutedText, height: 1.35)),
          if (action != null) ...[const SizedBox(height: 12), action],
        ],
      ),
    );
  }

  /// Lo que HyperOS exige para no soltar el servicio al cerrar la app.
  Widget _keepAliveCard(BuildContext context, CaptureStatus s) {
    final t = context.tokens;
    final ch = ref.read(captureChannelProvider);
    final steps = [
      '1. Inicio automático: actívalo para Bitácora.',
      '2. Batería: elige «Sin restricciones».',
      '3. En Recientes, mantén presionada Bitácora y toca el candado.',
      if (!s.connected)
        '4. Si aún no conecta: en «Acceso a notificaciones» apaga Bitácora, '
            'vuelve a prenderla y regresa aquí.',
    ];
    return _Box(
      key: const Key('captura-mantener-viva'),
      icon: Icons.battery_charging_full_rounded,
      iconColor: s.connected ? t.accent : t.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Para que el teléfono no la detenga',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: t.text,
            ),
          ),
          const SizedBox(height: 6),
          for (final step in steps)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                step,
                style: TextStyle(color: t.mutedText, height: 1.35),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => _openSystem(ch.openAutostart),
                child: const Text('Inicio automático'),
              ),
              OutlinedButton(
                onPressed: () => _openSystem(ch.openBattery),
                child: const Text('Batería'),
              ),
              if (!s.connected)
                OutlinedButton(
                  onPressed: () => _openSystem(ch.openSettings),
                  child: const Text('Acceso a notificaciones'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _appTile(BuildContext context, SeenApp app) {
    final t = context.tokens;
    final seen = app.lastSeen == null
        ? ''
        : ' · ${captureAgo(app.lastSeen, DateTime.now())}';
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.cardBorder),
      ),
      child: Column(
        children: [
          SwitchListTile.adaptive(
            title: Text(
              app.displayName,
              style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
            ),
            subtitle: Text(
              app.label == null
                  ? 'Nombre no disponible$seen'
                  : '${app.package}$seen',
              style: TextStyle(color: t.mutedText, fontSize: 12),
            ),
            value: app.selected,
            onChanged: (v) => _toggleApp(app, v),
          ),
          if (app.selected) _accountPicker(context, app),
        ],
      ),
    );
  }

  Widget _accountPicker(BuildContext context, SeenApp app) {
    final accounts = (ref.watch(accountsProvider).asData?.value ?? const [])
        .map((b) => b.account)
        .toList();
    final chosen = _appAccounts[app.package];
    final value = accounts.any((a) => a.id == chosen) ? chosen : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: DropdownButtonFormField<int?>(
        key: Key('captura-cuenta-${app.package}-${value ?? 'none'}'),
        initialValue: value,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: '¿A qué cuenta corresponde?',
        ),
        items: [
          const DropdownMenuItem<int?>(value: null, child: Text('Sin elegir')),
          for (final a in accounts)
            DropdownMenuItem<int?>(
              value: a.id,
              child: Text(
                '${a.name} (${a.currency})',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (v) => _setAppAccount(app, v),
      ),
    );
  }

  Widget _pendingTile(BuildContext context) {
    final t = context.tokens;
    final n = ref.watch(porConfirmarCountProvider);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.cardBorder),
      ),
      child: ListTile(
        key: const Key('captura-por-confirmar'),
        leading: Icon(Icons.inbox_outlined, color: t.accent),
        title: Text(
          'Por confirmar',
          style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
        ),
        subtitle: Text(
          n == 0 ? 'No hay pagos por confirmar.' : '$n por revisar',
          style: TextStyle(color: t.mutedText),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: t.mutedText),
        onTap: () => context.push('/por-confirmar'),
      ),
    );
  }

  Widget _diagnosticTile(BuildContext context) {
    final t = context.tokens;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.cardBorder),
      ),
      child: ListTile(
        leading: Icon(Icons.bug_report_outlined, color: t.accent),
        title: Text(
          'Modo diagnóstico',
          style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
        ),
        subtitle: Text(
          'Para ver cómo llegan los avisos de tus apps',
          style: TextStyle(color: t.mutedText),
        ),
        trailing: Icon(Icons.chevron_right_rounded, color: t.mutedText),
        onTap: () => context.push('/ajustes/captura/diagnostico'),
      ),
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
    super.key,
    required this.icon,
    required this.child,
    this.iconColor,
    this.borderColor,
  });

  final IconData icon;
  final Widget child;
  final Color? iconColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? t.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor ?? t.accent),
          const SizedBox(width: 12),
          Expanded(child: child),
        ],
      ),
    );
  }
}
