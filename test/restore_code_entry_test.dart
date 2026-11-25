import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/backup/backup_service.dart';
import 'package:bitacora/core/backup/recovery_code.dart';
import 'package:bitacora/features/ajustes/restore_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _code = 'ABCD-EFGH-JKLM-NPQR-STUV-WXYZ';
const _normalized = 'ABCDEFGHJKLMNPQRSTUVWXYZ';

void main() {
  group('el código se acepta escrito de cualquier forma', () {
    for (final typed in [
      _code,
      _normalized,
      'abcd efgh jklm npqr stuv wxyz',
      'abcdefghjklmnpqrstuvwxyz',
      '  ABCD - efgh - JKLM npqr-STUV wxyz  ',
      'ABCD.EFGH.JKLM.NPQR.STUV.WXYZ',
    ]) {
      test('«$typed» prueba primero el código normalizado', () {
        expect(isValidRecoveryCode(typed), isTrue);
        expect(passphraseCandidates(typed).first, _normalized);
      });
    }

    test('una contraseña vieja se prueba tal cual', () {
      expect(passphraseCandidates('  Mi clave Vieja 2024 '), ['Mi clave Vieja 2024']);
    });
  });

  group('letras que no existen en un código', () {
    test('detecta O, 0, I y 1 sin repetir', () {
      expect(invalidRecoveryChars('abco-0oi1-1'), ['O', '0', 'I', '1']);
    });

    test('un código válido no tiene ninguna', () {
      expect(invalidRecoveryChars(_code), isEmpty);
    });
  });

  group('comparar con el código guardado', () {
    test('coincide aunque se escriba distinto', () {
      expect(mismatchedRecoveryGroups(_code, 'abcd efgh jklm npqr stuv wxyz'), isEmpty);
    });

    test('señala los grupos distintos', () {
      expect(
        mismatchedRecoveryGroups(_code, 'ABCD-EFGH-JKLM-NPQR-5TUV-WXY2'),
        [5, 6],
      );
    });

    test('un código incompleto marca los grupos que faltan', () {
      expect(mismatchedRecoveryGroups(_code, 'ABCD-EFGH'), [3, 4, 5, 6]);
    });
  });

  group('letras parecidas', () {
    test('encuentra el código si se copió 5 en vez de S', () {
      final variants = similarRecoveryCodes('ABCD-EFGH-JKLM-NPQR-5TUV-WXYZ');
      expect(variants, contains(_normalized));
    });

    test('cambia una O (que no existe) por D o Q', () {
      final variants = similarRecoveryCodes('ABCO-EFGH-JKLM-NPQR-STUV-WXYZ');
      expect(variants, contains(_normalized));
    });

    test('solo devuelve códigos válidos, sin el escrito y con tope', () {
      final variants = similarRecoveryCodes(_code, max: 30);
      expect(variants.length, lessThanOrEqualTo(30));
      expect(variants, isNot(contains(_normalized)));
      expect(variants.every(isValidRecoveryCode), isTrue);
    });

    test('si no tiene 24 caracteres no inventa nada', () {
      expect(similarRecoveryCodes('ABCD-EFGH'), isEmpty);
    });
  });

  group('formato mientras se escribe', () {
    test('agrupa de 4 en 4 y pasa a mayúsculas', () {
      final r = RecoveryCodeFormatter.format('abcdefgh', 8);
      expect(r.text, 'ABCD-EFGH');
      expect(r.cursor, 9);
    });

    test('pegar con espacios queda ordenado', () {
      final text = 'abcd efgh jklm npqr stuv wxyz';
      final r = RecoveryCodeFormatter.format(text, text.length);
      expect(r.text, _code);
      expect(r.cursor, _code.length);
    });

    test('no pasa de 24 caracteres', () {
      final text = '${_normalized}EXTRA';
      final r = RecoveryCodeFormatter.format(text, text.length);
      expect(r.text, _code);
    });

    test('el cursor se queda en su lugar al corregir en medio', () {
      // Cursor justo después de «ABCDE» en «ABCD-EFGH».
      final r = RecoveryCodeFormatter.format('ABCD-EFGH', 6);
      expect(r.cursor, 6);
    });
  });

  group('mensajes de error', () {
    test('código que no abre: explica las causas posibles', () {
      final msg = restoreErrorMessage(const BackupPassphraseException());
      expect(msg, contains('Ese código no abre este archivo'));
      expect(msg, contains('otra cuenta'));
    });

    test('versión más nueva: muestra el mensaje real', () {
      final msg = restoreErrorMessage(
        const FormatException('Este respaldo es de una versión más nueva (9).'),
      );
      expect(msg, contains('versión más nueva'));
    });

    test('error desconocido: se muestra para poder reportarlo', () {
      expect(restoreErrorMessage(Exception('x')), startsWith('Error inesperado'));
    });
  });

  group('diálogo del código', () {
    Future<void> openDialog(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => askRecoveryCode(context, confirmLabel: 'Probar'),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    FilledButton probar(WidgetTester tester) => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Probar'),
        );

    testWidgets('acomoda el código y habilita el botón con 24 caracteres',
        (tester) async {
      await openDialog(tester);
      expect(probar(tester).onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('recovery-code-field')),
        'abcd efgh jklm npqr stuv wxyz',
      );
      await tester.pump();

      expect(find.text(_code), findsOneWidget);
      expect(find.text('24 de 24: código completo'), findsOneWidget);
      expect(probar(tester).onPressed, isNotNull);
    });

    testWidgets('avisa de letras que no existen en un código', (tester) async {
      await openDialog(tester);
      await tester.enterText(
        find.byKey(const ValueKey('recovery-code-field')),
        'abco',
      );
      await tester.pump();
      expect(find.textContaining('Los códigos no usan O'), findsOneWidget);
    });

    testWidgets('modo contraseña vieja: acepta el texto tal cual',
        (tester) async {
      await openDialog(tester);
      await tester.tap(find.text('Mi respaldo es viejo y tiene contraseña'));
      await tester.pump();
      await tester.enterText(
        find.byKey(const ValueKey('recovery-code-field')),
        'mi clave vieja',
      );
      await tester.pump();
      expect(find.text('mi clave vieja'), findsOneWidget);
      expect(probar(tester).onPressed, isNotNull);
    });
  });
}
