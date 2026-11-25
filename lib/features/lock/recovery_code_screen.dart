import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/backup/recovery_code.dart';
import '../../core/providers.dart';
import '../../shared/widgets/safe_bottom.dart';

/// Muestra el código de recuperación y no deja avanzar hasta que el usuario
/// confirma que lo anotó (escribiendo los últimos 4 caracteres).
class RecoveryCodeScreen extends ConsumerStatefulWidget {
  const RecoveryCodeScreen({super.key});

  @override
  ConsumerState<RecoveryCodeScreen> createState() =>
      _RecoveryCodeScreenState();
}

class _RecoveryCodeScreenState extends ConsumerState<RecoveryCodeScreen> {
  final _typed = TextEditingController();
  String? _code;
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _typed.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final c = await ref.read(recoveryStoreProvider).readCode();
    if (!mounted) return;
    setState(() => _code = c);
  }

  Future<void> _confirm() async {
    final code = _code;
    if (code == null) return;
    if (!confirmsRecoveryCode(code, _typed.text)) {
      setState(() => _error = 'No coincide. Revisa los últimos 4 caracteres.');
      return;
    }
    setState(() => _busy = true);
    await ref.read(authControllerProvider.notifier).confirmRecoveryCode();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Código confirmado. Guárdalo en un lugar seguro.')),
    );
    context.go('/resumen');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final code = _code;
    final groups = code == null ? const <String>[] : code.split('-');
    final ready = code != null && confirmsRecoveryCode(code, _typed.text);

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: tokens.pageBackground,
        body: SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 24, 20, safeBottom(context)),
            children: [
              Icon(Icons.key_rounded, size: 40, color: tokens.accent),
              const SizedBox(height: 12),
              Text(
                'Tu código de recuperación',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Anota este código en papel. Sin él no podrás restaurar tus '
                'datos en otro teléfono.',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
                decoration: BoxDecoration(
                  color: tokens.cardSurface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.accent, width: 1.5),
                ),
                child: code == null
                    ? Center(
                        child: Text(
                          'No hay código guardado en este teléfono.',
                          style: TextStyle(color: tokens.mutedText),
                        ),
                      )
                    : Semantics(
                        label: 'Código de recuperación: '
                            '${groups.map((g) => g.split('').join(' ')).join(', ')}',
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 18,
                          runSpacing: 10,
                          children: [
                            for (final g in groups)
                              Text(
                                g,
                                style: TextStyle(
                                  fontFamily: 'Manrope',
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 3,
                                  color: tokens.text,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 14),
              Text(
                'Se muestra una sola vez. Más adelante puedes verlo otra vez '
                'desde Respaldo, con tu contraseña. No lo guardes en una '
                'captura ni lo mandes por mensaje.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 22),
              Text(
                'Escribe los últimos 4 caracteres para confirmar que lo anotaste.',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: tokens.text,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _typed,
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 5,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Últimos 4 caracteres',
                  counterText: '',
                  errorText: _error,
                ),
                onSubmitted: (_) => _confirm(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 54,
                child: FilledButton(
                  onPressed: (_busy || !ready) ? null : _confirm,
                  child: Text(_busy ? 'Guardando…' : 'Ya lo anoté'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
