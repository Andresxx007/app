import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Marca propia de Bitácora (cuaderno + brújula). No imita logos bancarios.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 88,
    this.animated = false,
    this.progress = 1,
  });

  final double size;
  final bool animated;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _BrandMarkPainter(progress: progress.clamp(0.0, 1.0)),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  _BrandMarkPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.42;

    final bg = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          AppColors.royal.withValues(alpha: 0.95),
          AppColors.navy,
        ],
      ).createShader(Offset.zero & size);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: size.width, height: size.height),
        Radius.circular(size.width * 0.28),
      ),
      bg,
    );

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.045
      ..color = AppColors.teal.withValues(alpha: 0.35 + 0.65 * progress);
    canvas.drawCircle(center, r * 0.72, ring);

    final needlePaint = Paint()
      ..color = AppColors.cyan
      ..strokeWidth = size.width * 0.055
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final angle = -math.pi / 2 + (1 - progress) * math.pi * 0.35;
    final needleLen = r * 0.55;
    final tip = Offset(
      center.dx + math.cos(angle) * needleLen,
      center.dy + math.sin(angle) * needleLen,
    );
    final tail = Offset(
      center.dx - math.cos(angle) * needleLen * 0.45,
      center.dy - math.sin(angle) * needleLen * 0.45,
    );
    canvas.drawLine(tail, tip, needlePaint);

    final core = Paint()..color = Colors.white.withValues(alpha: 0.95);
    canvas.drawCircle(center, size.width * 0.055, core);

    // Líneas de página (cuaderno)
    final page = Paint()
      ..color = AppColors.teal.withValues(alpha: 0.55 * progress)
      ..strokeWidth = size.width * 0.025
      ..strokeCap = StrokeCap.round;
    final left = size.width * 0.22;
    final right = size.width * 0.42;
    for (var i = 0; i < 3; i++) {
      final y = size.height * (0.58 + i * 0.1);
      canvas.drawLine(Offset(left, y), Offset(right, y), page);
    }
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
