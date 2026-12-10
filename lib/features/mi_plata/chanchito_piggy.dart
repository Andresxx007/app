import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../app/theme.dart';
import '../../shared/motion.dart';

/// Chanchito pintado que se llena y, al depositar, deja caer monedas.
class ChanchitoPiggy extends StatelessWidget {
  const ChanchitoPiggy({
    super.key,
    required this.progress,
    this.size = 64,
    this.celebrate = false,
  });

  final double progress;
  final double size;
  final bool celebrate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduce = AppMotion.reduced(context);
    final p = progress.clamp(0.0, 1.0);
    final coinSpace = celebrate && !reduce ? size * 0.42 : 0.0;

    return SizedBox(
      width: size,
      height: size + coinSpace,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          if (celebrate && !reduce) ...[
            for (final coin in _celebrationCoins(size, tokens)) coin,
          ],
          SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _PiggyPainter(
                progress: p,
                body: tokens.income,
                bodyDeep: Color.lerp(tokens.income, tokens.text, 0.22)!,
                snout: tokens.warning,
                slot: tokens.text.withValues(alpha: 0.55),
                eye: tokens.text,
                shine: tokens.cardSurface.withValues(alpha: 0.55),
                fill: tokens.warning,
                ground: tokens.chipFill,
              ),
            )
                .animate(target: celebrate && !reduce ? 1 : 0)
                .scale(
                  begin: const Offset(1, 1),
                  end: const Offset(1.08, 1.08),
                  duration: 340.ms,
                  curve: Curves.easeOutBack,
                )
                .then()
                .scale(
                  begin: const Offset(1.08, 1.08),
                  end: const Offset(1, 1),
                  duration: 260.ms,
                )
                .shake(hz: 3, rotation: 0.02, duration: 420.ms),
          ),
        ],
      ),
    );
  }

  List<Widget> _celebrationCoins(double size, AppTokens tokens) {
    final specs = <(double, double, double, int)>[
      (0.22, -12, size * 0.48, 0),
      (0.48, -4, size * 0.42, 70),
      (0.68, -10, size * 0.5, 130),
    ];
    return [
      for (final s in specs)
        Positioned(
          top: 0,
          left: size * s.$1,
          child: _CoinIcon(
                color: tokens.warning,
                ink: tokens.text,
                light: tokens.cardSurface,
                size: size * 0.2,
              )
              .animate(onPlay: (c) => c.forward())
              .fadeIn(delay: s.$4.ms, duration: 120.ms)
              .moveY(
                begin: s.$2,
                end: s.$3,
                delay: s.$4.ms,
                duration: 560.ms,
                curve: Curves.easeInCubic,
              )
              .rotate(
                begin: -0.2,
                end: 0.55,
                delay: s.$4.ms,
                duration: 560.ms,
              )
              .fadeOut(delay: (s.$4 + 420).ms, duration: 160.ms),
        ),
    ];
  }
}

class _CoinIcon extends StatelessWidget {
  const _CoinIcon({
    required this.color,
    required this.ink,
    required this.light,
    required this.size,
  });

  final Color color;
  final Color ink;
  final Color light;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(color, light, 0.45)!,
            color,
            Color.lerp(color, ink, 0.22)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          'Bs',
          style: TextStyle(
            fontSize: size * 0.32,
            fontWeight: FontWeight.w900,
            color: ink,
          ),
        ),
      ),
    );
  }
}

class _PiggyPainter extends CustomPainter {
  _PiggyPainter({
    required this.progress,
    required this.body,
    required this.bodyDeep,
    required this.snout,
    required this.slot,
    required this.eye,
    required this.shine,
    required this.fill,
    required this.ground,
  });

  final double progress;
  final Color body;
  final Color bodyDeep;
  final Color snout;
  final Color slot;
  final Color eye;
  final Color shine;
  final Color fill;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w * 0.5;
    final cy = h * 0.55;

