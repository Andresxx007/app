import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../ajustes/restore_flow.dart';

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
    setState(() => _busy = true);
    try {
      await runRestoreFlow(context, ref);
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
            colors: [AppColors.navyDeep, AppColors.navy, AppColors.royal],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                const Text(
                  'Bitácora',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    color: AppColors.heroText,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'No se pudo abrir tus datos',
                  style: TextStyle(
                    fontFamily: 'Manrope',
                    color: AppColors.heroText,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  msg,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    color: AppColors.heroMuted,
                    height: 1.4,
                  ),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _busy ? null : _retry,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.nightAccent,
                    foregroundColor: AppColors.navyDeep,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.navyDeep,
                          ),
                        )
                      : const Text('Reintentar'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy ? null : _restore,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.heroText,
                    side: const BorderSide(color: AppColors.heroMuted),
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: const Text('Restaurar respaldo con mi código'),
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
