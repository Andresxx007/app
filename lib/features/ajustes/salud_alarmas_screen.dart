import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app/theme.dart';
import '../../core/capture/capture_models.dart';
import '../../core/capture/capture_providers.dart';
import '../../core/notifications/money_reminders.dart';
import '../../core/security/lock_timeout.dart';
import '../../core/security/secure_screen.dart';
import '../agenda/agenda_providers.dart';
import '../hoy/hoy_providers.dart';

class SaludAlarmasScreen extends ConsumerStatefulWidget {
  const SaludAlarmasScreen({super.key});

  @override
  ConsumerState<SaludAlarmasScreen> createState() => _SaludAlarmasScreenState();
}

class _SaludAlarmasScreenState extends ConsumerState<SaludAlarmasScreen>
    with WidgetsBindingObserver {
  Map<String, bool> _perms = {
    'notifications': false,
    'exactAlarms': false,
    'batteryUnrestricted': false,
  };
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final snap =
        await ref.read(alarmServiceProvider).permissionSnapshot();
    if (!mounted) return;
    setState(() {
      _perms = snap;
      _loading = false;
    });
  }

  Future<void> _testAlarm() async {
    await ref.read(alarmServiceProvider).scheduleTest(seconds: 60);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Alarma en 1 minuto. Bloquea el teléfono y cierra Bitácora desde Recientes.',
        ),
        duration: Duration(seconds: 5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? AppColors.teal : AppColors.royal;

    return Scaffold(
      appBar: AppBar(title: const Text('Salud de alarmas')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Text(
                  'En Xiaomi / HyperOS las alarmas fallan si la batería o el autoinicio están restringidos. Revisa esto una vez.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                _PermTile(
                  ok: _perms['notifications'] == true,
                  title: 'Notificaciones',
                  subtitle: 'Permite avisos y alarmas en pantalla',
                  onFix: () async {
                    await Permission.notification.request();
                    await openAppSettings();
                    await _refresh();
                  },
                ),
                _PermTile(
                  ok: _perms['fullScreen'] == true,
                  title: 'Alarma a pantalla completa',
                  subtitle: 'Android 14+: se activa a mano para Bitácora',
                  onFix: () async {
                    await ExternalActivity.run(() async {
                      await AppWindow.openFullScreenSettings();
                      await Future<void>.delayed(const Duration(seconds: 1));
                    });
                    await _refresh();
                  },
                ),
                _PermTile(
                  ok: _perms['exactAlarms'] == true,
                  title: 'Alarmas exactas',
                  subtitle: 'Necesario para la hora precisa',
                  onFix: () async {
                    await Permission.scheduleExactAlarm.request();
                    await _refresh();
                  },
                ),
                _PermTile(
                  ok: _perms['batteryUnrestricted'] == true,
                  title: 'Batería sin restricciones',
                  subtitle: 'Ahorro de batería → Sin restricciones',
                  onFix: () async {
                    await ref.read(alarmServiceProvider).openBatterySettings();
                    await _refresh();
                  },
                ),
                const _MoneyRemindersTile(),
                const CaptureHealthTile(),
                const SizedBox(height: 12),
                Text('Ajustes manuales en HyperOS',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final tip in const [
                  'Autoinicio: Aplicaciones → Permisos → Inicio automático → Bitácora ON',
                  'Ventanas emergentes en segundo plano: Otros permisos → activar',
                  'Mostrar en pantalla de bloqueo: Otros permisos → activar',
                  'Notificaciones de pantalla completa: Notificaciones → Bitácora',
                  'Bloquear Bitácora en Recientes (candado) para que no la mate el sistema',
                  'Permite que Bitácora interrumpa el modo No molestar',
                  'Captura automática: con Autoinicio y la app bloqueada en '
                      'Recientes, el sistema no desconecta el servicio',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check_circle_outline,
                            size: 18, color: accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tip,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: openAppSettings,
                  child: const Text('Abrir ajustes de la app'),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: _testAlarm,
                  child: const Text('Probar alarma en 1 minuto'),
                ),
                const SizedBox(height: 10),
                Text(
                  'Prueba de fuego: crea la alarma, bloquea el teléfono, cierra la app desde Recientes y espera. Si suena, estás listo.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
    );
  }
}

/// Estado de los avisos de dinero: cuántos hay programados y si llegan.
class _MoneyRemindersTile extends ConsumerStatefulWidget {
  const _MoneyRemindersTile();

  @override
  ConsumerState<_MoneyRemindersTile> createState() =>
      _MoneyRemindersTileState();
}

class _MoneyRemindersTileState extends ConsumerState<_MoneyRemindersTile> {
  ({int scheduled, int today, bool? enabled})? _state;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = ref.read(moneyReminderServiceProvider);
    await ref.read(moneyReminderSyncProvider).run();
    final scheduled = await service.scheduledCount();
    final today = await service.sentOrPendingToday();
    final enabled = await ref.read(notificationServiceProvider).areEnabled();
    if (!mounted) return;
    setState(() => _state = (scheduled: scheduled, today: today, enabled: enabled));
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final ok = s != null && s.enabled != false;
    final subtitle = s == null
        ? 'Revisando…'
        : s.enabled == false
            ? 'Las notificaciones están apagadas: no llegarán.'
            : '${s.scheduled} programados en los próximos 14 días · '
                'hoy ${s.today} de $moneyDailyCap. Canal «Dinero», a las 9:00.';
    return _PermTile(
      ok: ok,
      title: 'Avisos de dinero',
      subtitle: subtitle,
      onFix: () async {
        await ExternalActivity.run(() async {
          await openAppSettings();
          await Future<void>.delayed(const Duration(seconds: 1));
        });
        await _load();
      },
    );
  }
}

/// Estado de la captura automática: activa, detenida por el teléfono o sin
/// acceso. Si el usuario no la activó, es solo informativo (no es un error).
class CaptureHealthTile extends ConsumerStatefulWidget {
  const CaptureHealthTile({super.key});

  @override
  ConsumerState<CaptureHealthTile> createState() => _CaptureHealthTileState();
}

class _CaptureHealthTileState extends ConsumerState<CaptureHealthTile> {
  CaptureStatus? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await ref.read(captureChannelProvider).status();
    if (!mounted) return;
    setState(() => _status = s);
  }

  Future<void> _fix(CaptureStatus s) async {
    final ch = ref.read(captureChannelProvider);
    if (!s.permission) {
      await ExternalActivity.run(() async {
        await ch.openSettings();
        await Future<void>.delayed(const Duration(seconds: 1));
      });
    } else {
      await ch.rebind();
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (s == null) {
      return const _PermTile(
        ok: true,
        neutral: true,
        title: 'Captura activa',
        subtitle: 'Revisando…',
        onFix: _noop,
      );
    }
    if (!s.enabled) {
      return const _PermTile(
        ok: true,
        neutral: true,
        title: 'Captura activa',
        subtitle: 'No la activaste. Está en Mi cuenta → Captura automática.',
        onFix: _noop,
      );
    }
    final ok = s.listening;
    final subtitle = !s.permission
        ? 'Falta el acceso a notificaciones: no se lee ningún aviso.'
        : !s.connected
            ? 'El teléfono detuvo el servicio. Toca «Arreglar» para '
                'reconectarlo.'
            : 'Escuchando. Última notificación vista: '
                '${captureAgo(s.lastEventAt, DateTime.now())}.';
    return _PermTile(
      ok: ok,
      title: 'Captura activa',
      subtitle: subtitle,
      onFix: () => _fix(s),
    );
  }
}

void _noop() {}

class _PermTile extends StatelessWidget {
  const _PermTile({
    required this.ok,
    required this.title,
    required this.subtitle,
    required this.onFix,
    this.neutral = false,
  });

  final bool ok;
  final String title;
  final String subtitle;
  final VoidCallback onFix;

  /// Informativo: sin verde ni rojo, sin botón.
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = neutral
        ? tokens.mutedText
        : (ok ? tokens.income : tokens.expense);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: tokens.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      child: ListTile(
        leading: Icon(
          neutral
              ? Icons.info_outline
              : (ok ? Icons.check_circle : Icons.error_outline),
          color: color,
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: ok
            ? null
            : TextButton(onPressed: onFix, child: const Text('Arreglar')),
      ),
    );
  }
}
