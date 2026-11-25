import 'dart:math';

import 'package:bitacora/core/backup/backup_policy.dart';
import 'package:bitacora/core/backup/recovery_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('código de recuperación', () {
    test('tiene 24 símbolos del alfabeto, en 6 grupos de 4', () {
      final code = generateRecoveryCode(Random(7));
      expect(code, matches(RegExp(r'^([A-Z2-9]{4}-){5}[A-Z2-9]{4}$')));
      expect(normalizeRecoveryCode(code).length, 24);
      expect(code.contains(RegExp('[01OI]')), isFalse);
      expect(isValidRecoveryCode(code), isTrue);
    });

    test('dos códigos seguros casi nunca coinciden', () {
      final a = generateRecoveryCode();
      final b = generateRecoveryCode();
      expect(a == b, isFalse);
    });

    test('normaliza minúsculas, espacios y guiones', () {
      expect(
        normalizeRecoveryCode('abcd efgh-jklm npqr-stuv wxyz'),
        'ABCDEFGHJKLMNPQRSTUVWXYZ',
      );
    });

    test('rechaza longitud o símbolos inválidos', () {
      expect(isValidRecoveryCode('ABCD-EFGH'), isFalse);
      expect(isValidRecoveryCode('${'A' * 23}0'), isFalse);
    });

    test('confirmar con los últimos 4 caracteres', () {
      const code = 'ABCD-EFGH-JKLM-NPQR-STUV-WX23';
      expect(recoveryCodeLastFour(code), 'WX23');
      expect(confirmsRecoveryCode(code, 'wx23'), isTrue);
      expect(confirmsRecoveryCode(code, 'WX 23'), isTrue);
      expect(confirmsRecoveryCode(code, 'WX24'), isFalse);
      expect(confirmsRecoveryCode(code, 'X23'), isFalse);
    });
  });

  group('política de respaldo', () {
    final now = DateTime(2026, 11, 24, 10);

    test('toca respaldar solo con más de 7 días o sin respaldo', () {
      expect(BackupPolicy.autoBackupDue(last: null, now: now), isTrue);
      expect(
        BackupPolicy.autoBackupDue(
          last: now.subtract(const Duration(days: 7)),
          now: now,
        ),
        isFalse,
      );
      expect(
        BackupPolicy.autoBackupDue(
          last: now.subtract(const Duration(days: 7, minutes: 1)),
          now: now,
        ),
        isTrue,
      );
    });

    test('franja: nada, aviso normal y color de aviso tras 14 días', () {
      BackupBannerLevel level(int days, {bool folder = false, bool failed = false}) =>
          BackupPolicy.bannerLevel(
            reference: now.subtract(Duration(days: days)),
            now: now,
            folderConfigured: folder,
            autoFailed: failed,
          );
      expect(level(3), BackupBannerLevel.none);
      expect(level(8), BackupBannerLevel.info);
      expect(level(15), BackupBannerLevel.warning);
      // Con carpeta que funciona la app respalda sola: sin franja.
      expect(level(20, folder: true), BackupBannerLevel.none);
      // Si el automático falla, vuelve la franja.
      expect(level(20, folder: true, failed: true), BackupBannerLevel.warning);
    });

    test('conserva los últimos 5 y borra los más antiguos', () {
      final names = [
        for (var d = 1; d <= 8; d++)
          'bitacora_2026-11-${d.toString().padLeft(2, '0')}_2030.db',
        'otra_cosa.txt',
        'bitacora_manual.db',
      ];
      final del = BackupPolicy.namesToDelete(names);
      expect(del, [
        'bitacora_2026-11-03_2030.db',
        'bitacora_2026-11-02_2030.db',
        'bitacora_2026-11-01_2030.db',
      ]);
      expect(BackupPolicy.namesToDelete(names.take(4)), isEmpty);
    });

    test('nombre de archivo ordenable y reconocible', () {
      final n = BackupPolicy.fileName(DateTime(2026, 11, 24, 20, 30));
      expect(n, 'bitacora_2026-11-24_2030.db');
      expect(BackupPolicy.isBackupName(n), isTrue);
    });
  });
}
