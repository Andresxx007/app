import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../dolares/fx_unrealized.dart';
import '../../shared/widgets/responsive.dart';
import '../../shared/widgets/section_search_bar.dart';
import 'data/investment_repository.dart';
import 'investment_providers.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class InversionesScreen extends ConsumerStatefulWidget {
  const InversionesScreen({super.key});

  @override
  ConsumerState<InversionesScreen> createState() => _InversionesScreenState();
}

class _InversionesScreenState extends ConsumerState<InversionesScreen> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final investments = ref.watch(investmentsProvider);
    final netWorth = ref.watch(netWorthProvider);
    final rates = ref.watch(fxRatesProvider);
    final prefs = ref.watch(financePrefsProvider);
    final tokens = context.tokens;
    final q = _query.text.trim().toLowerCase();

    final rateE4 = rates.maybeWhen(
      data: (r) => r.activeE4(prefs.fxKind),
      orElse: () => 0,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Inversiones')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/inversiones/nueva');
          ref.invalidate(investmentsProvider);
          ref.invalidate(netWorthProvider);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva'),
      ),
      body: investments.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          if (list.isEmpty) {
            return _Empty(onAdd: () => context.push('/inversiones/nueva'));
          }

          final filtered = q.isEmpty
              ? list
              : list
                  .where((v) =>
                      v.investment.name.toLowerCase().contains(q) ||
                      (v.investment.symbol ?? '').toLowerCase().contains(q) ||
                      v.kindLabel.toLowerCase().contains(q))
                  .toList();

          int portfolioBob = 0;
          int investedBob = 0;
          for (final v in filtered) {
            portfolioBob += Money.convert(
              v.displayValue,
              v.investment.currency,
              'BOB',
              rateE4,
            );
            investedBob += Money.convert(
              v.investment.amountInvested,
              v.investment.currency,
              'BOB',
              rateE4,
            );
          }
          final gain = portfolioBob - investedBob;

          return ListView(
            padding: ScreenPad.paddingOf(context, bottom: 100),
            children: [
              SectionSearchBar(
                controller: _query,
                hint: 'Buscar inversión…',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              netWorth.when(
                loading: () => const SizedBox.shrink(),
                error: (e, st) => const SizedBox.shrink(),
                data: (nw) => _NetWorthCard(
                  snapshot: nw,
                  second: ref.watch(netWorthSecondProvider).asData?.value,
                  fx: ref.watch(fxUnrealizedProvider),
                )
                    .animate()
                    .fadeIn()
                    .slideY(begin: 0.05, end: 0),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      label: 'Portafolio',
                      value: Money.format(portfolioBob, 'BOB'),
                      icon: Icons.pie_chart_rounded,
                      color: tokens.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MiniStat(
                      label: gain >= 0 ? 'Ganancia' : 'Pérdida',
                      value: Money.format(gain.abs(), 'BOB'),
                      icon: gain >= 0
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      color: gain >= 0 ? tokens.income : tokens.expense,
                    ),
                  ),
                ],
              ).animate().fadeIn(delay: 60.ms),
              const SizedBox(height: 22),
              Text('Activos', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: Text('Ninguna inversión coincide')),
                ),
              for (var i = 0; i < filtered.length; i++)
                _InvestmentTile(
                  view: filtered[i],
                  onTap: () => context
                      .push('/inversiones/${filtered[i].investment.id}'),
                )
                    .animate()
                    .fadeIn(delay: (50 * i).ms)
                    .slideX(begin: 0.04, end: 0),
            ],
          );
        },
      ),
    );
  }
}

class _NetWorthCard extends StatelessWidget {
  const _NetWorthCard({required this.snapshot, this.second, this.fx});

  final NetWorthSnapshot snapshot;

  /// Patrimonio con el otro tipo de cambio (solo si difiere más de 2 %).
  final ({String label, int rateE4, int totalBob})? second;

  /// Ganancia no realizada por el cambio del dólar (solo si hay libro y cambio).
  final FxUnrealized? fx;

