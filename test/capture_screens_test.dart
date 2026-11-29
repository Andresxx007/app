import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/capture/capture_inbox.dart';
import 'package:bitacora/core/capture/capture_models.dart';
import 'package:bitacora/core/capture/capture_providers.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/ajustes/salud_alarmas_screen.dart';
import 'package:bitacora/features/captura/captura_diagnostico_screen.dart';
import 'package:bitacora/features/captura/captura_screen.dart';
import 'package:bitacora/features/captura/diagnostic_strip.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_capture_channel.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('es_BO');
  });

  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
  });

  Future<void> pump(
    WidgetTester tester,
    FakeCaptureChannel fake,
    Widget screen,
  ) async {
    // Pantalla alta para que la lista construya todo sin hacer scroll.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => screen),
        GoRoute(
          path: '/ajustes/captura/diagnostico',
          builder: (_, _) => const CapturaDiagnosticoScreen(),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          captureChannelProvider.overrideWithValue(fake),
          databaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Desmonta para cancelar los temporizadores de las pantallas.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  }

  group('pantalla Captura automática', () {
    testWidgets('muestra el texto de la primera vez y empieza desactivada',
        (tester) async {
      final fake = FakeCaptureChannel();
      await pump(tester, fake, const CapturaScreen());
      expect(find.textContaining(capturaIntroText), findsOneWidget);
      expect(find.text('Desactivada'), findsOneWidget);
      expect(find.text('Activar captura'), findsOneWidget);
      // Sin activar no hay lista de apps ni se pidió nada al sistema.
      expect(find.text('Apps que ya publicaron una notificación'), findsNothing);
      expect(fake.settingsOpened, 0);
      await unmount(tester);
    });

    testWidgets('al activar sin permiso, abre los ajustes del sistema',
        (tester) async {
      final fake = FakeCaptureChannel();
      await pump(tester, fake, const CapturaScreen());
      await tester.tap(find.text('Activar captura'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(fake.enabledCalls, [true]);
      expect(fake.settingsOpened, 1);
      expect(find.text('Falta el acceso a notificaciones'), findsOneWidget);
      expect(find.text('Dar acceso'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('con permiso, lista las apps y deja marcar cada una',
        (tester) async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        apps: [
          SeenApp(
            package: 'bo.banco.uno',
            label: 'Banco Uno',
            lastSeen: DateTime.now().subtract(const Duration(minutes: 2)),
          ),
          const SeenApp(package: 'com.rara.app'),
        ],
      );
      await pump(tester, fake, const CapturaScreen());
      expect(find.text('Captura activa'), findsOneWidget);
      expect(find.text('Banco Uno'), findsOneWidget);
      // Sin nombre resoluble se muestra el paquete.
      expect(find.text('com.rara.app'), findsOneWidget);
      expect(find.textContaining('Nombre no disponible'), findsOneWidget);

      await tester.tap(find.text('Banco Uno'));
      await tester.pump();
      await tester.pump();
      expect(fake.apps.first.selected, isTrue);
      expect(fake.apps.last.selected, isFalse);
      await unmount(tester);
    });

    testWidgets('si el teléfono detuvo el servicio, ofrece reconectar',
        (tester) async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        connected: false,
      );
      await pump(tester, fake, const CapturaScreen());
      expect(find.text('El teléfono detuvo el servicio'), findsOneWidget);
      await tester.tap(find.text('Reconectar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(fake.rebinds, 1);
      expect(find.text('Captura activa'), findsOneWidget);
      expect(find.text('Captura reconectada.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets(
        'si Android no reconecta, lo dice y deja abrir inicio automático, '
        'batería y acceso', (tester) async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        connected: false,
      )..rebindWorks = false;
      await pump(tester, fake, const CapturaScreen());
      await tester.tap(find.text('Reconectar'));
      await tester.pump();
      expect(find.text('Reconectando…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 7));
      await tester.pump();
      expect(fake.rebinds, 1);
      expect(find.text('El teléfono detuvo el servicio'), findsOneWidget);
      expect(
        find.text('Android no la reconectó. Sigue los pasos de abajo.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('captura-mantener-viva')), findsOneWidget);
      expect(find.textContaining('apaga Bitácora'), findsOneWidget);

      await tester.tap(find.text('Inicio automático'));
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Batería'));
      await tester.pump(const Duration(seconds: 2));
      await tester.tap(find.text('Acceso a notificaciones'));
      await tester.pump(const Duration(seconds: 2));
      expect(fake.autostartOpened, 1);
      expect(fake.batteryOpened, 1);
      expect(fake.settingsOpened, 1);
      await unmount(tester);
    });

    testWidgets('con la captura activa también muestra cómo mantenerla viva',
        (tester) async {
      final fake = FakeCaptureChannel(permission: true, enabled: true);
      await pump(tester, fake, const CapturaScreen());
      expect(find.byKey(const Key('captura-mantener-viva')), findsOneWidget);
      expect(find.text('Acceso a notificaciones'), findsNothing);
      await unmount(tester);
    });

    testWidgets('desactivar pide confirmación y borra todo', (tester) async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        apps: [const SeenApp(package: 'bo.banco.uno', selected: true)],
      );
      await pump(tester, fake, const CapturaScreen());
      await tester.ensureVisible(find.text('Desactivar y borrar'));
      await tester.tap(find.text('Desactivar y borrar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Desactivar la captura?'), findsOneWidget);

      // Cancelar no toca nada.
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(fake.enabledCalls, isEmpty);
      expect(fake.apps, isNotEmpty);

      await tester.tap(find.text('Desactivar y borrar'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Desactivar y borrar'),
        ),
      );
      await tester.pumpAndSettle();
      expect(fake.enabledCalls, [false]);
      expect(fake.apps, isEmpty);
      expect(find.text('Desactivada'), findsOneWidget);
      await unmount(tester);
    });

    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 250)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
    }

    testWidgets('cada app marcada pregunta «¿A qué cuenta corresponde?» y lo guarda',
        (tester) async {
      final acc = await tester.runAsync(
        () => db.into(db.accounts).insert(
              AccountsCompanion.insert(
                name: 'Banco Uno',
                type: 'bank',
                currency: 'BOB',
              ),
            ),
      ) as int;
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        apps: [
          const SeenApp(package: 'bo.banco.uno', label: 'Banco Uno', selected: true),
          const SeenApp(package: 'com.otra.app', label: 'Otra'),
        ],
      );
      await pump(tester, fake, const CapturaScreen());
      await settle(tester);
      // Solo la app marcada pregunta por la cuenta.
      expect(find.text('¿A qué cuenta corresponde?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('captura-cuenta-bo.banco.uno-none')));
      await settle(tester);
      await tester.tap(find.text('Banco Uno (BOB)').last);
      await settle(tester);
      final saved = await tester.runAsync(() => const CaptureAccountPrefs().all());
      expect(saved, {'bo.banco.uno': acc});
      await unmount(tester);
    });

    testWidgets('desactivar borra la cola, las marcas y las cuentas por app',
        (tester) async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        apps: [const SeenApp(package: 'bo.banco.uno', selected: true)],
      );
      fake.queue.add(
        QueuedNotification(
          id: 'q1',
          package: 'bo.banco.uno',
          title: 'Abono',
          text: 'Recibiste Bs 1,00',
          time: DateTime(2026, 11, 25),
        ),
      );
      await tester.runAsync(
        () => const CaptureAccountPrefs().set('bo.banco.uno', 7),
      );
      await pump(tester, fake, const CapturaScreen());
      await tester.ensureVisible(find.text('Desactivar y borrar'));
      await tester.tap(find.text('Desactivar y borrar'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Desactivar y borrar'),
        ),
      );
      await settle(tester);
      expect(fake.queue, isEmpty);
      expect(fake.apps, isEmpty);
      final saved = await tester.runAsync(() => const CaptureAccountPrefs().all());
      expect(saved, isEmpty);
      await unmount(tester);
    });
  });

  group('modo diagnóstico', () {
    testWidgets('no se puede encender sin apps marcadas', (tester) async {
      final fake = FakeCaptureChannel(permission: true, enabled: true);
      await pump(tester, fake, const CapturaDiagnosticoScreen());
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
      expect(find.textContaining('marca al menos una app'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('al encender muestra la franja de aviso y las notificaciones',
        (tester) async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        apps: [const SeenApp(package: 'bo.banco.uno', selected: true)],
        entries: [
          const DiagnosticEntry(
            package: 'bo.banco.uno',
            title: 'Abono QR',
            text: 'Recibiste Bs 35.00 en la cuenta 1234567890',
            category: 'msg',
          ),
        ],
      );
      await pump(tester, fake, const CapturaDiagnosticoScreen());
      // Apagada mide 0 de alto, por eso se busca también fuera de pantalla.
      expect(
        find.byType(DiagnosticStrip, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.textContaining('Modo diagnóstico encendido'), findsNothing);

      await tester.tap(find.text('Encender modo diagnóstico'));
      await tester.pump();
      await tester.pump();
      expect(fake.diagnosticOn, isTrue);
      expect(find.textContaining('Modo diagnóstico encendido'), findsOneWidget);
      // La vista previa ya sale con los números largos en ceros.
      expect(find.textContaining('cuenta 0000000000'), findsOneWidget);
      expect(find.textContaining('1234567890'), findsNothing);

      await tester.tap(find.text('Apagar y borrar lo guardado'));
      await tester.pump();
      await tester.pump();
      expect(fake.diagnosticOn, isFalse);
      expect(find.textContaining('Modo diagnóstico encendido'), findsNothing);
      await unmount(tester);
    });

    testWidgets('«Copiar» deja en el portapapeles el texto con ceros',
        (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        apps: [const SeenApp(package: 'bo.banco.uno', selected: true)],
        entries: [
          const DiagnosticEntry(
            package: 'bo.banco.uno',
            title: 'Abono',
            bigText: 'Cuenta 9876543210, Bs 1.00',
          ),
        ],
      );
      await pump(tester, fake, const CapturaDiagnosticoScreen());
      await tester.tap(find.text('Encender modo diagnóstico'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Copiar'));
      await tester.pump();
      expect(copied, isNotNull);
      expect(copied, contains('Cuenta 0000000000, Bs 1.00'));
      expect(copied, isNot(contains('9876543210')));
      await unmount(tester);
    });
  });

  group('fila «Captura activa» en Salud de alarmas', () {
    Future<void> row(WidgetTester tester, FakeCaptureChannel fake) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
          captureChannelProvider.overrideWithValue(fake),
          databaseProvider.overrideWithValue(db),
        ],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(body: CaptureHealthTile()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('desactivada: informa sin dar error', (tester) async {
      await row(tester, FakeCaptureChannel());
      expect(find.text('Captura activa'), findsOneWidget);
      expect(find.textContaining('No la activaste'), findsOneWidget);
      expect(find.text('Arreglar'), findsNothing);
    });

    testWidgets('escuchando: dice cuándo vio la última notificación',
        (tester) async {
      await row(
        tester,
        FakeCaptureChannel(permission: true, enabled: true),
      );
      expect(find.textContaining('Escuchando'), findsOneWidget);
      expect(find.textContaining('hace 5 min'), findsOneWidget);
      expect(find.text('Arreglar'), findsNothing);
    });

    testWidgets('sin servicio: avisa y «Arreglar» reconecta', (tester) async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        connected: false,
      );
      await row(tester, fake);
      expect(find.textContaining('detuvo el servicio'), findsOneWidget);
      await tester.tap(find.text('Arreglar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(fake.rebinds, 1);
      expect(find.text('Arreglar'), findsNothing);
    });

    testWidgets('sin acceso: avisa y «Arreglar» abre los ajustes',
        (tester) async {
      final fake = FakeCaptureChannel(enabled: true);
      await row(tester, fake);
      expect(find.textContaining('Falta el acceso'), findsOneWidget);
      await tester.tap(find.text('Arreglar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(fake.settingsOpened, 1);
    });
  });
}
