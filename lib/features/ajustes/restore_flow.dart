import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../app/theme.dart';
import '../../core/backup/backup_providers.dart';
import '../../core/backup/backup_service.dart';
import '../../core/backup/recovery_code.dart';
import '../../core/providers.dart';
import '../../core/security/lock_timeout.dart';
import '../agenda/agenda_providers.dart';
import '../finanzas/budget_providers.dart';
import '../finanzas/investment_providers.dart';
import '../finanzas/loan_providers.dart';
import '../finanzas/providers.dart';
import '../notas/notes_providers.dart';

/// Formatea el código mientras se escribe (ver [RecoveryCodeFormatter]).
class RecoveryCodeInputFormatter extends TextInputFormatter {
  const RecoveryCodeInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final r = RecoveryCodeFormatter.format(
      newValue.text,
      newValue.selection.end < 0 ? newValue.text.length : newValue.selection.end,
    );
    return TextEditingValue(
      text: r.text,
      selection: TextSelection.collapsed(offset: r.cursor),
    );
  }
}

/// Pide el código de recuperación (o la contraseña de un respaldo viejo).
Future<String?> askRecoveryCode(
  BuildContext context, {
  String title = 'Código de recuperación',
  String confirmLabel = 'Continuar',
  bool allowOldPassword = true,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => RecoveryCodeDialog(
      title: title,
      confirmLabel: confirmLabel,
      allowOldPassword: allowOldPassword,
    ),
  );
}

class RecoveryCodeDialog extends StatefulWidget {
  const RecoveryCodeDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    this.allowOldPassword = true,
  });

  final String title;
  final String confirmLabel;
  final bool allowOldPassword;

  @override
  State<RecoveryCodeDialog> createState() => _RecoveryCodeDialogState();
}

class _RecoveryCodeDialogState extends State<RecoveryCodeDialog> {
  final _ctrl = TextEditingController();
  var _oldPassword = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _canSubmit {
    final v = _ctrl.text.trim();
    if (_oldPassword) return v.length >= 10;
    return normalizeRecoveryCode(v).length == 24;
  }

  void _submit() {
    if (!_canSubmit) return;
    Navigator.pop(context, _ctrl.text.trim());
  }

