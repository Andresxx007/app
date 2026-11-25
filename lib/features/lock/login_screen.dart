import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../shared/widgets/safe_bottom.dart';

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
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final wait = _waitSeconds;
    final name = auth.displayName ?? 'de nuevo';
    final size = MediaQuery.sizeOf(context);
    final tokens = context.tokens;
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
    final labelStyle = TextStyle(
      fontFamily: 'Manrope',
      fontWeight: FontWeight.w700,
      color: tokens.text,
    );

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.navyDeep,
                  AppColors.navy,
                  AppColors.royal,
                  AppColors.tealDark,
                ],
                stops: [0.0, 0.35, 0.72, 1.0],
              ),
            ),
          ),
          Positioned(
            top: -80,
            right: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.heroText.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            bottom: size.height * 0.28,
            left: -40,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.cyan.withValues(alpha: 0.08),
              ),
            ),
          ),
          SafeArea(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                22,
                28,
                22,
                safeBottom(context, extra: 24),
              ),
              children: [
                Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.navyDeep.withValues(alpha: 0.5),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          'assets/brand/logo.jpg',
                          width: 48,
                          height: 48,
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
                    .fadeIn(duration: 500.ms)
                    .slideX(begin: -0.06, end: 0),
                const SizedBox(height: 10),
                Text(
                  'Tu dinero y tu tiempo, en un solo lugar',
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    color: AppColors.heroMuted,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ).animate().fadeIn(delay: 120.ms),
                SizedBox(height: size.height < 700 ? 28 : 44),
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                  decoration: BoxDecoration(
                    color: tokens.cardSurface,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: tokens.cardBorder),
                    boxShadow: tokens.cardShadows,
                  ),
                  child: Column(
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
                        'Hola, $name',
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          color: tokens.mutedText,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text('Usuario', style: labelStyle),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _user,
                        enabled: wait == null && !_busy,
                        textInputAction: TextInputAction.next,
                        style: fieldStyle,
                        cursorColor: tokens.accent,
                        decoration: InputDecoration(
                          hintText: 'Tu usuario',
                          hintStyle: hintStyle,
                          prefixIcon: Icon(
                            Icons.person_outline_rounded,
                            color: tokens.accent,
                          ),
                          filled: true,
                          fillColor: tokens.chipFill,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text('Contraseña', style: labelStyle),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _pass,
                        obscureText: _obscure,
                        enabled: wait == null && !_busy,
                        onSubmitted: (_) => _submit(),
                        style: fieldStyle,
                        cursorColor: tokens.accent,
                        decoration: InputDecoration(
                          hintText: 'Ingresa tu contraseña',
                          hintStyle: hintStyle,
                          prefixIcon: Icon(
                            Icons.lock_outline_rounded,
                            color: tokens.accent,
                          ),
                          filled: true,
                          fillColor: tokens.chipFill,
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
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
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 54,
                              child: FilledButton(
                                onPressed:
                                    (_busy || wait != null) ? null : _submit,
                                child: _busy
                                    ? SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: tokens.onAccent,
                                        ),
                                      )
                                    : const Text('Ingresar'),
                              ),
                            ),
                          ),
                          if (_bioReady) ...[
                            const SizedBox(width: 12),
                            Material(
                              color: tokens.chipFill,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                onTap: _busy || wait != null ? null : _tryBio,
                                borderRadius: BorderRadius.circular(16),
                                child: SizedBox(
                                  width: 54,
                                  height: 54,
                                  child: Icon(
                                    Icons.fingerprint_rounded,
                                    color: tokens.accent,
                                    size: 28,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          'Tus datos solo viven en este dispositivo',
                          style: TextStyle(
                            fontFamily: 'Manrope',
                            color: tokens.mutedText,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
                    .animate()
                    .fadeIn(delay: 160.ms, duration: 500.ms)
                    .slideY(begin: 0.08, end: 0, curve: Curves.easeOutCubic),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
