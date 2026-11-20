import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../core/security/secure_screen.dart';
import '../features/agenda/agenda_providers.dart';
import 'router.dart';
import 'theme.dart';

class BitacoraApp extends ConsumerStatefulWidget {
  const BitacoraApp({super.key});

  @override
  ConsumerState<BitacoraApp> createState() => _BitacoraAppState();
}

class _BitacoraAppState extends ConsumerState<BitacoraApp>
    with WidgetsBindingObserver {
  DateTime? _pausedAt;
  static const _lockAfter = Duration(seconds: 30);
  StreamSubscription<AlarmSettings>? _ringSub;
  bool _ringHooked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _ringSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _ensureRingListener() {
    if (_ringHooked) return;
    _ringHooked = true;
    final alarms = ref.read(alarmServiceProvider);
    _ringSub = alarms.ringStream.listen((settings) {
      ref.read(goRouterProvider).go('/alarma', extra: settings);
    });
    // Si Alarm.init disparó el ring antes de suscribirnos (cold start).
    Future(() async {
      final ringing = await alarms.findRinging();
      if (ringing == null || !mounted) return;
      ref.read(goRouterProvider).go('/alarma', extra: ringing);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pausedAt = DateTime.now();
    }
    if (state == AppLifecycleState.resumed) {
      SecureScreen.applyFromPrefs();
      final paused = _pausedAt;
      _pausedAt = null;
      final loc = ref.read(goRouterProvider).state.matchedLocation;
      if (loc == '/alarma') return; // no bloquear la pantalla de alarma
      if (paused != null && DateTime.now().difference(paused) > _lockAfter) {
        ref.read(authControllerProvider.notifier).lock();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(goRouterProvider);
    _ensureRingListener();

    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      if (next.phase == AuthPhase.unlocked &&
          prev?.phase != AuthPhase.unlocked) {
        ref.read(agendaRepositoryProvider).rescheduleAllUpcoming();
      }
    });

    return MaterialApp.router(
      title: 'Bitácora',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.light),
      themeMode: ThemeMode.light,
      routerConfig: router,
    );
  }
}
