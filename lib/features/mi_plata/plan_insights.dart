import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../core/money/month_plan_math.dart';
import '../finanzas/budget_providers.dart';
import 'data/month_plan_repository.dart';
import 'mi_plata_providers.dart';

/// Camino del sueldo + proyección + cierre, debajo de los sobres.
class PlanInsights extends ConsumerWidget {
  const PlanInsights({super.key, required this.view});

  final MonthPlanView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!view.hasPlan) return const SizedBox.shrink();
    final tokens = context.tokens;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Text(
          'Camino del sueldo',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: tokens.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Plan al lado de lo real. Sin juicios.',
          style: TextStyle(color: tokens.mutedText, fontSize: 13),
        ),
        const SizedBox(height: 10),
        _SalaryPath(view: view),
        const SizedBox(height: 20),
        Text(
          'Proyección',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            color: tokens.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Basado en lo que anotaste.',
          style: TextStyle(color: tokens.mutedText, fontSize: 13),
        ),
        const SizedBox(height: 10),
        _ProjectionBlock(view: view),
        const SizedBox(height: 20),
        _CloseMonthCard(view: view),
      ],
    );
  }
}

class _SalaryPath extends StatelessWidget {
  const _SalaryPath({required this.view});
  final MonthPlanView view;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final income = view.breakdown.incomeReceivedCents;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cobraste ${Money.format(income, 'BOB')}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: tokens.text,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 12),
          for (final e in view.envelopes) ...[
            _PathRow(envelope: e),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _PathRow extends StatelessWidget {
  const _PathRow({required this.envelope});
  final EnvelopeView envelope;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final e = envelope;
    final ratio = e.ratio.clamp(0.0, 1.0);
    final status = e.kind == EnvelopeKind.savings
        ? (e.spentCents >= e.plannedCents && e.plannedCents > 0
            ? 'depositado'
            : 'apartado ${Money.format(e.spentCents, 'BOB')}')
        : (e.remainingCents <= 0 && e.plannedCents > 0
            ? 'pagado'
            : 'gastado ${Money.format(e.spentCents, 'BOB')}');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.subdirectory_arrow_right_rounded,
                size: 18, color: tokens.mutedText),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                e.row.name,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: tokens.text,
                ),
              ),
            ),
            Text(
              Money.format(e.plannedCents, 'BOB'),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: tokens.text,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: tokens.chipFill,
            color: e.over ? tokens.expense : tokens.accent,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          e.over
              ? 'Planeaste ${Money.format(e.plannedCents, 'BOB')} y gastaste ${Money.format(e.spentCents, 'BOB')}'
              : status,
          style: TextStyle(
            color: e.over ? tokens.expense : tokens.mutedText,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ProjectionBlock extends ConsumerWidget {
  const _ProjectionBlock({required this.view});
  final MonthPlanView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    return FutureBuilder<CashProjection>(
      future: ref.read(monthPlanRepositoryProvider).projectMonth(view),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final p = snap.data!;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.cardSurface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: p.hasSqueeze
                  ? tokens.warning.withValues(alpha: 0.45)
                  : tokens.cardBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MiniChart(projection: p),
              const SizedBox(height: 12),
              if (p.hasSqueeze)
                Text(
                  squeezePhrase(p),
                  style: TextStyle(
                    color: tokens.text,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                )
              else
                Text(
                  'No se ve un día de aprieto este mes con lo anotado. '
                  'Saldo mínimo proyectado: ${Money.format(p.minBalanceCents, 'BOB')}.',
                  style: TextStyle(
                    color: tokens.mutedText,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ..._upcomingOutRows(tokens, p),
            ],
          ),
        );
      },
    );
  }
}

