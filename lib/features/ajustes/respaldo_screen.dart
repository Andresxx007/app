import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/backup/backup_service.dart';
import '../../core/providers.dart';
import '../agenda/agenda_providers.dart';
import '../finanzas/budget_providers.dart';
import '../finanzas/investment_providers.dart';
import '../finanzas/loan_providers.dart';
import '../finanzas/providers.dart';
import '../notas/notes_providers.dart';

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(databaseProvider));
});

class RespaldoScreen extends ConsumerStatefulWidget {
  const RespaldoScreen({super.key});

  @override
  ConsumerState<RespaldoScreen> createState() => _RespaldoScreenState();
}

class _RespaldoScreenState extends ConsumerState<RespaldoScreen> {
  bool _busy = false;
  String? _sizeLabel;
  bool _reminderOn = false;

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  Future<void> _loadMeta() async {
    final bytes = await ref.read(backupServiceProvider).databaseSizeBytes();
    final mb = bytes / (1024 * 1024);
    final events = await ref.read(allEventsProvider.future);
    final hasReminder = events.any(
      (e) =>
          e.title == 'Respaldar Bitácora' &&
          e.repeat == 'weekly' &&
          !e.done,
    );
    if (!mounted) return;
    setState(() {
      _sizeLabel = mb < 0.1
          ? '${(bytes / 1024).toStringAsFixed(1)} KB'
          : '${mb.toStringAsFixed(2)} MB';
      _reminderOn = hasReminder;
    });
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final result = await ref.read(backupServiceProvider).exportAndShare();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.portable
                ? 'Elige dónde guardar el respaldo (sirve en otro teléfono).'
                : 'Respaldo solo de este teléfono (cifrado). Prueba de nuevo o usa otro dispositivo de almacenamiento.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo exportar: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restaurar respaldo'),
        content: const Text(
          'Esto reemplaza todos los datos actuales de Bitácora por los del archivo. No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: false,
    );
    final path = result?.files.single.path;
    if (path == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final backup = ref.read(backupServiceProvider);
      final db = ref.read(databaseProvider);
      await db.close();
      await backup.replaceDatabaseFrom(path);

      ref.invalidate(databaseProvider);
      ref.invalidate(backupServiceProvider);
      ref.invalidate(financeRepositoryProvider);
      ref.invalidate(fxServiceProvider);
      ref.invalidate(loanRepositoryProvider);
      ref.invalidate(agendaRepositoryProvider);
      ref.invalidate(accountsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(monthSummaryProvider);
      ref.invalidate(fxRatesProvider);
      ref.invalidate(loansProvider);
      ref.invalidate(allEventsProvider);
      ref.invalidate(notesProvider);
      ref.invalidate(investmentsProvider);
      ref.invalidate(netWorthProvider);
      ref.invalidate(plannedPurchasesProvider);
      ref.invalidate(currentMonthBudgetsProvider);

      // Calentar nueva conexión y reprogramar avisos/alarmas
      ref.read(databaseProvider);
      await ref.read(agendaRepositoryProvider).rescheduleAllUpcoming();

      if (!mounted) return;
      await _loadMeta();
      messenger.showSnackBar(
        const SnackBar(content: Text('Respaldo restaurado')),
      );
    } catch (e) {
      // Si falló a mitad, intentar reabrir DB
      ref.invalidate(databaseProvider);
      messenger.showSnackBar(
        SnackBar(content: Text('No se pudo importar: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
          // Próximo domingo a las 10:00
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? AppColors.teal : AppColors.royal;
    final today = DateFormat("d MMM y", 'es_BO').format(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: const Text('Respaldo')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: dark ? const Color(0xFF0A3366) : Colors.white,
              border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .outline
                    .withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tus datos solo viven en este teléfono',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Exporta un archivo y guárdalo en Drive, Files o mándatelo a ti mismo. Si pierdes el celular sin respaldo, se pierde todo.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  'Tamaño actual: ${_sizeLabel ?? '…'} · Hoy $today',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _export,
            icon: const Icon(Icons.ios_share_rounded),
            label: Text(_busy ? 'Preparando…' : 'Exportar respaldo'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _import,
            icon: const Icon(Icons.download_rounded),
            label: const Text('Importar respaldo'),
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
                color: dark ? Colors.white : AppColors.navy,
              ),
            ),
            subtitle: const Text(
              'Tarea en la agenda cada domingo a las 10:00',
            ),
            activeThumbColor: Colors.white,
            activeTrackColor: accent,
          ),
          const SizedBox(height: 12),
          Text(
            'En el teléfono los datos van cifrados (SQLCipher). El archivo que exportas es portable: guárdalo en un lugar privado. No incluye usuario, contraseña, PIN ni biometría (Keystore).',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
