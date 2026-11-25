import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme.dart';
import '../../core/backup/auto_backup.dart';
import '../../core/backup/backup_providers.dart';
import '../../core/backup/backup_service.dart';
import '../../core/money/money.dart';
import '../../core/providers.dart';
import '../../core/security/lock_timeout.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../agenda/agenda_providers.dart';
import '../recibos/receipt_providers.dart';
import 'restore_flow.dart';

class RespaldoScreen extends ConsumerStatefulWidget {
  const RespaldoScreen({super.key});

  @override
  ConsumerState<RespaldoScreen> createState() => _RespaldoScreenState();
}

class _RespaldoScreenState extends ConsumerState<RespaldoScreen> {
  var _busy = false;
  String? _sizeLabel;
  var _reminderOn = false;
  var _includeReceipts = false;
  int _receiptCount = 0;
  int _receiptBytes = 0;

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  Future<void> _loadMeta() async {
    final bytes = await ref.read(backupServiceProvider).databaseSizeBytes();
    final mb = bytes / (1024 * 1024);
    final receipts = ref.read(receiptRepositoryProvider);
    final receiptCount = await receipts.count();
    final receiptBytes = await receipts.totalBytes();
    final prefs = await SharedPreferences.getInstance();
    final events = await ref.read(allEventsProvider.future);
    final hasReminder = events.any(
      (e) => e.title == 'Respaldar Bitácora' && e.repeat == 'weekly' && !e.done,
    );
    if (!mounted) return;
    setState(() {
      _sizeLabel = mb < 0.1
          ? '${Money.formatDecimal(bytes / 1024, digits: 1)} KB'
          : '${Money.formatDecimal(mb)} MB';
      _reminderOn = hasReminder;
      _receiptCount = receiptCount;
      _receiptBytes = receiptBytes;
      _includeReceipts = BackupPrefs(prefs).includeReceipts;
    });
  }

  Future<void> _toggleReceipts(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await BackupPrefs(prefs).setIncludeReceipts(value);
    if (mounted) setState(() => _includeReceipts = value);
  }

