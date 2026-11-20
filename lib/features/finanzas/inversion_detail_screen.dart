import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import 'data/investment_repository.dart';
import 'investment_providers.dart';
import 'providers.dart';

class InversionDetailScreen extends ConsumerWidget {
  const InversionDetailScreen({super.key, required this.investmentId});

  final int investmentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(investmentDetailProvider(investmentId));
    final dark = Theme.of(context).brightness == Brightness.dark;

    return detail.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (view) {
        if (view == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Inversión no encontrada')),
          );
        }
        final inv = view.investment;
        final gain = view.gain;
        final pct = (view.gainRatio * 100);

        return Scaffold(
          appBar: AppBar(
            title: Text(inv.name),
            actions: [
              if (view.isActive)
                IconButton(
                  tooltip: 'Actualizar valor',
                  onPressed: () => _updateValue(context, ref, view),
                  icon: const Icon(Icons.edit_outlined),
                ),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'close') {
                    await _close(context, ref, view);
                  } else if (v == 'delete') {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('¿Eliminar inversión?'),
                        content: const Text(
                          'Se borrarán valuaciones y movimientos ligados '
                          '(los saldos de cuenta se ajustan).',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancelar'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Eliminar'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await ref
                          .read(investmentRepositoryProvider)
                          .deleteInvestment(inv.id);
                      ref.invalidate(investmentsProvider);
                      ref.invalidate(netWorthProvider);
                      ref.invalidate(accountsProvider);
                      ref.invalidate(recentTransactionsProvider);
                      ref.invalidate(monthSummaryProvider);
                      if (context.mounted) context.pop();
                    }
                  }
                },
                itemBuilder: (ctx) => [
                  if (view.isActive)
                    const PopupMenuItem(
                      value: 'close',
                      child: Text('Cerrar / vender'),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Eliminar'),
                  ),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: dark ? const Color(0xFF0A3366) : Colors.white,
                  border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .outline
                        .withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: (view.isCrypto
                                  ? const Color(0xFFF7931A)
                                  : AppColors.teal)
                              .withValues(alpha: 0.15),
                          child: Icon(
                            view.isCrypto
                                ? Icons.currency_bitcoin_rounded
                                : Icons.show_chart_rounded,
                            color: view.isCrypto
                                ? const Color(0xFFF7931A)
                                : AppColors.teal,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                view.isCrypto
                                    ? (inv.symbol ?? 'CRYPTO')
                                    : 'Inversión simple',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              if (inv.quantity != null)
                                Text(
                                  'Cantidad: ${inv.quantity}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (view.isActive
                                    ? AppColors.income
                                    : AppColors.inkMutedLight)
                                .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            view.isActive ? 'Activa' : 'Cerrada',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: view.isActive
                                  ? AppColors.income
                                  : AppColors.inkMutedLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      Money.format(view.displayValue, inv.currency),
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${gain >= 0 ? '+' : '−'}${Money.format(gain.abs(), inv.currency)}'
                      '  ·  ${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: gain >= 0 ? AppColors.income : AppColors.expense,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      view.kindLabel,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.tealDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Invertido ${Money.format(inv.amountInvested, inv.currency)}'
                      ' · desde ${DateFormat('d MMM y', 'es_BO').format(inv.startDate.toLocal())}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ).animate().fadeIn().slideY(begin: 0.04, end: 0),
              const SizedBox(height: 22),
              Text('Evolución',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              SizedBox(
                height: 220,
                child: view.valuations.length < 2
                    ? _ChartEmpty(
                        message:
                            'Actualiza el valor al menos una vez para ver la curva.',
                      )
                    : _ValueLineChart(valuations: view.valuations, dark: dark),
              ),
              if (view.isActive) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => _updateValue(context, ref, view),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Actualizar valor actual'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _updateValue(
    BuildContext context,
    WidgetRef ref,
    InvestmentView view,
  ) async {
    final inv = view.investment;
    final controller = TextEditingController(
      text: (inv.currentValue / 100).toStringAsFixed(2).replaceAll('.', ','),
    );
    final qty = TextEditingController(
      text: inv.quantity?.toString() ?? '',
    );
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Nuevo valor', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              AmountField(
                controller: controller,
                label: 'Valor actual',
                currencyHint: inv.currency == 'USD' ? 'USD' : 'Bs',
              ),
              if (view.isCrypto) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: qty,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Cantidad (opcional)',
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Guardar valuación'),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(investmentRepositoryProvider).updateValue(
            investmentId: inv.id,
            newValue: Money.parse(controller.text),
            quantity: qty.text.trim().isEmpty
                ? null
                : double.tryParse(qty.text.trim().replaceAll(',', '.')),
          );
      ref.invalidate(investmentsProvider);
      ref.invalidate(investmentDetailProvider(inv.id));
      ref.invalidate(netWorthProvider);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Monto inválido')),
        );
      }
    }
  }

  Future<void> _close(
    BuildContext context,
    WidgetRef ref,
    InvestmentView view,
  ) async {
    final inv = view.investment;
    final price = TextEditingController(
      text: (inv.currentValue / 100).toStringAsFixed(2).replaceAll('.', ','),
    );
    final accounts = await ref.read(accountsProvider.future);
    final filtered =
        accounts.where((b) => b.account.currency == inv.currency).toList();
    int? accountId = filtered.isEmpty ? null : filtered.first.account.id;
    var touch = filtered.isNotEmpty;
    if (!context.mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: Text('Vender ${inv.name}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AmountField(
                    controller: price,
                    label: 'Valor de venta',
                    currencyHint: inv.currency == 'USD' ? 'USD' : 'Bs',
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Depositar en cuenta'),
                    value: touch,
                    onChanged: filtered.isEmpty
                        ? null
                        : (v) => setLocal(() => touch = v),
                  ),
                  if (touch && filtered.isNotEmpty)
                    DropdownButtonFormField<int>(
                      // ignore: deprecated_member_use
                      value: accountId,
                      items: [
                        for (final b in filtered)
                          DropdownMenuItem(
                            value: b.account.id,
                            child: Text(b.account.name),
                          ),
                      ],
                      onChanged: (v) => setLocal(() => accountId = v),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Cerrar'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(investmentRepositoryProvider).closeInvestment(
            investmentId: inv.id,
            sellValue: Money.parse(price.text),
            accountId: touch ? accountId : null,
            touchAccount: touch && accountId != null,
          );
      ref.invalidate(investmentsProvider);
      ref.invalidate(investmentDetailProvider(inv.id));
      ref.invalidate(netWorthProvider);
      ref.invalidate(accountsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(monthSummaryProvider);
      if (context.mounted) context.pop();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo cerrar')),
        );
      }
    }
  }
}

