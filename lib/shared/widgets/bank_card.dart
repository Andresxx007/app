import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/money/bank_templates.dart';

/// Tarjeta visual inspirada en bancos/billeteras bolivianas (colores y estilo).
class BankCardVisual extends StatelessWidget {
  const BankCardVisual({
    super.key,
    required this.template,
    this.name,
    this.lastFour,
    this.currency = 'BOB',
    this.balanceLabel,
    this.selected = false,
    this.compact = false,
    this.onTap,
  });

  final BankTemplate template;
  final String? name;
  final String? lastFour;
  final String currency;
  final String? balanceLabel;
  final bool selected;
  final bool compact;
  final VoidCallback? onTap;

  Color get _fg => template.darkText ? template.accent : Colors.white;

  @override
  Widget build(BuildContext context) {
    final title = (name == null || name!.trim().isEmpty)
        ? template.label
        : name!.trim();
    final digits = (lastFour == null || lastFour!.trim().isEmpty)
        ? '••••'
        : lastFour!.trim();
    final width = compact ? 188.0 : double.infinity;
    final height = compact ? 118.0 : 196.0;
    final radius = compact ? 18.0 : 22.0;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: selected
            ? Border.all(color: AppColors.cyan, width: 2.6)
            : (template.darkText
                ? Border.all(color: const Color(0xFFD0D7E8), width: 1)
                : null),
        boxShadow: [
          BoxShadow(
            color: template.colorB.withValues(alpha: selected ? 0.42 : 0.22),
            blurRadius: selected ? 18 : 12,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: BankCardBgPainter(template),
            ),
            Padding(
              padding: EdgeInsets.all(compact ? 12 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _BrandMark(
                        template: template,
                        compact: compact,
                        fg: _fg,
                        displayName: title,
                      ),
                      const Spacer(),
                      if (selected)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _fg.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            'Elegida',
                            style: TextStyle(
                              color: _fg,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        )
                      else
                        Text(
                          currency == 'USD' ? 'USD' : 'Bs',
                          style: TextStyle(
                            color: _fg.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w700,
                            fontSize: compact ? 11 : 13,
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  if (!compact && template.type == 'bank') ...[
                    Row(
                      children: [
                        _ChipMock(dark: template.darkText),
                        const SizedBox(width: 10),
                        Icon(
                          Icons.contactless_rounded,
                          color: _fg.withValues(alpha: 0.9),
                          size: 22,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  // En personalizadas el nombre ya va en la marca superior.
                  if (!template.customizable) ...[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'Manrope',
                        color: _fg,
                        fontWeight: FontWeight.w800,
                        fontSize: compact ? 14 : 18,
                      ),
                    ),
                    SizedBox(height: compact ? 4 : 8),
                  ],
                  if (template.type == 'bank')
                    Text(
                      '••••  ••••  ••••  $digits',
                      style: TextStyle(fontFamily: 'Manrope',
                        color: _fg,
                        fontWeight: FontWeight.w700,
                        letterSpacing: compact ? 0.4 : 1.1,
                        fontSize: compact ? 12 : 15,
                      ),
                    )
                  else
                    Text(
                      balanceLabel ??
                          (template.type == 'cash'
                              ? 'Efectivo'
                              : (template.customizable
                                  ? 'Billetera'
                                  : template.label)),
                      style: TextStyle(
                        color: _fg.withValues(alpha: 0.88),
                        fontWeight: FontWeight.w600,
                        fontSize: compact ? 11 : 14,
                      ),
                    ),
                  if (!compact && balanceLabel != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      balanceLabel!,
                      style: TextStyle(fontFamily: 'Manrope',
                        color: _fg,
                        fontWeight: FontWeight.w600,
                        fontSize: 22,
                      ),
                    ),
                  ],
                  if (!compact && template.type == 'bank') ...[
                    const Spacer(),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: Text(
                        'DÉBITO',
                        style: TextStyle(
                          color: _fg.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: card,
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({
    required this.template,
    required this.compact,
    required this.fg,
    required this.displayName,
  });

  final BankTemplate template;
  final bool compact;
  final Color fg;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontFamily: 'Manrope',
      color: fg,
      fontWeight: FontWeight.w900,
      fontSize: compact ? 13 : 16,
      letterSpacing: template.style == CardStyle.yape ? 0.2 : 0.4,
    );

    // Personalizadas: el nombre de la cuenta es la marca.
    if (template.customizable) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(template.icon, color: fg, size: compact ? 18 : 22),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: compact ? 100 : 180),
            child: Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
        ],
      );
    }

    switch (template.style) {
      case CardStyle.yape:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: template.accent,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                'Bs',
                style: TextStyle(
                  color: template.colorA,
                  fontWeight: FontWeight.w900,
                  fontSize: compact ? 10 : 11,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text('yape', style: style.copyWith(fontStyle: FontStyle.italic)),
          ],
        );
      case CardStyle.yolo:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('yolo', style: style.copyWith(height: 1)),
            Text(
              'pago',
              style: style.copyWith(
                fontSize: compact ? 10 : 12,
                fontWeight: FontWeight.w600,
                height: 1,
              ),
            ),
          ],
        );
      case CardStyle.altoke:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('altoke', style: style),
            Container(
              margin: const EdgeInsets.only(top: 2),
              width: compact ? 28 : 36,
              height: 4,
              decoration: BoxDecoration(
                color: template.accent,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ],
        );
      case CardStyle.bisa:
        return Text('banco bisa', style: style);
      case CardStyle.economico:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Banco',
              style: style.copyWith(
                fontSize: compact ? 10 : 12,
                fontWeight: FontWeight.w600,
                height: 1,
              ),
            ),
            Text(
              'ECONÓMICO',
              style: style.copyWith(height: 1.05, letterSpacing: 0.6),
            ),
          ],
        );
      case CardStyle.tigo:
        return Text('Tigo Money', style: style);
      default:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(template.icon, color: fg, size: compact ? 18 : 22),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: compact ? 90 : 160),
              child: Text(
                template.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        );
    }
  }
}

