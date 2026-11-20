import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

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
                  Color(0xFF0E5A70),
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
                color: Colors.white.withValues(alpha: 0.06),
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
                            color: Colors.black.withValues(alpha: 0.25),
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
                    Text(
                      'Bitácora',
                      style: GoogleFonts.fraunces(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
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
                  style: GoogleFonts.manrope(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ).animate().fadeIn(delay: 120.ms),
                SizedBox(height: size.height < 700 ? 28 : 44),
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.22),
                        blurRadius: 36,
                        offset: const Offset(0, 18),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bienvenido/a',
                        style: GoogleFonts.fraunces(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Hola, $name',
                        style: const TextStyle(
                          color: AppColors.inkMutedLight,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        'Usuario',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _user,
                        enabled: wait == null && !_busy,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          hintText: 'Tu usuario',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Contraseña',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _pass,
                        obscureText: _obscure,
                        enabled: wait == null && !_busy,
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          hintText: 'Ingresa tu contraseña',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      if (wait != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Espera $wait s para volver a intentar',
                          style: const TextStyle(
                            color: AppColors.expense,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ] else if (auth.failMessage != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          auth.failMessage!,
                          style: const TextStyle(
                            color: AppColors.expense,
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
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text('Ingresar'),
                              ),
                            ),
                          ),
                          if (_bioReady) ...[
                            const SizedBox(width: 12),
                            Material(
                              color: AppColors.softBlue,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                onTap: _busy || wait != null ? null : _tryBio,
                                borderRadius: BorderRadius.circular(16),
                                child: const SizedBox(
                                  width: 54,
                                  height: 54,
                                  child: Icon(
                                    Icons.fingerprint_rounded,
                                    color: AppColors.navy,
                                    size: 28,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Center(
                        child: Text(
                          'Tus datos solo viven en este dispositivo',
                          style: TextStyle(
                            color: AppColors.inkMutedLight,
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
