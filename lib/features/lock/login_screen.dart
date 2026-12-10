import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../shared/motion.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../../shared/widgets/soft_ui.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  var _obscure = true;
  var _busy = false;
  var _bioReady = false;
  var _shake = 0;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final auth = ref.read(authControllerProvider);
      if (auth.username != null && _user.text.isEmpty) {
        _user.text = auth.username!;
      }
      final ok = await ref
          .read(authControllerProvider.notifier)
          .biometricAvailableAndEnabled();
      if (!mounted) return;
      setState(() => _bioReady = ok);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  int? get _waitSeconds {
    final until = ref.read(authControllerProvider).lockUntil;
    if (until == null) return null;
    final s = until.difference(DateTime.now()).inSeconds;
    return s > 0 ? s : null;
  }

  Future<void> _tryBio() async {
    if (_busy || _waitSeconds != null) return;
    setState(() => _busy = true);
    await ref.read(authControllerProvider.notifier).unlockWithBiometric();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit() async {
    final wait = _waitSeconds;
    if (_busy || wait != null) return;
    setState(() => _busy = true);
    ref.read(authControllerProvider.notifier).clearFailMessage();
    await ref.read(authControllerProvider.notifier).unlockWithPassword(
          username: _user.text,
          password: _pass.text,
        );
    if (!mounted) return;
    final failed = ref.read(authControllerProvider).failMessage != null;
    setState(() {
      _busy = false;
      if (failed) _shake++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final wait = _waitSeconds;
    final name = auth.displayName ?? 'de nuevo';
    final size = MediaQuery.sizeOf(context);
    final tokens = context.tokens;
    final reduce = AppMotion.reduced(context);
    final fieldStyle = TextStyle(
      color: tokens.text,
      fontFamily: 'Manrope',
      fontWeight: FontWeight.w600,
    );
    final hintStyle = TextStyle(
      color: tokens.mutedText,
      fontFamily: 'Manrope',
      fontWeight: FontWeight.w500,
    );

    Widget form = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Bienvenido/a',
          style: TextStyle(
            fontFamily: 'Manrope',
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: tokens.text,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Hola, $name. Entra para seguir tu día.',
          style: TextStyle(
            fontFamily: 'Manrope',
            color: tokens.mutedText,
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 22),
        TextField(
          controller: _user,
          enabled: wait == null && !_busy,
          textInputAction: TextInputAction.next,
          style: fieldStyle,
          cursorColor: tokens.accent,
          decoration: InputDecoration(
            hintText: 'Usuario',
            hintStyle: hintStyle,
            prefixIcon: Icon(
              Icons.person_outline_rounded,
              color: tokens.accent,
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: _obscure,
          enabled: wait == null && !_busy,
          onSubmitted: (_) => _submit(),
          style: fieldStyle,
          cursorColor: tokens.accent,
          decoration: InputDecoration(
            hintText: 'Contraseña',
            hintStyle: hintStyle,
            prefixIcon: Icon(
              Icons.lock_outline_rounded,
              color: tokens.accent,
            ),
            suffixIcon: IconButton(
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: tokens.mutedText,
              ),
            ),
          ),
        ),
        if (wait != null) ...[
          const SizedBox(height: 12),
          Text(
            'Espera $wait s para volver a intentar',
            style: TextStyle(
              fontFamily: 'Manrope',
              color: tokens.expense,
              fontWeight: FontWeight.w700,
            ),
          ),
        ] else if (auth.failMessage != null) ...[
          const SizedBox(height: 12),
          Text(
            auth.failMessage!,
            style: TextStyle(
              fontFamily: 'Manrope',
              color: tokens.expense,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: 22),
        SoftPrimaryButton(
          label: 'Ingresar',
          busy: _busy,
          icon: Icons.arrow_forward_rounded,
          onPressed: (_busy || wait != null) ? null : _submit,
        ),
        if (_bioReady) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy || wait != null ? null : _tryBio,
              icon: const Icon(Icons.fingerprint_rounded),
              label: const Text('Usar huella o rostro'),
            ),
          ),
        ],
      ],
    );

    if (!reduce && _shake > 0) {
      form = form
          .animate(key: ValueKey(_shake))
          .shake(hz: 4, duration: 420.ms, curve: Curves.easeOut);
    }

    return Scaffold(
      body: SoftAmbientBackground(
        expand: true,
        colors: tokens.heroGradient.length >= 3
            ? tokens.heroGradient
            : [
                ...tokens.heroGradient,
                AppColors.tealDark,
              ],
        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              size.height < 700 ? 24.0 : 40.0,
              20,
              safeBottom(context, extra: 20),
            ),
            children: [
              Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.navyDeep.withValues(alpha: 0.35),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset(
                        'assets/brand/logo.jpg',
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Bitácora',
                    style: TextStyle(
                      fontFamily: 'Manrope',
                      color: AppColors.heroText,
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                ],
              )
                  .animate()
                  .fadeIn(duration: 480.ms)
                  .slideX(begin: -0.05, end: 0),
              const SizedBox(height: 16),
              const Text(
                'Tu dinero y tu tiempo,\nen un solo lugar.',
                style: TextStyle(
                  fontFamily: 'Manrope',
                  color: AppColors.heroText,
                  fontWeight: FontWeight.w800,
                  fontSize: 26,
                  height: 1.25,
                  letterSpacing: -0.3,
                ),
              ).animate().fadeIn(delay: 80.ms),
              SizedBox(height: size.height < 700 ? 32 : 48),
              Container(
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                decoration: BoxDecoration(
                  color: tokens.cardSurface,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: tokens.cardBorder),
                  boxShadow: tokens.cardShadows,
                ),
                child: form,
              )
                  .animate()
                  .fadeIn(delay: 140.ms, duration: 500.ms)
                  .slideY(
                    begin: 0.06,
                    end: 0,
                    curve: Curves.easeOutCubic,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