class _ChartEmpty extends StatelessWidget {
  const _ChartEmpty({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.45),
        ),
      ),
      child: Text(message, textAlign: TextAlign.center),
    );
  }
}

class _ValueLineChart extends StatelessWidget {
  const _ValueLineChart({required this.valuations, required this.dark});

  final List<InvestmentValuation> valuations;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[];
    for (var i = 0; i < valuations.length; i++) {
      spots.add(FlSpot(i.toDouble(), valuations[i].value / 100.0));
    }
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
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.35),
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
                v.toStringAsFixed(0),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              getTitlesWidget: (v, m) {
                final i = v.round();
                if (i < 0 || i >= valuations.length) {
                  return const SizedBox.shrink();
                }
                if (valuations.length > 4 &&
                    i != 0 &&
                    i != valuations.length - 1 &&
                    i != valuations.length ~/ 2) {
                  return const SizedBox.shrink();
                }
                final d = valuations[i].date.toLocal();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    DateFormat('d/M').format(d),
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
            color: dark ? AppColors.cyan : AppColors.teal,
            barWidth: 3,
            dotData: FlDotData(
              show: true,
              getDotPainter: (s, p, b, i) => FlDotCirclePainter(
                radius: 3.5,
                color: dark ? AppColors.cyan : AppColors.teal,
                strokeWidth: 0,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  (dark ? AppColors.cyan : AppColors.teal)
                      .withValues(alpha: 0.28),
                  (dark ? AppColors.cyan : AppColors.teal)
                      .withValues(alpha: 0.02),
                ],
              ),
            ),
          ),
        ],
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  s.y.toStringAsFixed(2),
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