    // Sombra suave
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, h * 0.92),
        width: w * 0.62,
        height: h * 0.1,
      ),
      Paint()..color = ground.withValues(alpha: 0.9),
    );

    // Cuerpo
    final bodyRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: w * 0.72,
      height: h * 0.58,
    );
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [body, bodyDeep],
      ).createShader(bodyRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.28)),
      bodyPaint,
    );

    // Relleno (plata adentro) según progreso
    if (progress > 0.02) {
      final fillH = bodyRect.height * progress.clamp(0.05, 1.0);
      final fillRect = Rect.fromLTWH(
        bodyRect.left + w * 0.06,
        bodyRect.bottom - fillH - h * 0.04,
        bodyRect.width - w * 0.12,
        fillH,
      );
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectAndRadius(bodyRect.deflate(w * 0.04),
            Radius.circular(w * 0.24)),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(fillRect, Radius.circular(w * 0.08)),
        Paint()..color = fill.withValues(alpha: 0.55),
      );
      // Monedas internas
      final coinPaint = Paint()..color = fill;
      final n = (progress * 5).ceil().clamp(1, 5);
      for (var i = 0; i < n; i++) {
        final dx = bodyRect.left + w * (0.22 + (i % 3) * 0.18);
        final dy = bodyRect.bottom - h * (0.14 + (i ~/ 3) * 0.1 + progress * 0.08);
        canvas.drawCircle(Offset(dx, dy), w * 0.055, coinPaint);
      }
      canvas.restore();
    }

    // Brillo
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - w * 0.12, cy - h * 0.12),
        width: w * 0.22,
        height: h * 0.1,
      ),
      Paint()..color = shine,
    );

    // Orejas
    final earPaint = Paint()..color = bodyDeep;
    final leftEar = Path()
      ..moveTo(cx - w * 0.28, cy - h * 0.18)
      ..quadraticBezierTo(
        cx - w * 0.38,
        cy - h * 0.38,
        cx - w * 0.16,
        cy - h * 0.28,
      )
      ..close();
    final rightEar = Path()
      ..moveTo(cx + w * 0.28, cy - h * 0.18)
      ..quadraticBezierTo(
        cx + w * 0.38,
        cy - h * 0.38,
        cx + w * 0.16,
        cy - h * 0.28,
      )
      ..close();
    canvas.drawPath(leftEar, earPaint);
    canvas.drawPath(rightEar, earPaint);

    // Ranura
    final slotRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, cy - h * 0.16),
        width: w * 0.28,
        height: h * 0.045,
      ),
      Radius.circular(h * 0.02),
    );
    canvas.drawRRect(slotRect, Paint()..color = slot);

    // Hocico
    final snoutCenter = Offset(cx + w * 0.02, cy + h * 0.06);
    canvas.drawOval(
      Rect.fromCenter(
        center: snoutCenter,
        width: w * 0.28,
        height: h * 0.2,
      ),
      Paint()..color = snout,
    );
    canvas.drawCircle(
      snoutCenter.translate(-w * 0.05, 0),
      w * 0.035,
      Paint()..color = bodyDeep.withValues(alpha: 0.55),
    );
    canvas.drawCircle(
      snoutCenter.translate(w * 0.05, 0),
      w * 0.035,
      Paint()..color = bodyDeep.withValues(alpha: 0.55),
    );

    // Ojos
    canvas.drawCircle(
      Offset(cx - w * 0.14, cy - h * 0.02),
      w * 0.04,
      Paint()..color = eye,
    );
    canvas.drawCircle(
      Offset(cx + w * 0.1, cy - h * 0.02),
      w * 0.04,
      Paint()..color = eye,
    );
    canvas.drawCircle(
      Offset(cx - w * 0.13, cy - h * 0.03),
      w * 0.015,
      Paint()..color = shine,
    );
    canvas.drawCircle(
      Offset(cx + w * 0.11, cy - h * 0.03),
      w * 0.015,
      Paint()..color = shine,
    );

    // Patitas
    final legPaint = Paint()..color = bodyDeep;
    for (final lx in [cx - w * 0.22, cx - w * 0.08, cx + w * 0.08, cx + w * 0.22]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(lx, cy + h * 0.28),
            width: w * 0.08,
            height: h * 0.1,
          ),
          Radius.circular(w * 0.04),
        ),
        legPaint,
      );
    }

    // Colita
    final tail = Path()
      ..moveTo(cx - w * 0.36, cy)
      ..quadraticBezierTo(
        cx - w * 0.48,
        cy - h * 0.08,
        cx - w * 0.42,
        cy + h * 0.06,
      )
      ..quadraticBezierTo(
        cx - w * 0.38,
        cy + h * 0.12,
        cx - w * 0.34,
        cy + h * 0.04,
      );
    canvas.drawPath(
      tail,
      Paint()
        ..color = bodyDeep
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.035
        ..strokeCap = StrokeCap.round,
    );

    // Anillo de progreso sutil
    final ring = Paint()
      ..color = fill.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: w * 0.46),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      ring,
    );
  }

  @override
  bool shouldRepaint(covariant _PiggyPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.body != body ||
      oldDelegate.fill != fill;
}

/// Diálogo: monedas cayendo al chanchito.
Future<void> showChanchitoCelebration(
  BuildContext context, {
  required String name,
  required double progress,
  String? amountLabel,
}) {
  final tokens = context.tokens;
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      Future<void>.delayed(const Duration(milliseconds: 1700), () {
        if (ctx.mounted) Navigator.of(ctx).maybePop();
      });
      return AlertDialog(
        backgroundColor: tokens.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ChanchitoPiggy(progress: progress, size: 120, celebrate: true),
            const SizedBox(height: 18),
            Text(
              amountLabel == null
                  ? '¡Moneda al chanchito!'
                  : 'Metiste $amountLabel',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: tokens.text,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.mutedText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    },
  );
}
