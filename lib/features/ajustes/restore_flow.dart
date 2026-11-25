import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/backup/backup_providers.dart';
import '../../core/backup/recovery_code.dart';
import '../../core/providers.dart';
import '../../core/security/lock_timeout.dart';
import '../agenda/agenda_providers.dart';
import '../finanzas/budget_providers.dart';
import '../finanzas/investment_providers.dart';
import '../finanzas/loan_providers.dart';
import '../finanzas/providers.dart';
import '../notas/notes_providers.dart';

/// Pide el código de recuperación (o la contraseña de un respaldo viejo).
Future<String?> askRecoveryCode(
  BuildContext context, {
  String title = 'Código de recuperación',
  String confirmLabel = 'Continuar',
}) async {
  final ctrl = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) {
      final inset = MediaQuery.viewInsetsOf(ctx).bottom;
      return AlertDialog(
        title: Text(title),
        contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        content: SingleChildScrollView(
          padding: EdgeInsets.only(bottom: inset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Escribe los 24 caracteres que anotaste al crear tu cuenta. '
                'Si el respaldo es viejo, escribe su contraseña.',
                style: TextStyle(color: ctx.tokens.mutedText),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(
                  fontFamily: 'Manrope',
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
                decoration: const InputDecoration(
                  labelText: 'Código',
                  hintText: 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final v = ctrl.text.trim();
              if (v.isEmpty) return;
              Navigator.pop(ctx, v);
            },
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  ctrl.dispose();
  return result;
}

/// Reemplaza la base por el respaldo [path] y reinicia lo que dependía de ella.
/// Guarda el código en el Keystore del teléfono para seguir respaldando.
Future<void> restoreBackupFile(
  WidgetRef ref, {
  required String path,
  required String code,
}) async {
  final backup = ref.read(backupServiceProvider);
  try {
    await ref.read(databaseProvider).close();
  } catch (_) {}
  try {
    await backup.replaceDatabaseFrom(path, passphrase: code);
  } catch (_) {
    ref.invalidate(databaseProvider);
    rethrow;
  }

  if (isValidRecoveryCode(code)) {
    await ref.read(recoveryStoreProvider).saveCode(code, acked: true);
  }

  ref.invalidate(databaseProvider);
  ref.invalidate(backupServiceProvider);
  ref.invalidate(financeRepositoryProvider);
  ref.invalidate(fxServiceProvider);
  ref.invalidate(bankYieldServiceProvider);
  ref.invalidate(yieldProposalProvider);
  ref.invalidate(loanRepositoryProvider);
  ref.invalidate(agendaRepositoryProvider);
  ref.invalidate(accountsProvider);
  ref.invalidate(recentTransactionsProvider);
  ref.invalidate(allTransactionsProvider);
  ref.invalidate(monthSummaryProvider);
  ref.invalidate(fxRatesProvider);
  ref.invalidate(loansProvider);
  ref.invalidate(allEventsProvider);
  ref.invalidate(notesProvider);
  ref.invalidate(investmentsProvider);
  ref.invalidate(netWorthProvider);
  ref.invalidate(plannedPurchasesProvider);
  ref.invalidate(currentMonthBudgetsProvider);
  ref.invalidate(backupStatusProvider);

  ref.read(databaseProvider);
  try {
    await ref.read(agendaRepositoryProvider).rescheduleAllUpcoming(force: true);
  } catch (_) {}
}

/// Flujo completo: elegir archivo → pedir código → restaurar.
/// Devuelve `true` si se restauró. Muestra sus propios mensajes.
Future<bool> runRestoreFlow(
  BuildContext context,
  WidgetRef ref, {
  bool warnReplace = true,
}) async {
  if (warnReplace) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restaurar respaldo'),
        content: const Text(
          'Esto reemplaza todos los datos actuales de Bitácora por los del '
          'archivo. No se puede deshacer.',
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
    if (ok != true || !context.mounted) return false;
  }

  final picked = await ExternalActivity.run(
    () => FilePicker.platform.pickFiles(type: FileType.any, withData: false),
  );
  final path = picked?.files.single.path;
  if (path == null || !context.mounted) return false;

  final code = await askRecoveryCode(
    context,
    title: 'Código del respaldo',
    confirmLabel: 'Restaurar',
  );
  if (code == null || !context.mounted) return false;

  final messenger = ScaffoldMessenger.of(context);
  try {
    await restoreBackupFile(ref, path: path, code: code);
    messenger.showSnackBar(const SnackBar(content: Text('Respaldo restaurado')));
    return true;
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'No se pudo restaurar. Revisa el código y que el archivo sea un '
          'respaldo de Bitácora.',
        ),
      ),
    );
    return false;
  }
}
