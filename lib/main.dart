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
  await initializeDateFormatting('es_BO');
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  await SecureScreen.applyFromPrefs();

  final notifications = NotificationService();
  await notifications.init();

  final alarms = AlarmService();
  await alarms.init();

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
