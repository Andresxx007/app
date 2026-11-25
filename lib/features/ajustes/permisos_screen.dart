import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';
import '../../core/security/lock_timeout.dart';
import '../../core/security/secure_screen.dart';
import '../agenda/agenda_providers.dart';

/// La pantalla de permisos se muestra sola una vez (primer uso o primera
/// apertura tras actualizar).
class PermisosOnboarding {
  const PermisosOnboarding._();

  static const _key = 'permissions_onboarding_v1';

  static Future<bool> pending() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) != true;
  }

  static Future<void> markDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }
}

class PermisosScreen extends ConsumerStatefulWidget {
  const PermisosScreen({super.key});

  @override
  ConsumerState<PermisosScreen> createState() => _PermisosScreenState();
}

class _PermisosScreenState extends ConsumerState<PermisosScreen>
    with WidgetsBindingObserver {
  Map<String, bool>? _perms;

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
    final snap = await ref.read(alarmServiceProvider).permissionSnapshot();
    if (!mounted) return;
    setState(() => _perms = snap);
  }

  /// Pide un permiso de diálogo; si ya fue negado para siempre, abre ajustes.
  Future<void> _ask(Permission p) async {
    await ExternalActivity.run(() async {
      final status = await p.status;
      if (status.isPermanentlyDenied) {
        await openAppSettings();
        await Future<void>.delayed(const Duration(seconds: 1));
      } else {
        await p.request();
      }
    });
    await _refresh();
  }

  Future<void> _openSettings(Future<Object?> Function() open) async {
    await ExternalActivity.run(() async {
      await open();
      // Abrir ajustes vuelve al instante; esperamos a que Android pause la app.
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    await _refresh();
  }

  Future<void> _continue() async {
    await PermisosOnboarding.markDone();
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/resumen');
    }
  }

  @override
  Widget build(BuildContext context) {
    final perms = _perms;
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) PermisosOnboarding.markDone();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Permisos de la app')),
        body: perms == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  Text(
                    'Para que tus alarmas y avisos lleguen a tiempo',
                    style: text.titleLarge?.copyWith(color: tokens.text),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Bitácora funciona sin internet y nada sale de tu teléfono. '
                    'Android pide que autorices estos permisos una vez. '
                    'Toca «Permitir» en cada uno; puedes cambiarlos después en '
                    'Ajustes › Salud de alarmas.',
                    style: text.bodyMedium?.copyWith(color: tokens.mutedText),
                  ),
                  const SizedBox(height: 16),
                  PermisoTile(
                    ok: perms['notifications'] == true,
                    icon: Icons.notifications_active_outlined,
                    title: 'Notificaciones',
                    why: 'Para ver los avisos de tu agenda y el aviso de la '
                        'alarma cuando suena.',
                    onAllow: () => _ask(Permission.notification),
                  ),
                  PermisoTile(
                    ok: perms['fullScreen'] == true,
                    icon: Icons.fullscreen_rounded,
                    title: 'Alarma a pantalla completa',
                    why: 'Para que la alarma se muestre encima de todo, incluso '
                        'con el teléfono bloqueado. Se activa en una pantalla '
                        'de Android: busca Bitácora y enciéndelo.',
                    onAllow: () => _openSettings(AppWindow.openFullScreenSettings),
                  ),
                  PermisoTile(
                    ok: perms['exactAlarms'] == true,
                    icon: Icons.alarm_rounded,
                    title: 'Alarmas a la hora exacta',
                    why: 'Para que una alarma de las 7:00 suene a las 7:00 y no '
                        'minutos después.',
                    onAllow: () => _ask(Permission.scheduleExactAlarm),
                  ),
                  PermisoTile(
                    ok: perms['batteryUnrestricted'] == true,
                    icon: Icons.battery_charging_full_rounded,
                    title: 'Batería sin restricciones',
                    why: 'Para que el ahorro de batería no apague las alarmas '
                        'cuando la app está cerrada.',
                    onAllow: () => _ask(Permission.ignoreBatteryOptimizations),
                  ),
                  PermisoTile(
                    ok: perms['microphone'] == true,
                    icon: Icons.mic_none_rounded,
                    title: 'Micrófono (opcional)',
                    why: 'Solo para dictar notas. La voz se procesa en el '
                        'teléfono.',
                    onAllow: () => _ask(Permission.microphone),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    elevation: 0,
                    color: tokens.warningSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'En Xiaomi / Poco, además',
                            style: text.titleSmall?.copyWith(color: tokens.text),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Activa «Inicio automático» en los ajustes de la app. '
                            'Android no deja que Bitácora lo revise sola.',
                            style: text.bodySmall?.copyWith(color: tokens.text),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () => _openSettings(openAppSettings),
                            child: const Text('Abrir ajustes de la app'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _continue,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: const Text('Continuar'),
                  ),
                ],
              ),
      ),
    );
  }
}

class PermisoTile extends StatelessWidget {
  const PermisoTile({
    super.key,
    required this.ok,
    required this.icon,
    required this.title,
    required this.why,
    required this.onAllow,
  });

  final bool ok;
  final IconData icon;
  final String title;
  final String why;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: tokens.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: tokens.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleSmall?.copyWith(color: tokens.text)),
                  const SizedBox(height: 4),
                  Text(
                    why,
                    style: text.bodySmall?.copyWith(color: tokens.mutedText),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (ok)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, size: 18, color: tokens.income),
                    const SizedBox(width: 4),
                    Text('Listo', style: text.labelMedium?.copyWith(color: tokens.income)),
                  ],
                ),
              )
            else
              FilledButton.tonal(
                onPressed: onAllow,
                child: const Text('Permitir'),
              ),
          ],
        ),
      ),
    );
  }
}
