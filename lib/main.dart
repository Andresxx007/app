import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app/app.dart';
import 'core/notifications/alarm_service.dart';
import 'core/notifications/notification_service.dart';
import 'core/security/secure_screen.dart';
import 'features/agenda/agenda_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  final notifications = NotificationService();
  final alarms = AlarmService();

  await initializeDateFormatting('es_BO');
  await _atMost(SecureScreen.applyFromPrefs(), const Duration(seconds: 2));
  // Si los plugins de avisos tardan (p. ej. al abrir desde una alarma con el
  // teléfono bloqueado), la app dibuja igual y ellos terminan en segundo plano.
  await _atMost(
    Future.wait<void>([notifications.init(), alarms.init()]),
    const Duration(seconds: 3),
  );

  runApp(
    ProviderScope(
      overrides: [
        notificationServiceProvider.overrideWith((ref) => notifications),
        alarmServiceProvider.overrideWith((ref) => alarms),
      ],
      child: const BitacoraApp(),
    ),
  );
}

Future<void> _atMost(Future<void> work, Duration limit) async {
  try {
    await work.timeout(limit);
  } on TimeoutException {
    if (kDebugMode) debugPrint('Arranque: una inicialización tardó más de $limit');
  } catch (e) {
    if (kDebugMode) debugPrint('Arranque: $e');
  }
}