  void _toggleMode() {
    setState(() {
      _oldPassword = !_oldPassword;
      _ctrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final typed = normalizeRecoveryCode(_ctrl.text);
    final invalid = invalidRecoveryChars(_ctrl.text);

    String? helper;
    String? error;
    if (!_oldPassword) {
      if (invalid.isNotEmpty) {
        error = 'Los códigos no usan ${invalid.join(', ')}. '
            'Revisa esa letra en tu anotación (la app probará las parecidas).';
      } else {
        helper = typed.length == 24
            ? '24 de 24: código completo'
            : '${typed.length} de 24 caracteres';
      }
    }

    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      content: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _oldPassword
                  ? 'Escribe la contraseña que usaste para ese respaldo, '
                      'tal cual (respeta mayúsculas y espacios).'
                  : 'Escribe los 24 caracteres de tu código de recuperación. '
                      'No hace falta poner guiones ni espacios: la app los '
                      'acomoda sola. Mayúsculas o minúsculas da igual.',
              style: TextStyle(color: tokens.mutedText),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('recovery-code-field'),
              controller: _ctrl,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: _oldPassword
                  ? TextInputType.text
                  : TextInputType.visiblePassword,
              textCapitalization: _oldPassword
                  ? TextCapitalization.none
                  : TextCapitalization.characters,
              inputFormatters: _oldPassword
                  ? null
                  : const [RecoveryCodeInputFormatter()],
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
              decoration: InputDecoration(
                labelText: _oldPassword ? 'Contraseña del respaldo' : 'Código',
                hintText: _oldPassword ? null : 'XXXX-XXXX-XXXX-XXXX-XXXX-XXXX',
                helperText: helper,
                errorText: error,
                errorMaxLines: 3,
              ),
            ),
            if (widget.allowOldPassword) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _toggleMode,
                  child: Text(
                    _oldPassword
                        ? 'Mejor uso mi código de 24 caracteres'
                        : 'Mi respaldo es viejo y tiene contraseña',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _canSubmit ? _submit : null,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Mensaje claro para cada error de restauración.
String restoreErrorMessage(Object error) {
  if (error is BackupPassphraseException) {
    return 'Ese código no abre este archivo. Puede ser que:\n'
        '• una letra esté mal copiada en tu papel;\n'
        '• el respaldo sea de otra cuenta (otro código);\n'
        '• el archivo no sea un respaldo de Bitácora.';
  }
  if (error is FormatException) return error.message;
  if (error is StateError) return error.message;
  return 'Error inesperado al restaurar. Inténtalo de nuevo y revisa que el '
      'archivo sea un respaldo de Bitácora.';
}

String _fileLabel(String path) {
  final name = p.basename(path);
  try {
    final bytes = File(path).lengthSync();
    final kb = bytes / 1024;
    final size = kb < 1024
        ? '${kb.toStringAsFixed(0)} KB'
        : '${(kb / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
    return '$name ($size)';
  } catch (_) {
    return name;
  }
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

  // Desde aquí los datos ya volvieron: un fallo no debe decir lo contrario.
  try {
    if (isValidRecoveryCode(code)) {
      await ref.read(recoveryStoreProvider).saveCode(code, acked: true);
    }
  } catch (_) {}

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

/// Muestra un aviso de «trabajando» mientras corre [work].
Future<T> _withProgress<T>(
  BuildContext context,
  String message,
  Future<T> Function() work,
) async {
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
  try {
    return await work();
  } finally {
    nav.pop();
  }
}

Future<void> _showError(BuildContext context, String path, Object error) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('No se pudo restaurar'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(restoreErrorMessage(error)),
          const SizedBox(height: 12),
          Text(
            'Archivo: ${_fileLabel(path)}',
            style: TextStyle(color: ctx.tokens.mutedText, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Text(
            'Tus datos actuales no se tocaron.',
            style: TextStyle(color: ctx.tokens.mutedText, fontSize: 13),
          ),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );
}

/// El código no abrió: ¿buscamos letras parecidas?
Future<String?> _offerSimilarSearch(
  BuildContext context,
  WidgetRef ref,
  String path,
  String typed,
) async {
  if (similarRecoveryCodes(typed).isEmpty) return null;
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Ese código no abre el respaldo'),
      content: const Text(
        'A veces una letra se copia mal a mano (5 y S, 2 y Z, 8 y B, U y V…). '
        'Bitácora puede probar sola las letras parecidas. Tarda hasta un '
        'minuto y no cambia nada.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('No'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Probar letras parecidas'),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return null;
  try {
    return await _withProgress(
      context,
      'Probando letras parecidas…',
      () => ref.read(backupServiceProvider).findSimilarCode(path, typed),
    );
  } catch (_) {
    return null;
  }
}

Future<bool> _confirmFound(
  BuildContext context,
  String typed,
  String found,
) async {
  final groups = mismatchedRecoveryGroups(found, typed);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Encontramos tu código'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatRecoveryCode(found),
            style: TextStyle(
              fontFamily: 'Manrope',
              fontWeight: FontWeight.w800,
              fontSize: 18,
              letterSpacing: 1.5,
              color: ctx.tokens.text,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Había una letra distinta en el grupo ${groups.join(' y ')}. '
            'Corrige tu papel con este código.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Ya lo corregí, seguir'),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<bool> _confirmReplace(
  BuildContext context,
  BackupCheck check, {
  required bool warnReplace,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('El respaldo se abrió bien'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Contiene:'),
          const SizedBox(height: 6),
          Text('• Cuentas: ${check.accounts}'),
          Text('• Movimientos: ${check.transactions}'),
          Text('• Eventos de agenda: ${check.events}'),
          Text('• Notas: ${check.notes}'),
          ...backupCheckExtraLines(check).map((l) => Text('• $l')),
          if (warnReplace) ...[
            const SizedBox(height: 12),
            Text(
              'Restaurar reemplaza todos los datos actuales de Bitácora por '
              'los del archivo. No se puede deshacer.',
              style: TextStyle(color: ctx.tokens.warning),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Restaurar'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Flujo completo: elegir archivo → código → probar sin tocar nada →
/// confirmar → restaurar. Devuelve `true` si se restauró.
Future<bool> runRestoreFlow(
  BuildContext context,
  WidgetRef ref, {
  bool warnReplace = true,
}) async {
  final picked = await ExternalActivity.run(
    () => FilePicker.platform.pickFiles(type: FileType.any, withData: false),
  );
  final path = picked?.files.single.path;
  if (!context.mounted) return false;
  if (path == null) {
    if (picked != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo leer ese archivo. Cópialo a Descargas y elígelo desde ahí.',
          ),
        ),
      );
    }
    return false;
  }

  final typed = await askRecoveryCode(
    context,
    title: 'Código del respaldo',
    confirmLabel: 'Probar respaldo',
  );
  if (typed == null || !context.mounted) return false;

  var code = typed;
  BackupCheck check;
  try {
    check = await _withProgress(
      context,
      'Abriendo el respaldo…',
      () => ref.read(backupServiceProvider).checkBackup(path, code),
    );
  } on BackupPassphraseException catch (e) {
    if (!context.mounted) return false;
    final found = await _offerSimilarSearch(context, ref, path, typed);
    if (!context.mounted) return false;
    if (found == null) {
      await _showError(context, path, e);
      return false;
    }
    if (!await _confirmFound(context, typed, found) || !context.mounted) {
      return false;
    }
    code = found;
    try {
      check = await _withProgress(
        context,
        'Abriendo el respaldo…',
        () => ref.read(backupServiceProvider).checkBackup(path, code),
      );
    } catch (e) {
      if (context.mounted) await _showError(context, path, e);
      return false;
    }
  } catch (e) {
    if (context.mounted) await _showError(context, path, e);
    return false;
  }
  if (!context.mounted) return false;

  if (!await _confirmReplace(context, check, warnReplace: warnReplace) ||
      !context.mounted) {
    return false;
  }

  final messenger = ScaffoldMessenger.of(context);
  try {
    await _withProgress(
      context,
      'Restaurando…',
      () => restoreBackupFile(ref, path: path, code: code),
    );
    messenger.showSnackBar(const SnackBar(content: Text('Respaldo restaurado')));
    return true;
  } catch (e) {
    if (context.mounted) await _showError(context, path, e);
    return false;
  }
}

/// Compara el código anotado en papel con el guardado en este teléfono.
Future<void> verifyWrittenCode(BuildContext context, WidgetRef ref) async {
  final saved = await ref.read(recoveryStoreProvider).readCode();
  if (!context.mounted) return;
  if (saved == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Este teléfono no tiene un código guardado.')),
    );
    return;
  }
  final typed = await askRecoveryCode(
    context,
    title: 'Comprobar mi código anotado',
    confirmLabel: 'Comprobar',
    allowOldPassword: false,
  );
  if (typed == null || !context.mounted) return;
  final groups = mismatchedRecoveryGroups(saved, typed);
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(groups.isEmpty ? 'Tu código está bien anotado' : 'No coincide'),
      content: Text(
        groups.isEmpty
            ? 'Con ese código podrás restaurar tus respaldos en otro teléfono.'
            : 'Revisa ${groups.length == 1 ? 'el grupo' : 'los grupos'} '
                '${groups.join(', ')} (cada grupo son 4 caracteres). '
                'Usa «Ver mi código de recuperación» y corrige tu papel.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Entendido'),
        ),
      ],
    ),
  );
}
