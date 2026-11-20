import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import 'data/analytics_repository.dart';
import 'data/investment_repository.dart';
import 'investment_providers.dart';
import 'widgets/chart_palette.dart';

class ReportesScreen extends ConsumerWidget {
  const ReportesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(categorySpendProvider);
    final flows = ref.watch(monthFlowsProvider);
    final portfolio = ref.watch(portfolioHistoryProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final monthLabel =
        DateFormat('MMMM yyyy', 'es_BO').format(DateTime.now());

    return Scaffold(
      appBar: AppBar(title: const Text('Reportes')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(categorySpendProvider);
          ref.invalidate(monthFlowsProvider);
          ref.invalidate(portfolioHistoryProvider);
          ref.invalidate(netWorthProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Text(
              'Entiende a dónde va tu dinero y cómo crece tu patrimonio',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Los gráficos usan tus gastos, ingresos e inversiones en bolivianos.',
              style: TextStyle(
                color: AppColors.inkMutedLight,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),
            _SectionCard(
              dark: dark,
              title: '¿En qué gastas?',
              subtitle: monthLabel[0].toUpperCase() + monthLabel.substring(1),
              icon: Icons.donut_large_rounded,
              child: categories.when(
                loading: () => const _ChartLoader(),
                error: (e, _) => Text('$e'),
                data: (list) {
                  if (list.isEmpty) {
                    return const _EmptyBlock(
                      asset: 'assets/illustrations/empty_charts.jpg',
                      text:
                          'Cuando registres gastos del mes, aquí verás el desglose.',
                    );
                  }
                  return Column(
                    children: [
                      SizedBox(
                        height: 200,
                        child: _CategoryPie(items: list, dark: dark),
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < list.length; i++)
                        _LegendRow(
                          color: ChartPalette.at(i),
                          label: list[i].name,
                          value: Money.format(list[i].amountBob, 'BOB'),
                        ),
                    ],
                  );
                },
              ),
            ).animate().fadeIn().slideY(begin: 0.04, end: 0),
            const SizedBox(height: 14),
            _SectionCard(
              dark: dark,
              title: '¿Entras o sales más?',
              subtitle: 'Ingresos vs gastos · últimos 6 meses',
              icon: Icons.bar_chart_rounded,
              child: flows.when(
                loading: () => const _ChartLoader(),
                error: (e, _) => Text('$e'),
                data: (list) {
                  final hasData = list.any(
                    (m) => m.incomeBob > 0 || m.expenseBob > 0,
                  );
                  if (!hasData) {
                    return const _EmptyBlock(
                      asset: 'assets/illustrations/empty_charts.jpg',
                      text: 'Aún no hay movimientos para comparar meses.',
                    );
                  }
                  return SizedBox(
                    height: 230,
                    child: _FlowBars(items: list, dark: dark),
                  );
                },
              ),
            ).animate().fadeIn(delay: 60.ms),
            const SizedBox(height: 14),
            _SectionCard(
              dark: dark,
              title: 'Cómo van tus inversiones',
              subtitle: 'Valor del portafolio en Bs',
              icon: Icons.show_chart_rounded,
              child: portfolio.when(
                loading: () => const _ChartLoader(),
                error: (e, _) => Text('$e'),
                data: (points) {
                  if (points.length < 2) {
                    return const _EmptyBlock(
                      asset: 'assets/illustrations/empty_investments.jpg',
                      text:
                          'Agrega inversiones y actualiza valores para ver la curva.',
                    );
                  }
                  return SizedBox(
                    height: 220,
                    child: _PortfolioLine(points: points, dark: dark),
                  );
                },
              ),
            ).animate().fadeIn(delay: 120.ms),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.dark,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  final bool dark;
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final accent = dark ? AppColors.teal : AppColors.royal;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF0A3366) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    Text(subtitle,
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _ChartLoader extends StatelessWidget {
  const _ChartLoader();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 160,
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _EmptyBlock extends StatelessWidget {
  const _EmptyBlock({required this.asset, required this.text});

  final String asset;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.asset(
            asset,
            height: 120,
            width: double.infinity,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center),
      ],
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _CategoryPie extends StatelessWidget {
  const _CategoryPie({required this.items, required this.dark});

  final List<CategorySpend> items;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final total = items.fold<int>(0, (s, e) => s + e.amountBob);
    if (total <= 0) return const SizedBox.shrink();

    return PieChart(
      PieChartData(
        sectionsSpace: 2,
        centerSpaceRadius: 46,
        sections: [
          for (var i = 0; i < items.length; i++)
            PieChartSectionData(
              color: ChartPalette.at(i),
              value: items[i].amountBob.toDouble(),
              title: total == 0
                  ? ''
                  : '${((items[i].amountBob / total) * 100).round()}%',
              radius: 52,
              titleStyle: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: dark ? Colors.white : AppColors.navy,
              ),
            ),
        ],
      ),
    );
  }
}

class _FlowBars extends StatelessWidget {
  const _FlowBars({required this.items, required this.dark});

  final List<MonthFlow> items;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final maxV = items
        .expand((m) => [m.incomeBob, m.expenseBob])
        .fold<int>(0, (a, b) => a > b ? a : b)
        .toDouble();
    final top = (maxV / 100).clamp(1.0, 1e12);

    return BarChart(
      BarChartData(
        maxY: top * 1.15,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (v) => FlLine(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              getTitlesWidget: (v, m) => Text(
                v >= 1000 ? '${(v / 1000).toStringAsFixed(0)}k' : v.toStringAsFixed(0),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, m) {
                final i = v.toInt();
                if (i < 0 || i >= items.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    items[i].label,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < items.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 4,
              barRods: [
                BarChartRodData(
                  toY: items[i].incomeBob / 100.0,
                  color: AppColors.income,
                  width: 8,
                  borderRadius: BorderRadius.circular(4),
                ),
                BarChartRodData(
                  toY: items[i].expenseBob / 100.0,
                  color: AppColors.expense,
                  width: 8,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
        ],
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final label = rodIndex == 0 ? 'Ingresos' : 'Gastos';
              return BarTooltipItem(
                '$label\n${rod.toY.toStringAsFixed(2)}',
                const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PortfolioLine extends StatelessWidget {
  const _PortfolioLine({required this.points, required this.dark});

  final List<PortfolioPoint> points;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final spots = [
      for (var i = 0; i < points.length; i++)
        FlSpot(i.toDouble(), points[i].valueBob / 100.0),
    ];
    final minY = spots.map((s) => s.y).reduce((a, b) => a < b ? a : b);
    final maxY = spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    final pad = ((maxY - minY).abs() * 0.12).clamp(1.0, 1e9);

    return LineChart(
      LineChartData(
        minY: minY - pad,
        maxY: maxY + pad,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (v) => FlLine(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 42,
              getTitlesWidget: (v, m) => Text(
                v >= 1000
                    ? '${(v / 1000).toStringAsFixed(0)}k'
                    : v.toStringAsFixed(0),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (v, m) {
                final i = v.round();
                if (i < 0 || i >= points.length) {
                  return const SizedBox.shrink();
                }
                if (points.length > 4 &&
                    i != 0 &&
                    i != points.length - 1 &&
                    i != points.length ~/ 2) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    DateFormat('d/M').format(points[i].date),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: dark ? AppColors.cyan : AppColors.royal,
            barWidth: 3,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  (dark ? AppColors.cyan : AppColors.royal)
                      .withValues(alpha: 0.3),
                  (dark ? AppColors.cyan : AppColors.royal)
                      .withValues(alpha: 0.02),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