class _ChipMock extends StatelessWidget {
  const _ChipMock({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 32,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: LinearGradient(
          colors: dark
              ? [const Color(0xFFD7B56D), const Color(0xFFB8943A)]
              : [Colors.amber.shade200, Colors.amber.shade600],
        ),
        border: Border.all(
          color: Colors.black.withValues(alpha: 0.12),
        ),
      ),
    );
  }
}

class BankCardBgPainter extends CustomPainter {
  BankCardBgPainter(this.template);

  final BankTemplate template;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [template.colorA, template.colorB],
      ).createShader(rect);
    canvas.drawRect(rect, base);

    switch (template.style) {
      case CardStyle.bnb:
        _paintLeaves(canvas, size);
      case CardStyle.bcp:
        _paintBcpX(canvas, size);
      case CardStyle.union:
        _paintUnionToucanHint(canvas, size);
      case CardStyle.mercantil:
        _paintCubes(canvas, size, template.accent);
      case CardStyle.bancosol:
        _paintWave(canvas, size, Colors.white.withValues(alpha: 0.12));
        _paintSun(canvas, size, template.accent);
      case CardStyle.ganadero:
        _paintStripes(canvas, size, template.accent.withValues(alpha: 0.35));
      case CardStyle.fassil:
        _paintWavesLayered(canvas, size);
      case CardStyle.yolo:
        _paintBottomArc(canvas, size, template.accent);
      case CardStyle.altoke:
        _paintSoftCircles(canvas, size, Colors.white.withValues(alpha: 0.12));
      case CardStyle.yape:
        _paintSoftCircles(canvas, size, Colors.white.withValues(alpha: 0.08));
      case CardStyle.bisa:
        // white card — light accent wash
        final wash = Paint()
          ..color = const Color(0xFF001C71).withValues(alpha: 0.04);
        canvas.drawCircle(Offset(size.width * 0.85, size.height * 0.2), 48, wash);
      case CardStyle.economico:
        _paintEconomicoSwoops(canvas, size);
      case CardStyle.tigo:
        _paintSoftCircles(canvas, size, Colors.white.withValues(alpha: 0.12));
        _paintBottomArc(
          canvas,
          size,
          template.accent.withValues(alpha: 0.35),
        );
      case CardStyle.cash:
      case CardStyle.otroBanco:
      case CardStyle.qr:
      case CardStyle.otraWallet:
        _paintSoftCircles(canvas, size, Colors.white.withValues(alpha: 0.1));
    }
  }

  void _paintEconomicoSwoops(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = Colors.white.withValues(alpha: 0.22);
    for (var i = 0; i < 6; i++) {
      final path = Path()
        ..moveTo(size.width * 0.55, size.height * (0.28 + i * 0.07))
        ..quadraticBezierTo(
          size.width * 0.78,
          size.height * (0.42 + i * 0.08),
          size.width * 1.02,
          size.height * (0.55 + i * 0.06),
        );
      canvas.drawPath(path, paint);
    }
  }

  void _paintLeaves(Canvas canvas, Size size) {
    final colors = [
      const Color(0xFFE91E63).withValues(alpha: 0.55),
      const Color(0xFF00BCD4).withValues(alpha: 0.45),
      const Color(0xFFCDDC39).withValues(alpha: 0.5),
      const Color(0xFF7B1FA2).withValues(alpha: 0.4),
      const Color(0xFFFFEB3B).withValues(alpha: 0.35),
    ];
    final rnd = math.Random(7);
    for (var i = 0; i < 18; i++) {
      final cx = rnd.nextDouble() * size.width;
      final cy = rnd.nextDouble() * size.height;
      final path = Path()
        ..moveTo(cx, cy - 18)
        ..quadraticBezierTo(cx + 14, cy, cx, cy + 18)
        ..quadraticBezierTo(cx - 14, cy, cx, cy - 18)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = colors[i % colors.length],
      );
    }
  }

  void _paintBcpX(Canvas canvas, Size size) {
    final orange = Paint()
      ..color = template.accent.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.height * 0.22
      ..strokeCap = StrokeCap.round;
    final cyan = Paint()
      ..color = const Color(0xFF4FC3F7).withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.height * 0.18
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(-10, size.height * 0.85),
      Offset(size.width * 1.05, size.height * 0.15),
      orange,
    );
    canvas.drawLine(
      Offset(-10, size.height * 0.2),
      Offset(size.width * 1.05, size.height * 0.9),
      cyan,
    );
  }

  void _paintUnionToucanHint(Canvas canvas, Size size) {
    final beak = Path()
      ..moveTo(size.width * 0.62, size.height * 0.28)
      ..quadraticBezierTo(
        size.width * 0.92,
        size.height * 0.35,
        size.width * 0.78,
        size.height * 0.62,
      )
      ..quadraticBezierTo(
        size.width * 0.7,
        size.height * 0.48,
        size.width * 0.62,
        size.height * 0.42,
      )
      ..close();
    canvas.drawPath(beak, Paint()..color = template.accent.withValues(alpha: 0.85));
    canvas.drawCircle(
      Offset(size.width * 0.58, size.height * 0.38),
      18,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
    canvas.drawCircle(
      Offset(size.width * 0.6, size.height * 0.36),
      4,
      Paint()..color = template.colorB,
    );
  }

  void _paintCubes(Canvas canvas, Size size, Color accent) {
    final paint = Paint()..color = accent.withValues(alpha: 0.18);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 6; col++) {
        final x = size.width * 0.35 + col * 28.0 - row * 8;
        final y = 8.0 + row * 26;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, 22, 22),
            const Radius.circular(4),
          ),
          paint,
        );
      }
    }
  }

  void _paintWave(Canvas canvas, Size size, Color color) {
    final path = Path()
      ..moveTo(0, size.height * 0.55)
      ..quadraticBezierTo(
        size.width * 0.35,
        size.height * 0.35,
        size.width * 0.55,
        size.height * 0.58,
      )
      ..quadraticBezierTo(
        size.width * 0.8,
        size.height * 0.82,
        size.width,
        size.height * 0.5,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _paintSun(Canvas canvas, Size size, Color color) {
    canvas.drawCircle(
      Offset(size.width * 0.86, size.height * 0.78),
      16,
      Paint()..color = color.withValues(alpha: 0.95),
    );
  }

  void _paintStripes(Canvas canvas, Size size, Color color) {
    final paint = Paint()..color = color;
    for (var i = 0; i < 7; i++) {
      final path = Path()
        ..moveTo(size.width * 0.35 + i * 18, size.height + 10)
        ..lineTo(size.width * 0.55 + i * 18, -10)
        ..lineTo(size.width * 0.68 + i * 18, -10)
        ..lineTo(size.width * 0.48 + i * 18, size.height + 10)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  void _paintWavesLayered(Canvas canvas, Size size) {
    _paintWave(canvas, size, Colors.white.withValues(alpha: 0.1));
    final path = Path()
      ..moveTo(0, size.height * 0.7)
      ..quadraticBezierTo(
        size.width * 0.4,
        size.height * 0.55,
        size.width,
        size.height * 0.75,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = const Color(0xFF00E5FF).withValues(alpha: 0.2),
    );
  }

  void _paintBottomArc(Canvas canvas, Size size, Color color) {
    final path = Path()
      ..moveTo(0, size.height)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height * 0.72,
        size.width,
        size.height,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _paintSoftCircles(Canvas canvas, Size size, Color color) {
    canvas.drawCircle(
      Offset(size.width * 0.9, size.height * 0.1),
      size.width * 0.28,
      Paint()..color = color,
    );
    canvas.drawCircle(
      Offset(size.width * 0.05, size.height * 0.95),
      size.width * 0.35,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant BankCardBgPainter oldDelegate) =>
      oldDelegate.template.code != template.code ||
      oldDelegate.template.colorA != template.colorA ||
      oldDelegate.template.colorB != template.colorB ||
      oldDelegate.template.style != template.style;
}
