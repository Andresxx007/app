import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/backup/auto_backup.dart';
import '../core/backup/backup_providers.dart';
import '../core/capture/capture_providers.dart';
import '../core/notifications/money_reminders.dart';
import '../core/notifications/startup_permissions.dart';
import '../core/providers.dart';
import '../core/security/lock_timeout.dart';
import '../core/security/secure_screen.dart';
import '../features/agenda/agenda_providers.dart';
import '../features/hoy/close_day_settings.dart';
import '../features/hoy/hoy_providers.dart';
import 'accent_provider.dart';
import 'comfort_provider.dart';
import 'locale.dart';
import 'router.dart';
import 'theme.dart';
import 'theme_mode_provider.dart';

class BitacoraApp extends ConsumerStatefulWidget {
  const BitacoraApp({super.key});

  @override
  ConsumerState<BitacoraApp> createState() => _BitacoraAppState();
}

class _BitacoraAppState extends ConsumerState<BitacoraApp>
    with WidgetsBindingObserver {
  DateTime? _leftAt;
  bool _leftForExternal = false;
  StreamSubscription<AlarmSettings>? _ringSub;
  bool _ringHooked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LockTimeout.load();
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

    // App abierta en frío tocando un aviso: se abre al entrar.
    final notifications = ref.read(notificationServiceProvider);
    Future(() async {
      await notifications.whenInitialized
          .timeout(const Duration(seconds: 8), onTimeout: () {});
      final route = _routeForPayload(await notifications.launchPayload());
      if (route == null || !mounted) return;
      final auth = ref.read(authControllerProvider);
      if (auth.phase == AuthPhase.unlocked && !auth.recoveryPending) {
        ref.read(goRouterProvider).push(route);
      } else {
        _pendingRoute = route;
      }
    });

    // Tocar un aviso abre lo que corresponde (evento, «Hoy» o cierre).
    notifications.onNotificationTap = (payload) {
      final route = _routeForPayload(payload);
      if (route == null) return;
      final auth = ref.read(authControllerProvider);
      if (auth.phase != AuthPhase.unlocked) {
        // Se abre apenas el usuario entre.
        _pendingRoute = route;
        return;
      }
      ref.read(goRouterProvider).push(route);
    };
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        // Al volver, Flutter pasa otra vez por `hidden`: solo vale la
        // primera salida, si no la hora se pisaría con «ahora».
        if (_leftAt == null) {
          _leftAt = DateTime.now();
          _leftForExternal = ExternalActivity.active;
        }
        if (state == AppLifecycleState.paused &&
            !_leftForExternal &&
            LockTimeout.current == LockTimeout.immediately) {
          _lockUnlessAlarm();
        }
      case AppLifecycleState.resumed:
        SecureScreen.applyFromPrefs();
        final left = _leftAt;
        final external = _leftForExternal;
        _leftAt = null;
        _leftForExternal = false;
        if (left != null &&
            !external &&
            LockTimeout.current.shouldLock(DateTime.now().difference(left))) {
          _lockUnlessAlarm();
        }
        _runAutoBackup();
        _refreshMoneyReminders();
        _ensureCaptureOff();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  String _currentPath() {
    try {
      return ref.read(goRouterProvider).routerDelegate.currentConfiguration.uri.path;
    } catch (_) {
      return '';
    }
  }

  void _lockUnlessAlarm() {
    if (_currentPath() == '/alarma') return; // la alarma suena aunque esté bloqueada
    ref.read(authControllerProvider.notifier).lock();
  }

  String? _pendingRoute;

  static String? _routeForPayload(String? payload) {
    if (payload == null) return null;
    if (payload == moneyPayload) return '/hoy';
    if (payload == closeDayPayload) return '/cierre';
    if (payload.startsWith('event:')) {
      final id = int.tryParse(payload.substring(6));
      return id == null ? null : '/agenda/$id';
    }
    return null;
  }

  static bool _pastSplash(AuthState? s) =>
      s != null &&
      (s.phase == AuthPhase.needsSetup ||
          s.phase == AuthPhase.locked ||
          s.phase == AuthPhase.unlocked);

  bool _permissionsAsked = false;
  bool _captureTurnedOff = false;

  /// Primer arranque: diálogos de permisos del sistema (una sola vez).
  Future<void> _maybeAskPermissions() async {
    if (_permissionsAsked || !mounted || _currentPath() == '/alarma') return;
    _permissionsAsked = true;
    await StartupPermissions.requestOnce();
  }

  /// Red de seguridad en Xiaomi: al volver se rehace el plan de avisos.
  void _refreshMoneyReminders() {
    final auth = ref.read(authControllerProvider);
    if (auth.phase != AuthPhase.unlocked) return;
    final sync = ref.read(moneyReminderSyncProvider);
    if (!sync.started) return;
    sync.run();
    CloseDaySettings.recordUsage(DateTime.now());
  }

  /// La captura de notificaciones bancarias quedó fuera: se apaga si estaba on.
  Future<void> _ensureCaptureOff() async {
    if (_captureTurnedOff) return;
    _captureTurnedOff = true;
    try {
      ref.read(captureIngestorProvider).stop();
      await ref.read(captureChannelProvider).setEnabled(false);
    } catch (_) {
      // Sin canal nativo (pruebas): no pasa nada.
    }
  }

  /// Respaldo automático si toca (solo con la base abierta).
  void _runAutoBackup() {
    final auth = ref.read(authControllerProvider);
    if (auth.phase != AuthPhase.unlocked) return;
    ref.read(backupCoordinatorProvider).runAutoIfDue().catchError(
          (Object _) => AutoBackupOutcome.failed,
        );
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(goRouterProvider);
    _ensureRingListener();

    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      if (next.phase == AuthPhase.unlocked &&
          prev?.phase != AuthPhase.unlocked) {
        // Tras el primer frame: no bloquear el unlock; throttle 12 h (T5).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ref.read(agendaRepositoryProvider).rescheduleAllUpcoming();
          _runAutoBackup();
          ref.read(moneyReminderSyncProvider).start();
          CloseDaySettings.recordUsage(DateTime.now());
          _ensureCaptureOff();
        });
      }
      final pending = _pendingRoute;
      if (pending != null &&
          next.phase == AuthPhase.unlocked &&
          !next.recoveryPending) {
        _pendingRoute = null;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => ref.read(goRouterProvider).push(pending),
        );
      }
      if (_pastSplash(next) && !_pastSplash(prev)) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAskPermissions());
      }
    });

    final themeMode = ref.watch(themeModeProvider);
    final dayAccent = ref.watch(dayAccentProvider);
    final nightAccent = ref.watch(nightAccentProvider);
    final comfort = ref.watch(comfortProvider);
    return MaterialApp.router(
      title: 'Bitácora',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, accent: dayAccent),
      darkTheme: buildTheme(Brightness.dark, accent: nightAccent),
      themeMode: themeMode,
      locale: appLocale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final scaled = media.copyWith(
          textScaler: TextScaler.linear(
            media.textScaler.scale(1) * comfort.scale,
          ),
        );
        return MediaQuery(
          data: scaled,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: systemOverlay(Theme.of(context)),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      routerConfig: router,
    );
  }
}
