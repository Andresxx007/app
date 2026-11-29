// AGENTS.md regla 12: nunca mostrar `$e` crudo al usuario.
import 'dart:io';

import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/notas/voice_service.dart';
import 'package:bitacora/shared/friendly_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('friendlyError', () {
    test('deja pasar las frases propias en español', () {
      expect(
        friendlyError(ArgumentError('Ya existe una categoría con ese nombre')),
        'Ya existe una categoría con ese nombre',
      );
      expect(
        friendlyError(StateError('Solo cobras en tu turno (ronda 3).')),
        'Solo cobras en tu turno (ronda 3).',
      );
      expect(
        friendlyError(const FormatException('Monto inválido')),
        'Monto inválido',
      );
      expect(
        friendlyError(DuplicateAccountException('Ya tienes una cuenta “A” en Bs.')),
        'Ya tienes una cuenta “A” en Bs.',
      );
    });

    test('esconde rutas, clases, inglés y errores de plataforma', () {
      const fb = 'No se pudo completar. Inténtalo de nuevo.';
      expect(friendlyError(Exception('algo')), fb);
      expect(friendlyError(ArgumentError('empty')), fb);
      expect(
        friendlyError(StateError('No existe /data/user/0/bo.jose.bitacora/db')),
        fb,
      );
      expect(
        friendlyError(StateError(r'No existe C:\Users\HP\datos.db')),
        fb,
      );
      expect(friendlyError(const FormatException('Unexpected end of input')), fb);
      expect(friendlyError(ArgumentError('Falló SqliteException(1): x')), fb);
      expect(friendlyError('texto suelto'), fb);
      expect(friendlyError(ArgumentError('X' * 400)), fb);
    });

    test('usa el texto de respaldo que se le pida', () {
      expect(
        friendlyError(Exception('x'), fallback: 'No se pudo guardar la cuenta.'),
        'No se pudo guardar la cuenta.',
      );
    });
  });

  group('voiceErrorMessage', () {
    test('traduce los códigos del reconocimiento de voz', () {
      expect(voiceErrorMessage('error_no_match'), startsWith('No te escuché'));
      expect(voiceErrorMessage('error_speech_timeout'), startsWith('No te escuché'));
      expect(voiceErrorMessage('error_permission'), 'Necesitas permiso de micrófono');
      expect(voiceErrorMessage('error_language_not_supported'), contains('español'));
      expect(voiceErrorMessage('error_network'), contains('español'));
      expect(voiceErrorMessage('error_busy'), contains('ocupado'));
      expect(voiceErrorMessage('error_audio'), contains('micrófono'));
      expect(voiceErrorMessage('algo_raro'), 'No se pudo usar el dictado de voz.');
      expect(voiceErrorMessage(null), 'No se pudo usar el dictado de voz.');
    });

    test('ningún mensaje deja ver el código técnico', () {
      for (final c in [
        'error_no_match',
        'error_network',
        'error_audio',
        'error_server',
        'error_client',
        null,
      ]) {
        expect(voiceErrorMessage(c), isNot(contains('error_')));
      }
    });
  });

  test('ninguna pantalla muestra el error crudo (\$e) al usuario', () {
    final raw = RegExp(r"\$(e|err|error|ex|exception)(?![A-Za-z0-9_])|\$\{(e|err|error|ex|exception)\}");
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        // Los registros de depuración solo existen en modo debug.
        if (line.contains('debugPrint')) continue;
        if (line.trimLeft().startsWith('//')) continue;
        if (raw.hasMatch(line)) offenders.add('${f.path}:${i + 1}: ${line.trim()}');
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
