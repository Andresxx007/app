import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../ajustes/restore_flow.dart';

/// Una línea en el registro: qué es Bitácora y dónde viven los datos (1.10 B1).
const firstOpenLine =
    'Bitácora guarda tus finanzas y tu agenda en este teléfono, cifradas. '
    'Sin cuenta ni internet.';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _name = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  var _obscure = true;
  var _obscure2 = true;
  var _bio = false;
  var _bioAvailable = false;
  var _busy = false;
  var _restored = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkBio();
  }

  Future<void> _checkBio() async {
    final ok = await ref.read(biometricServiceProvider).available();
    if (mounted) setState(() => _bioAvailable = ok);
  }

  @override
  void dispose() {
    _name.dispose();
    _user.dispose();
    _pass.dispose();
    _pass2.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final ok = await runRestoreFlow(context, ref, warnReplace: false);
      if (ok && mounted) setState(() => _restored = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_pass.text != _pass2.text) {
      setState(() => _error = 'Las contraseñas no coinciden');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await ref.read(authControllerProvider.notifier).register(
          displayName: _name.text,
          username: _user.text,
          password: _pass.text,
          enableBiometric: _bio,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final migrateHint = ref.watch(authControllerProvider).failMessage;
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.nightBg,
              AppColors.heroA,
              AppColors.heroC,
            ],
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + bottom),
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/brand/logo.jpg',
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Bitácora',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: AppColors.heroText,
                        ),
                  ),
                ],
              ).animate().fadeIn().slideX(begin: -0.06, end: 0),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 22),
                decoration: BoxDecoration(
                  color: tokens.cardSurface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: tokens.cardBorder),
                  boxShadow: tokens.cardShadows,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _restored ? 'Tus datos volvieron' : 'Crea tu cuenta',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: tokens.text,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _restored
                          ? 'Crea un usuario y una contraseña para entrar. '
                              'Tu código de recuperación sigue siendo el mismo.'
                          : firstOpenLine,
                      style: TextStyle(
                        color: tokens.mutedText,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (migrateHint != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        migrateHint,
                        style: TextStyle(
                          color: tokens.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    _field(
                      controller: _name,
                      label: 'Tu nombre',
                      hint: 'Ej. José',
                      icon: Icons.person_outline_rounded,
                    ),
                    const SizedBox(height: 14),
                    _field(
                      controller: _user,
                      label: 'Usuario',
                      hint: 'ej. jose.bitacora',
                      icon: Icons.alternate_email_rounded,
                      lowercase: true,
                    ),
                    const SizedBox(height: 14),
                    _field(
                      controller: _pass,
                      label: 'Contraseña',
                      hint: 'Mín. 8 caracteres, letra y número',
                      icon: Icons.lock_outline_rounded,
                      obscure: _obscure,
                      onToggleObscure: () =>
                          setState(() => _obscure = !_obscure),
                    ),
                    const SizedBox(height: 14),
                    _field(
                      controller: _pass2,
                      label: 'Confirmar contraseña',
                      hint: 'Repite la contraseña',
                      icon: Icons.lock_outline_rounded,
                      obscure: _obscure2,
                      onToggleObscure: () =>
                          setState(() => _obscure2 = !_obscure2),
                    ),
                    if (_bioAvailable) ...[
                      const SizedBox(height: 8),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Usar huella o rostro',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: tokens.text,
                          ),
                        ),
                        subtitle: Text(
                          'Para entrar más rápido',
                          style: TextStyle(color: tokens.mutedText),
                        ),
                        value: _bio,
                        onChanged: (v) => setState(() => _bio = v),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: tokens.expense,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: tokens.onAccent,
                                ),
                              )
                            : Text(_restored ? 'Entrar' : 'Crear cuenta'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: TextButton.icon(
                        onPressed: _busy ? null : _restore,
                        icon: const Icon(Icons.restore_rounded),
                        label: Text(
                          _restored
                              ? 'Restaurar otro respaldo'
                              : 'Ya tengo un respaldo',
                        ),
                      ),
                    ),
                  ],
                ),
              ).animate().fadeIn(delay: 120.ms).slideY(begin: 0.08, end: 0),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscure = false,
    VoidCallback? onToggleObscure,
    bool lowercase = false,
  }) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: tokens.text,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          obscureText: obscure,
          style: TextStyle(
            color: tokens.text,
            fontWeight: FontWeight.w600,
            fontFamily: 'Manrope',
          ),
          cursorColor: tokens.accent,
          textCapitalization: lowercase
              ? TextCapitalization.none
              : TextCapitalization.words,
          autocorrect: !lowercase,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: tokens.mutedText),
            prefixIcon: Icon(icon, color: tokens.accent),
            suffixIcon: onToggleObscure == null
                ? null
                : IconButton(
                    onPressed: onToggleObscure,
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: tokens.mutedText,
                    ),
                  ),
            filled: true,
            fillColor: tokens.chipFill,
          ),
        ),
      ],
    );
  }
}
