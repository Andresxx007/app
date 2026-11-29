import 'package:bitacora/core/capture/capture_models.dart';
import 'package:bitacora/core/capture/capture_providers.dart';
import 'package:bitacora/core/capture/diagnostic_format.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_capture_channel.dart';

void main() {
  group('zeroLongNumbers', () {
    test('cambia por ceros los números de 6 o más cifras', () {
      expect(zeroLongNumbers('cuenta 1234567890'), 'cuenta 0000000000');
      expect(zeroLongNumbers('CA:0123456'), 'CA:0000000');
      expect(zeroLongNumbers('123456'), '000000');
    });

    test('no toca los de 5 cifras ni los montos', () {
      expect(zeroLongNumbers('12345'), '12345');
      expect(zeroLongNumbers('Bs 35.00'), 'Bs 35.00');
      expect(zeroLongNumbers('Bs. 1.000,50'), 'Bs. 1.000,50');
      expect(zeroLongNumbers('Bs1 y 1.00 bolivianos'), 'Bs1 y 1.00 bolivianos');
      expect(zeroLongNumbers('termina en *8401'), 'termina en *8401');
    });

    test('teléfonos con espacio o guion también quedan en ceros', () {
      expect(zeroLongNumbers('llama al 7012 3456'), 'llama al 0000 0000');
      expect(zeroLongNumbers('591-701-234'), '000-000-000');
    });

    test('no confunde un monto con espacio de millar', () {
      expect(zeroLongNumbers('Bs 1 000'), 'Bs 1 000');
    });

    test('deja intactos paquetes y texto', () {
      expect(
        zeroLongNumbers('bo.com.banco.app: Recibiste Bs 1.00'),
        'bo.com.banco.app: Recibiste Bs 1.00',
      );
    });
  });

  group('formatDiagnosticForCopy', () {
    test('anonimiza números largos en todos los campos y marca los vacíos', () {
      final out = formatDiagnosticForCopy(const [
        DiagnosticEntry(
          package: 'bo.banco.app',
          title: 'Abono QR',
          text: 'Recibiste un abono, cuenta 1234567890, por Bs.35.00',
          bigText: 'Cuenta 1234567890 | Tel 70123456',
          category: 'msg',
        ),
      ]);
      expect(out, contains('paquete: bo.banco.app'));
      expect(out, contains('categoría: msg'));
      expect(out, contains('título: Abono QR'));
      expect(out, contains('título grande: (vacío)'));
      expect(out, contains('cuenta 0000000000, por Bs.35.00'));
      expect(out, contains('Cuenta 0000000000 | Tel 00000000'));
      expect(out, isNot(contains('1234567890')));
      expect(out, isNot(contains('70123456')));
    });

    test('sin notificaciones: solo el encabezado', () {
      final out = formatDiagnosticForCopy(const []);
      expect(out, contains('Notificaciones: 0'));
      expect(out, isNot(contains('--- 1 ---')));
    });
  });

  group('captureAgo', () {
    final now = DateTime(2026, 11, 25, 12);
    test('textos legibles', () {
      expect(captureAgo(null, now), 'ninguna todavía');
      expect(captureAgo(now.subtract(const Duration(seconds: 20)), now),
          'hace un momento');
      expect(captureAgo(now.subtract(const Duration(minutes: 5)), now),
          'hace 5 min');
      expect(captureAgo(now.subtract(const Duration(hours: 3)), now), 'hace 3 h');
      expect(captureAgo(now.subtract(const Duration(days: 1)), now),
          'hace 1 día');
      expect(captureAgo(now.subtract(const Duration(days: 4)), now),
          'hace 4 días');
    });
  });

  group('SeenApp', () {
    test('si no hay nombre, muestra el paquete', () {
      expect(const SeenApp(package: 'bo.banco.app').displayName, 'bo.banco.app');
      expect(
        const SeenApp(package: 'bo.banco.app', label: '  ').displayName,
        'bo.banco.app',
      );
      expect(
        const SeenApp(package: 'bo.banco.app', label: 'Mi Banco').displayName,
        'Mi Banco',
      );
    });
  });

  group('CaptureStatus.fromMap', () {
    test('lee los campos y tolera datos faltantes', () {
      final s = CaptureStatus.fromMap({
        'permission': true,
        'enabled': true,
        'connected': true,
        'queued': 3,
        'selected': 2,
        'lastEventAt': 1700000000000,
        'diagnosticOn': true,
        'diagnosticSecondsLeft': 120,
      });
      expect(s.listening, isTrue);
      expect(s.queued, 3);
      expect(s.selected, 2);
      expect(s.lastEventAt, DateTime.fromMillisecondsSinceEpoch(1700000000000));
      expect(s.lastConnectedAt, isNull);
      expect(s.diagnosticSecondsLeft, 120);

      final empty = CaptureStatus.fromMap(const {});
      expect(empty.listening, isFalse);
      expect(empty.lastEventAt, isNull);
    });

    test('«activa» exige activada, permiso y servicio conectado', () {
      expect(
        const CaptureStatus(enabled: true, permission: true).listening,
        isFalse,
      );
      expect(
        const CaptureStatus(enabled: true, connected: true).listening,
        isFalse,
      );
      expect(
        const CaptureStatus(permission: true, connected: true).listening,
        isFalse,
      );
    });
  });

  group('reconectar el servicio', () {
    test('si Android lo conecta, vuelve enseguida conectado', () async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        connected: false,
      );
      final s = await reconnectCapture(fake);
      expect(fake.rebinds, 1);
      expect(s.connected, isTrue);
    });

    test('si no lo conecta, espera y devuelve desconectado', () async {
      final fake = FakeCaptureChannel(
        permission: true,
        enabled: true,
        connected: false,
      )..rebindWorks = false;
      final s = await reconnectCapture(
        fake,
        wait: const Duration(milliseconds: 120),
        step: const Duration(milliseconds: 30),
      );
      expect(fake.rebinds, 1);
      expect(s.connected, isFalse);
    });
  });

  group('modo diagnóstico (lado Dart)', () {
    testWidgets('se apaga solo a los 30 minutos y avisa al lado nativo',
        (tester) async {
      final fake = FakeCaptureChannel();
      final c = ProviderContainer(
        overrides: [captureChannelProvider.overrideWithValue(fake)],
      );
      addTearDown(c.dispose);

      await c.read(diagnosticProvider.notifier).start();
      expect(c.read(diagnosticProvider), isNotNull);
      expect(fake.diagnosticOn, isTrue);

      await tester.pump(const Duration(minutes: 29, seconds: 59));
      expect(c.read(diagnosticProvider), isNotNull);
      expect(fake.diagnosticOn, isTrue);

      await tester.pump(const Duration(seconds: 2));
      expect(c.read(diagnosticProvider), isNull);
      expect(fake.diagnosticOn, isFalse);
      expect(fake.diagnosticStops, 1);
    });
    test('apagarlo a mano lo apaga en ambos lados', () async {
      final fake = FakeCaptureChannel();
      final c = ProviderContainer(
        overrides: [captureChannelProvider.overrideWithValue(fake)],
      );
      addTearDown(c.dispose);
      await c.read(diagnosticProvider.notifier).start();
      expect(c.read(diagnosticProvider), isNotNull);
      await c.read(diagnosticProvider.notifier).stop();
      expect(c.read(diagnosticProvider), isNull);
      expect(fake.diagnosticOn, isFalse);
    });

    test('se alinea con lo que informa el lado nativo', () async {
      final fake = FakeCaptureChannel();
      final c = ProviderContainer(
        overrides: [captureChannelProvider.overrideWithValue(fake)],
      );
      addTearDown(c.dispose);
      final n = c.read(diagnosticProvider.notifier);
      n.syncWith(on: true, secondsLeft: 600);
      expect(c.read(diagnosticProvider), isNotNull);
      n.syncWith(on: false, secondsLeft: 0);
      expect(c.read(diagnosticProvider), isNull);
    });
  });
}
