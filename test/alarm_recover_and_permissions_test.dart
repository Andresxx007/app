import 'package:alarm/alarm.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/notifications/alarm_service.dart';
import 'package:bitacora/features/agenda/agenda_providers.dart';
import 'package:bitacora/features/agenda/alarma_ring_screen.dart';
import 'package:bitacora/core/notifications/startup_permissions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAlarms extends AlarmService {
  _FakeAlarms(this.ringing);

  final AlarmSettings? ringing;

  @override
  Future<AlarmSettings?> findRinging() async => ringing;
}

AlarmSettings _settings() => AlarmSettings(
      id: 4200,
      dateTime: DateTime(2026, 11, 25, 7),
      assetAudioPath: 'assets/alarma.mp3',
      volume: 0.9,
      notificationSettings: const NotificationSettings(
        title: 'Reunión con Carlos',
        body: 'Es la hora',
        stopButton: 'Detener',
      ),
    );

Widget _app(AlarmService alarms) {
  final router = GoRouter(
    initialLocation: '/alarma',
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const Scaffold(body: Text('inicio')),
      ),
      GoRoute(
        path: '/alarma',
        builder: (_, state) {
          final extra = state.extra;
          if (extra is! AlarmSettings) return const AlarmaRecoverScreen();
          return Scaffold(body: Text('suena: ${extra.notificationSettings.title}'));
        },
      ),
    ],
  );
  return ProviderScope(
    overrides: [alarmServiceProvider.overrideWith((ref) => alarms)],
    child: MaterialApp.router(
      theme: buildTheme(Brightness.light),
      routerConfig: router,
    ),
  );
}

void main() {
  group('/alarma sin datos', () {
    testWidgets('sin alarma sonando vuelve al inicio (no queda en blanco)',
        (tester) async {
      await tester.pumpWidget(_app(_FakeAlarms(null)));
      await tester.pumpAndSettle();
      expect(find.text('inicio'), findsOneWidget);
      expect(find.text('Alarma no disponible'), findsNothing);
    });

    testWidgets('si una alarma está sonando, la muestra', (tester) async {
      await tester.pumpWidget(_app(_FakeAlarms(_settings())));
      await tester.pumpAndSettle();
      expect(find.text('suena: Reunión con Carlos'), findsOneWidget);
    });
  });

  group('permisos del sistema una sola vez', () {
    test('primera vez: pendiente; después de pedirlos: ya no', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await StartupPermissions.pending(), isTrue);
      await StartupPermissions.markDone();
      expect(await StartupPermissions.pending(), isFalse);
    });

    test('quien vio la pantalla vieja igual recibe los diálogos', () async {
      SharedPreferences.setMockInitialValues({'permissions_onboarding_v1': true});
      expect(await StartupPermissions.pending(), isTrue);
    });
  });
}