  @override
  Widget build(BuildContext context) {
    final total = snapshot.totalBob;
    final positive = total >= 0;
    final night = AppTokens.dark();

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: context.tokens.heroGradient,
        ),
        boxShadow: context.tokens.cardShadows,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.heroText.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.account_balance_rounded,
                  color: AppColors.heroText,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Patrimonio neto',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppColors.heroText,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    Text(
                      'Lo que tienes menos lo que debes',
                      style: TextStyle(
                        color: AppColors.heroMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            Money.format(total.abs(), 'BOB'),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: AppColors.heroText,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            positive
                ? 'Estás en positivo (en bolivianos)'
                : 'Debes más de lo que tienes (en bolivianos)',
            style: TextStyle(
              color: positive ? night.income : night.expense,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
          if (second != null) ...[
            const SizedBox(height: 4),
            Text(
              'Con el cambio ${second!.label} (Bs ${Money.formatRate(second!.rateE4)}): '
              '${Money.format(second!.totalBob.abs(), 'BOB')}',
              style: const TextStyle(
                color: AppColors.heroMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (fx != null && !fx!.coversAccounts) ...[
            const SizedBox(height: 10),
            Text(
              fxCoverageNote(fx!),
              key: const ValueKey('nw-fx-coverage'),
              style: const TextStyle(
                color: AppColors.heroMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (fx != null && fx!.coversAccounts) ...[
            const SizedBox(height: 10),
            Text(
              fxUnrealizedLabel(fx!),
              key: const ValueKey('nw-fx-gain'),
              style: TextStyle(
                color: fx!.gainBobCents >= 0 ? night.income : night.expense,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              fxUnrealizedDetail(fx!, netWorthBobCents: total),
              key: const ValueKey('nw-fx-detail'),
              style: const TextStyle(
                color: AppColors.heroMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.heroText.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                _NwRow(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Dinero en cuentas',
                  value: Money.format(snapshot.accountsBob, 'BOB'),
                  sign: '+',
                ),
                _NwRow(
                  icon: Icons.show_chart_rounded,
                  label: 'Inversiones',
                  value: Money.format(snapshot.investmentsBob, 'BOB'),
                  sign: '+',
                ),
                _NwRow(
                  icon: Icons.call_received_rounded,
                  label: 'Me deben',
                  value: Money.format(snapshot.owedToMeBob, 'BOB'),
                  sign: '+',
                ),
                _NwRow(
                  icon: Icons.call_made_rounded,
                  label: 'Yo debo',
                  value: Money.format(snapshot.iOweBob, 'BOB'),
                  sign: '−',
                  isLast: true,
                  emphasize: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Cuentas + inversiones + préstamos a favor − deudas',
            style: TextStyle(
              color: AppColors.heroMuted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _NwRow extends StatelessWidget {
  const _NwRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.sign,
    this.isLast = false,
    this.emphasize = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sign;
  final bool isLast;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.heroMuted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.heroText.withValues(alpha: 0.88),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          Text(
            '$sign $value',
            style: TextStyle(
              color: emphasize
                  ? AppTokens.dark().expense
                  : AppColors.heroText,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.cardBorder),
        boxShadow: tokens.cardShadows,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
          ),
        ],
      ),
    );
  }
}

class _InvestmentTile extends StatelessWidget {
  const _InvestmentTile({
    required this.view,
    required this.onTap,
  });

  final InvestmentView view;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final inv = view.investment;
    final gain = view.gain;
    final tokens = context.tokens;
    final accent = view.isCrypto
        ? tokens.warning
        : (view.isYield ? tokens.income : tokens.accent);
    final updated =
        DateFormat('d MMM', 'es_BO').format(inv.valueUpdatedAt.toLocal());

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: tokens.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.cardBorder),
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: accent.withValues(alpha: 0.15),
          child: Icon(
            view.isCrypto
                ? Icons.currency_bitcoin_rounded
                : (view.isYield
                    ? Icons.percent_rounded
                    : Icons.show_chart_rounded),
            color: accent,
          ),
        ),
        title: Text(inv.name, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(
          view.isCrypto
              ? '${inv.symbol ?? 'CRYPTO'} · $updated'
              : '${view.kindLabel} · $updated',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              Money.format(view.displayValue, inv.currency),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              '${gain >= 0 ? '+' : '−'}${Money.format(gain.abs(), inv.currency)}',
              style: TextStyle(
                fontSize: 12,
                color: gain >= 0 ? tokens.income : tokens.expense,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/illustrations/empty_investments.jpg',
                width: 200,
                height: 200,
                fit: BoxFit.cover,
              ),
            ).animate().fadeIn().scale(begin: const Offset(0.94, 0.94)),
            const SizedBox(height: 20),
            Text(
              'Tu portafolio empieza aquí',
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Manual (tú actualizas el valor), con interés diario/mensual, o cripto.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nueva inversión'),
            ),
          ],
        ),
      ),
    );
  }
}