  String get _receiptsHint {
    if (_receiptCount == 0) {
      return 'Todavía no tienes recibos. Si activas esto, tus próximos '
          'respaldos los llevarán.';
    }
    final mb = _receiptBytes / (1024 * 1024);
    final size = mb < 0.1
        ? '${Money.formatDecimal(_receiptBytes / 1024, digits: 1)} KB'
        : '${Money.formatDecimal(mb)} MB';
    final s = _receiptCount == 1 ? '1 recibo' : '$_receiptCount recibos';
    return 'Hoy tienes $s: el respaldo pesaría unos $size más. Sin esto, '
        'el respaldo no lleva las fotos y las perderías al cambiar de teléfono.';
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() => _busy = true);
    try {
      await job();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createCode() => _run(() async {
        await ref
            .read(authControllerProvider.notifier)
            .createRecoveryCodeForExistingAccount();
        ref.invalidate(backupStatusProvider);
      });

  Future<void> _showCode() async {
    final password = await _askPassword();
    if (password == null || !mounted) return;
    final auth = ref.read(authControllerProvider);
    final user = auth.username ?? '';
    final check = await ref
        .read(userAuthServiceProvider)
        .verifyPassword(username: user, password: password);
    if (!mounted) return;
    if (check != null) {
      _say(
        check > 0
            ? 'Demasiados intentos. Espera $check s.'
            : 'Contraseña incorrecta',
      );
      return;
    }
    final code = await ref.read(recoveryStoreProvider).readCode();
    if (!mounted) return;
    if (code == null) {
      _say('Este teléfono no tiene un código guardado.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tu código de recuperación'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              code,
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
                color: ctx.tokens.text,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Anota este código en papel. Sin él no podrás restaurar tus '
              'datos en otro teléfono.',
              style: TextStyle(color: ctx.tokens.mutedText),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<String?> _askPassword() async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final inset = MediaQuery.viewInsetsOf(ctx).bottom;
        return AlertDialog(
          title: const Text('Confirma tu contraseña'),
          content: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: inset),
            child: TextField(
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Contraseña'),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                if (ctrl.text.isEmpty) return;
                Navigator.pop(ctx, ctrl.text);
              },
              child: const Text('Ver código'),
            ),
          ],
        );
      },
    );
    ctrl.dispose();
    return result;
  }

  Future<void> _backupNow() => _run(() async {
        try {
          final res = await ref.read(backupCoordinatorProvider).backupNowShare();
          if (res == null) {
            _say('Primero crea tu código de recuperación.');
            return;
          }
          _say(
            res.completed
                ? 'Respaldo listo. Guarda el archivo en un lugar privado.'
                : 'No se guardó ningún respaldo.',
          );
        } catch (_) {
          _say('No se pudo respaldar. Inténtalo de nuevo.');
        }
      });

  Future<void> _pickFolder() => _run(() async {
        try {
          final ok = await ref.read(backupCoordinatorProvider).pickFolder();
          if (ok) {
            _say('Carpeta elegida. Bitácora respaldará sola al abrir la app.');
          }
        } catch (_) {
          _say(
            'No se pudo usar esa carpeta. Puedes seguir con «Respaldar ahora».',
          );
        }
      });

  Future<void> _clearFolder() => _run(() async {
        await ref.read(backupCoordinatorProvider).clearFolder();
      });

  Future<void> _testRestore() => _run(() async {
        final coordinator = ref.read(backupCoordinatorProvider);
        BackupCheck? check;
        try {
          check = await coordinator.testLatestInFolder();
        } on NoBackupFoundException {
          check = await _testFromFile(coordinator);
          if (check == null) return;
        } catch (_) {
          _say('No se pudo abrir el último respaldo. Revisa la carpeta.');
          return;
        }
        if (!mounted) return;
        await _showCheck(check);
      });

  Future<BackupCheck?> _testFromFile(BackupCoordinator coordinator) async {
    _say('No hay respaldos en la carpeta. Elige un archivo para probarlo.');
    final picked = await ExternalActivity.run(
      () => FilePicker.platform.pickFiles(type: FileType.any, withData: false),
    );
    final path = picked?.files.single.path;
    if (path == null || !mounted) return null;
    final saved = await ref.read(recoveryStoreProvider).readCode();
    String? code = saved;
    if (code == null) {
      if (!mounted) return null;
      code = await askRecoveryCode(context, title: 'Código del respaldo');
    }
    if (code == null) return null;
    try {
      return await coordinator.testFile(path, code);
    } catch (e) {
      _say(restoreErrorMessage(e));
      return null;
    }
  }

  Future<void> _showCheck(BackupCheck c) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('El respaldo se puede restaurar'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cuentas: ${c.accounts}'),
            Text('Movimientos: ${c.transactions}'),
            Text('Eventos de agenda: ${c.events}'),
            Text('Notas: ${c.notes}'),
            ...backupCheckExtraLines(c).map((l) => Text(l)),
            const SizedBox(height: 10),
            Text(
              'Tu base actual no se tocó.',
              style: TextStyle(
                color: ctx.tokens.mutedText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  Future<void> _restore() => _run(() async {
        final ok = await runRestoreFlow(context, ref);
        if (ok && mounted) await _loadMeta();
      });

  Future<void> _toggleReminder(bool value) async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(agendaRepositoryProvider);
      final events = await ref.read(allEventsProvider.future);
      final existing = events
          .where((e) => e.title == 'Respaldar Bitácora' && e.repeat == 'weekly')
          .toList();

      if (value) {
        if (existing.isEmpty) {
          final now = DateTime.now();
          var daysUntilSunday = DateTime.sunday - now.weekday;
          if (daysUntilSunday <= 0) daysUntilSunday += 7;
          final sunday = DateTime(now.year, now.month, now.day)
              .add(Duration(days: daysUntilSunday));
          final start = DateTime(sunday.year, sunday.month, sunday.day, 10);
          await repo.createEvent(
            title: 'Respaldar Bitácora',
            type: 'task',
            start: start,
            allDay: false,
            notes: 'Exporta tu respaldo y guárdalo en un lugar privado.',
            notifyMinutesBefore: 60,
            isImportant: false,
            repeat: 'weekly',
          );
        }
      } else {
        for (final e in existing) {
          await repo.deleteEvent(e.id);
        }
      }
      ref.invalidate(allEventsProvider);
      if (!mounted) return;
      setState(() => _reminderOn = value);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final status = ref.watch(backupStatusProvider).asData?.value;
    final lastLabel = status == null
        ? '…'
        : status.lastBackupAt == null
            ? 'Todavía no hiciste un respaldo'
            : 'Último respaldo: ${DateFormat("d MMM y, HH:mm", 'es_BO').format(status.lastBackupAt!)}';

    Widget card(List<Widget> children) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: tokens.cardSurface,
            border: Border.all(color: tokens.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Respaldo')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context)),
        children: [
          card([
            Text(
              'Tus datos solo viven en este teléfono',
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'El respaldo sale cifrado con tu código de recuperación. '
              'Sin ese código nadie (ni Bitácora) puede abrirlo.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            Text(
              '$lastLabel · ${_sizeLabel ?? '…'}',
              style: text.bodySmall?.copyWith(
                color: tokens.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ]),
          const SizedBox(height: 14),
          if (status != null && !status.hasCode)
            card([
              Row(
                children: [
                  Icon(Icons.key_rounded, color: tokens.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Código de recuperación',
                      style: text.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Todavía no tienes uno. Es la llave de tus respaldos: anótalo '
                'en papel. Sin él no podrás restaurar tus datos en otro teléfono.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(44, 48)),
                onPressed: _busy ? null : _createCode,
                child: const Text('Crear código de recuperación'),
              ),
            ])
          else ...[
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
              onPressed: _busy ? null : _showCode,
              icon: const Icon(Icons.key_rounded),
              label: const Text('Ver mi código de recuperación'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
              onPressed: _busy ? null : () => verifyWrittenCode(context, ref),
              icon: const Icon(Icons.spellcheck_rounded),
              label: const Text('Comprobar mi código anotado'),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(44, 52)),
            onPressed: (_busy || status == null || !status.hasCode)
                ? null
                : _backupNow,
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(_busy ? 'Trabajando…' : 'Respaldar ahora'),
          ),
          const SizedBox(height: 14),
          card([
            SwitchListTile.adaptive(
              key: const ValueKey('backup-include-receipts'),
              contentPadding: EdgeInsets.zero,
              value: _includeReceipts,
              onChanged: _busy ? null : _toggleReceipts,
              title: Text(
                'Incluir recibos en el respaldo',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: tokens.text,
                ),
              ),
              subtitle: Text(_receiptsHint, key: const ValueKey('receipts-hint')),
            ),
          ]),
          const SizedBox(height: 18),
          card([
            Text(
              'Respaldo automático',
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              status?.hasFolder == true
                  ? 'Carpeta: ${status!.folderName}'
                  : 'Sin carpeta elegida.',
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (status?.autoFailed == true) ...[
              const SizedBox(height: 6),
              Text(
                'El último respaldo automático falló. Elige la carpeta otra '
                'vez o usa «Respaldar ahora».',
                style: TextStyle(
                  color: tokens.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Con una carpeta elegida, Bitácora respalda sola al abrir la app '
              'si pasaron más de 7 días y guarda los últimos 5. Para no '
              'perderlos si pierdes el teléfono, elige una carpeta que se '
              'sincronice con tu nube o copia los archivos a otro lugar.',
              style: text.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 48),
                  ),
                  onPressed: _busy ? null : _pickFolder,
                  child: Text(
                    status?.hasFolder == true ? 'Cambiar carpeta' : 'Elegir carpeta',
                  ),
                ),
                if (status?.hasFolder == true)
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(44, 48)),
                    onPressed: _busy ? null : _clearFolder,
                    child: const Text('Quitar'),
                  ),
              ],
            ),
          ]),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
            onPressed: _busy ? null : _testRestore,
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Probar restauración'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
            onPressed: _busy ? null : _restore,
            icon: const Icon(Icons.download_rounded),
            label: const Text('Restaurar respaldo'),
          ),
          const SizedBox(height: 20),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _reminderOn,
            onChanged: _busy ? null : _toggleReminder,
            title: Text(
              'Recordatorio semanal',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: tokens.text,
              ),
            ),
            subtitle: const Text(
              'Tarea en la agenda cada domingo a las 10:00',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'En el teléfono los datos van cifrados (SQLCipher). El archivo '
            'respaldado también. No incluye usuario, contraseña de acceso, PIN '
            'ni biometría: en un teléfono nuevo restauras con el archivo y el '
            'código, y creas un usuario y una contraseña nuevos.',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}
