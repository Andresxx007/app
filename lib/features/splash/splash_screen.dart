import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/providers.dart';
import '../agenda/agenda_providers.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(authControllerProvider.notifier).bootstrap();
      if (!mounted) return;

      final alarm = ref.read(alarmServiceProvider);
      var ringing = await alarm.findRinging();
      if (!mounted) return;
      if (ringing != null) {
        ref.read(goRouterProvider).go('/alarma', extra: ringing);
        return;
      }

      // Splash más largo y con animaciones (~3.6s).
      const step = Duration(milliseconds: 450);
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(step);
        if (!mounted) return;
        ringing = await alarm.findRinging();
        if (ringing != null) {
          ref.read(goRouterProvider).go('/alarma', extra: ringing);
          return;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.navyDeep,
              AppColors.navy,
              AppColors.royal,
              AppColors.navy,
            ],
            stops: [0.0, 0.35, 0.72, 1.0],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.nightAccent.withValues(alpha: 0.22),
                        blurRadius: 40,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(36),
                    child: Image.asset(
                      'assets/brand/logo.jpg',
                      width: 132,
                      height: 132,
                      fit: BoxFit.cover,
                    ),
                  ),
                )
                    .animate(onPlay: (c) => c.forward())
                    .fadeIn(duration: 800.ms)
                    .scale(
                      begin: const Offset(0.55, 0.55),
                      end: const Offset(1, 1),
                      curve: Curves.easeOutBack,
                      duration: 1200.ms,
                    )
                    .then(delay: 300.ms)
                    .shimmer(
                      duration: 1600.ms,
                      color: AppColors.heroText.withValues(alpha: 0.4),
                    )
                    .then()
                    .scale(
                      begin: const Offset(1, 1),
                      end: const Offset(1.04, 1.04),
                      duration: 1400.ms,
                      curve: Curves.easeInOut,
                    )
                    .then()
                    .scale(
                      begin: const Offset(1.04, 1.04),
                      end: const Offset(1, 1),
                      duration: 1400.ms,
                      curve: Curves.easeInOut,
                    ),
                const SizedBox(height: 28),
                Text(
                  'Bitácora',
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    color: AppColors.heroText,
                  ),
                )
                    .animate()
                    .fadeIn(delay: 400.ms, duration: 700.ms)
                    .slideY(begin: 0.35, end: 0, curve: Curves.easeOutCubic),
                const SizedBox(height: 12),
                Text(
                  'Tu dinero, tu tiempo, tu historia',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Manrope',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.nightText,
                    letterSpacing: 0.2,
                  ),
                )
                    .animate()
                    .fadeIn(delay: 700.ms, duration: 800.ms)
                    .slideY(begin: 0.4, end: 0),
                const SizedBox(height: 40),
                SizedBox(
                  width: 36,
                  height: 36,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AppColors.nightAccent,
                  ),
                ).animate().fadeIn(delay: 1100.ms),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