/// Próximas salidas anotadas (fiados, documentos, fijos, préstamos).
List<Widget> _upcomingOutRows(AppTokens tokens, CashProjection p) {
  final outs = <CashFlowEvent>[];
  for (final d in p.days) {
    for (final e in d.events) {
      if (e.isOut && e.cents > 0) outs.add(e);
    }
  }
  if (outs.isEmpty) return const [];
  outs.sort((a, b) => a.day.compareTo(b.day));
  final shown = outs.take(6).toList();
  return [
    const SizedBox(height: 14),
    Text(
      'Próximas salidas anotadas',
      style: TextStyle(
        fontWeight: FontWeight.w800,
        color: tokens.text,
        fontSize: 13.5,
      ),
    ),
    const SizedBox(height: 6),
    for (final e in shown)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Text(
                '${e.day.day}'.padLeft(2, '0'),
                style: TextStyle(
                  color: tokens.mutedText,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Expanded(
              child: Text(
                e.label,
                style: TextStyle(color: tokens.text, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              Money.format(e.cents, 'BOB'),
              style: TextStyle(
                color: tokens.expense,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    if (outs.length > shown.length)
      Text(
        '+${outs.length - shown.length} más este mes',
        style: TextStyle(color: tokens.mutedText, fontSize: 12.5),
      ),
  ];
}

class _MiniChart extends StatelessWidget {
  const _MiniChart({required this.projection});
  final CashProjection projection;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final days = projection.days;
    if (days.isEmpty) return const SizedBox.shrink();

    var maxBal = 1;
    var minBal = 0;
    for (final d in days) {
      if (d.balanceCents > maxBal) maxBal = d.balanceCents;
      if (d.balanceCents < minBal) minBal = d.balanceCents;
    }
    final span = (maxBal - minBal).clamp(1, 1 << 62);

    return SizedBox(
      height: 88,
      child: CustomPaint(
        painter: _ProjectionPainter(
          days: days,
          minBal: minBal,
          span: span,
          line: tokens.accent,
          fill: tokens.accent.withValues(alpha: 0.12),
          squeeze: tokens.warning,
          zero: tokens.cardBorder,
          squeezeDay: projection.squeezeDay,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _ProjectionPainter extends CustomPainter {
  _ProjectionPainter({
    required this.days,
    required this.minBal,
    required this.span,
    required this.line,
    required this.fill,
    required this.squeeze,
    required this.zero,
    this.squeezeDay,
  });

  final List<ProjectedDay> days;
  final int minBal;
  final int span;
  final Color line;
  final Color fill;
  final Color squeeze;
  final Color zero;
  final DateTime? squeezeDay;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    final path = Path();
    final fillPath = Path();
    Offset? squeezeAt;

    for (var i = 0; i < days.length; i++) {
      final d = days[i];
      final x = days.length == 1
          ? size.width / 2
          : i * size.width / (days.length - 1);
      final yNorm = (d.balanceCents - minBal) / span;
      final y = size.height - (yNorm * size.height);
      final pt = Offset(x, y);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
        fillPath.moveTo(pt.dx, size.height);
        fillPath.lineTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
        fillPath.lineTo(pt.dx, pt.dy);
      }
      if (squeezeDay != null &&
          d.day.year == squeezeDay!.year &&
          d.day.month == squeezeDay!.month &&
          d.day.day == squeezeDay!.day) {
        squeezeAt = pt;
      }
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    // Línea de cero.
    final zeroY = size.height - ((0 - minBal) / span) * size.height;
    canvas.drawLine(
      Offset(0, zeroY),
      Offset(size.width, zeroY),
      Paint()
        ..color = zero
        ..strokeWidth = 1,
    );

    canvas.drawPath(fillPath, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    if (squeezeAt != null) {
      canvas.drawCircle(squeezeAt, 5, Paint()..color = squeeze);
    }
  }

  @override
  bool shouldRepaint(covariant _ProjectionPainter old) =>
      old.days != days || old.squeezeDay != squeezeDay;
}

class _CloseMonthCard extends ConsumerWidget {
  const _CloseMonthCard({required this.view});
  final MonthPlanView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    if (view.plan.status == 'closed') {
      return _Hint(
        icon: Icons.check_circle_outline,
        text: 'Este mes ya está cerrado. El plan del siguiente quedó propuesto.',
      );
    }

    final now = DateTime.now();
    final lastDay = DateTime(now.year, now.month + 1, 0).day;
    final nearEnd = now.day >= lastDay - 2;
    final surplus = view.envelopes
        .where((e) => e.kind == EnvelopeKind.variable && e.remainingCents > 0)
        .fold<int>(0, (s, e) => s + e.remainingCents);

    if (!nearEnd && surplus <= 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cierre del mes',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: tokens.text,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            surplus > 0
                ? 'Te sobraron ${Money.format(surplus, 'BOB')} en sobres para gastar. '
                    '¿Los pasas a un chanchito?'
                : 'Puedes cerrar el mes y armar la propuesta del siguiente.',
            style: TextStyle(color: tokens.mutedText, height: 1.35),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _close(context, ref, surplus),
            child: Text(surplus > 0 ? 'Cerrar y pasar sobrantes' : 'Cerrar mes'),
          ),
          if (surplus > 0)
            TextButton(
              onPressed: () => _close(context, ref, 0, skipChanchito: true),
              child: const Text('Cerrar sin pasar al chanchito'),
            ),
        ],
      ),
    );
  }

  Future<void> _close(
    BuildContext context,
    WidgetRef ref,
    int surplus, {
    bool skipChanchito = false,
  }) async {
    int? purchaseId;
    if (!skipChanchito && surplus > 0) {
      final goals = await ref.read(piggyPocketsProvider.future);
      final open = goals
          .where((g) => g.purchase.status == 'planned' && g.purchase.currency == 'BOB')
          .toList();
      if (open.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No hay chanchito. Crea uno en Ahorros o cierra sin pasar sobrantes.',
              ),
            ),
          );
        }
        return;
      }
      if (!context.mounted) return;
      purchaseId = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        builder: (ctx) {
          final t = ctx.tokens;
          return ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Text(
                  '¿A qué chanchito?',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: t.text,
                  ),
                ),
              ),
              for (final g in open)
                ListTile(
                  title: Text(g.purchase.name),
                  subtitle: Text(
                    g.purchase.targetPrice > 0
                        ? '${Money.format(g.purchase.savedSoFar, 'BOB')} / '
                            '${Money.format(g.purchase.targetPrice, 'BOB')}'
                        : Money.format(g.purchase.savedSoFar, 'BOB'),
                  ),
                  onTap: () => Navigator.pop(ctx, g.purchase.id),
                ),
            ],
          );
        },
      );
      if (purchaseId == null) return;
    }

    await ref.read(monthPlanRepositoryProvider).closeMonth(
          view: view,
          chanchitoPurchaseId: purchaseId,
        );
    ref.invalidate(monthPlanProvider);
    ref.invalidate(piggyPocketsProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            purchaseId != null
                ? 'Te sobraron ${Money.format(surplus, 'BOB')}. Pasados al chanchito.'
                : 'Mes cerrado. El plan del siguiente quedó propuesto.',
          ),
        ),
      );
    }
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: tokens.income),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: tokens.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
