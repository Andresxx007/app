import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../ajustes/respaldo_screen.dart';
import '../agenda/agenda_providers.dart';
import '../finanzas/budget_providers.dart';
import '../finanzas/investment_providers.dart';
import '../finanzas/loan_providers.dart';
import '../finanzas/providers.dart';
import '../notas/notes_providers.dart';

/// Pantalla cuando la DB cifrada no abre (sin dejar crear cuenta sobre vacío).
class DbErrorScreen extends ConsumerStatefulWidget {
  const DbErrorScreen({super.key});

  @override
  ConsumerState<DbErrorScreen> createState() => _DbErrorScreenState();
}

class _DbErrorScreenState extends ConsumerState<DbErrorScreen> {
  var _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    try {
      ref.invalidate(databaseProvider);
      await ref.read(authControllerProvider.notifier).bootstrap();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restaurar respaldo'),
        content: const Text(
          'Elige un respaldo portable (.db). Se reemplazarán los datos '
          'locales si el archivo es válido.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Elegir archivo'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: false,
    );
    final path = result?.files.single.path;
    if (path == null || !mounted) return;

    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final backup = ref.read(backupServiceProvider);
      try {
        await ref.read(databaseProvider).close();
      } catch (_) {}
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

      ref.read(databaseProvider);
      await ref.read(authControllerProvider.notifier).bootstrap();
      messenger.showSnackBar(
        const SnackBar(content: Text('Respaldo restaurado')),
      );
    } catch (e) {
      ref.invalidate(databaseProvider);
      messenger.showSnackBar(
        SnackBar(content: Text('No se pudo restaurar: $e')),
      );
      await ref.read(authControllerProvider.notifier).bootstrap();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = ref.watch(authControllerProvider).failMessage ??
        'No se pudo abrir la base de datos cifrada.';

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.navyDeep, AppColors.navy, Color(0xFF0A4A6E)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                Text(
                  'Bitácora',
                  style: GoogleFonts.fraunces(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'No se pudo abrir tus datos',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  msg,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    height: 1.4,
                  ),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _busy ? null : _retry,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.teal,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Reintentar'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy ? null : _restore,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70),
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: const Text('Restaurar respaldo portable'),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
