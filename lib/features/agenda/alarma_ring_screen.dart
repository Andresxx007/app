import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/notifications/alarm_service.dart';
import '../../core/security/secure_screen.dart';
import 'agenda_providers.dart';

/// `/alarma` sin datos (la app se recreó mientras sonaba): busca la alarma
/// que suena y, si no hay ninguna, vuelve al inicio. Nunca queda en blanco.
class AlarmaRecoverScreen extends ConsumerStatefulWidget {
  const AlarmaRecoverScreen({super.key});

  @override
  ConsumerState<AlarmaRecoverScreen> createState() =>
      _AlarmaRecoverScreenState();
}

class _AlarmaRecoverScreenState extends ConsumerState<AlarmaRecoverScreen> {
  @override
  void initState() {
    super.initState();
    _recover();
  }

  Future<void> _recover() async {
    AlarmSettings? ringing;
    try {
      ringing = await ref
          .read(alarmServiceProvider)
          .findRinging()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      ringing = null;
    }
    if (!mounted) return;
    if (ringing != null) {
      context.go('/alarma', extra: ringing);
    } else {
      context.go('/splash');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.navyDeep,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.cyan),
        ),
      ),
    );
  }
}

/// Pantalla de aviso a pantalla completa.
/// Se puede apagar o posponer sin desbloquear el PIN de la app.
class AlarmaRingScreen extends ConsumerStatefulWidget {
  const AlarmaRingScreen({super.key, required this.settings});

  final AlarmSettings settings;

  @override
  ConsumerState<AlarmaRingScreen> createState() => _AlarmaRingScreenState();
}

class _AlarmaRingScreenState extends ConsumerState<AlarmaRingScreen> {
  bool _busy = false;

  AlarmService get _alarms => ref.read(alarmServiceProvider);

  Future<void> _leaveWithoutUnlocking() async {
    final phase = ref.read(authControllerProvider).phase;
    final deviceLocked = await AppWindow.isDeviceLocked();
    if (!mounted) return;
    if (phase == AuthPhase.unlocked && !deviceLocked) {
      context.go('/agenda');
      return;
    }
    // Primero al fondo: ninguna pantalla de la app debe quedar a la vista
    // sobre el bloqueo del teléfono.
    final moved = await AppWindow.moveToBack();
    if (!mounted) return;
    context.go(phase == AuthPhase.unlocked ? '/agenda' : '/lock');
    if (!moved) await SystemNavigator.pop();
  }

  Future<void> _stop() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _alarms.stop(widget.settings.id);
    if (!mounted) return;
    await _leaveWithoutUnlocking();
  }

  Future<void> _snooze() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _alarms.snooze(widget.settings, minutes: 5);
    if (!mounted) return;
    await _leaveWithoutUnlocking();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.settings.notificationSettings.title;
    final body = widget.settings.notificationSettings.body;
    final time = DateFormat('HH:mm').format(DateTime.now());
    final date = DateFormat("EEEE d 'de' MMMM", 'es_BO').format(DateTime.now());
    final size = MediaQuery.sizeOf(context);
    final clockSize = (size.width * 0.22).clamp(48.0, 72.0);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _stop();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.navyDeep,
                  AppColors.navy,
                  Color(0xFF04305F),
                ],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  size.width < 360 ? 20 : 28,
                  28,
                  size.width < 360 ? 20 : 28,
                  24,
                ),
                child: Column(
                  children: [
                    Text(
                      time,
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: clockSize,
                        fontWeight: FontWeight.w800,
                        color: AppColors.heroText,
                        height: 1,
                      ),
                    ).animate().fadeIn().scale(begin: const Offset(0.94, 0.94)),
                    const SizedBox(height: 8),
                    Text(
                      date[0].toUpperCase() + date.substring(1),
                      style: const TextStyle(color: Colors.white70),
                      textAlign: TextAlign.center,
                    ),
                    const Spacer(),
                    Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.teal.withValues(alpha: 0.2),
                        border: Border.all(color: AppColors.cyan, width: 2),
                      ),
                      child: const Icon(
                        Icons.alarm_on_rounded,
                        size: 42,
                        color: AppColors.cyan,
                      ),
                    )
                        .animate(onPlay: (c) => c.repeat(reverse: true))
                        .scale(
                          begin: const Offset(1, 1),
                          end: const Offset(1.08, 1.08),
                          duration: 900.ms,
                        ),
                    const SizedBox(height: 24),
                    Text(
                      title.isEmpty ? 'Aviso' : title,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      body.isEmpty ? 'Es la hora de tu tarea o evento' : body,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.cyan, fontSize: 16),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _snooze,
                        icon: const Icon(Icons.snooze_rounded),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(56),
                        ),
                        label: const Text('Posponer 5 minutos'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _stop,
                        icon: const Icon(Icons.alarm_off_rounded),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.teal,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(56),
                        ),
                        label: const Text('Apagar aviso'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'No necesitas iniciar sesión para apagar o posponer',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
