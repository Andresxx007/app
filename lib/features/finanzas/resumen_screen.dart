import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/money.dart';
import '../../core/providers.dart';
import '../../shared/widgets/action_tile.dart';
import '../../shared/widgets/bank_card.dart';
import '../../shared/widgets/money_text.dart';
import 'data/finance_repository.dart';
import 'providers.dart';

class ResumenScreen extends ConsumerStatefulWidget {
  const ResumenScreen({super.key});

  @override
  ConsumerState<ResumenScreen> createState() => _ResumenScreenState();
}

class _ResumenScreenState extends ConsumerState<ResumenScreen> {
  final _page = PageController(viewportFraction: 0.9);
  int _pageIndex = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final recent = ref.watch(recentTransactionsProvider);
    final month = ref.watch(monthSummaryProvider);
    final rates = ref.watch(fxRatesProvider);
    final prefs = ref.watch(financePrefsProvider);
    final auth = ref.watch(authControllerProvider);
    final hide = ref.watch(hideBalancesProvider);
    final name = auth.displayName?.split(' ').first ?? 'tú';
    final topPad = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F8),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _quickAdd(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Movimiento'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(accountsProvider);
          ref.invalidate(recentTransactionsProvider);
          ref.invalidate(monthSummaryProvider);
          ref.invalidate(fxRatesProvider);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.heroA,
                      AppColors.heroB,
                      AppColors.heroC,
                    ],
                  ),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(32),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Hola, $name',
                            style: GoogleFonts.fraunces(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Buscar',
                          onPressed: () =>
                              context.push('/buscar?scope=finanzas'),
                          icon: const Icon(Icons.search_rounded,
                              color: Colors.white),
                        ),
                        IconButton(
                          tooltip: 'Mi cuenta',
                          onPressed: () => context.go('/mi-cuenta'),
                          icon: const Icon(Icons.settings_outlined,
                              color: Colors.white),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    accounts.when(
                      loading: () => const SizedBox(
                        height: 190,
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                      error: (e, _) => Text('$e',
                          style: const TextStyle(color: Colors.white)),
                      data: (balances) {
                        if (balances.isEmpty) {
                          return _EmptyHero(
                            onAdd: () => context.push('/cuentas'),
                          );
                        }
                        return Column(
                          children: [
                            SizedBox(
                              height: 248,
                              child: PageView.builder(
                                controller: _page,
                                itemCount: balances.length,
                                padEnds: true,
                                onPageChanged: (i) =>
                                    setState(() => _pageIndex = i),
                                itemBuilder: (context, i) {
                                  final b = balances[i];
                                  final t = templateForAccount(
                                    type: b.account.type,
                                    bankCode: b.account.bankCode,
                                    accountName: b.account.name,
                                    cardColor: b.account.cardColor,
                                  );
                                  final balText = hide
                                      ? '••••••'
                                      : Money.format(
                                          b.balance,
                                          b.account.currency,
                                        );
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                    child: _AccountHeroCard(
                                      template: t,
                                      name: b.account.name,
                                      lastFour: b.account.lastFour,
                                      balanceText: balText,
                                      currency: b.account.currency,
                                      hide: hide,
                                      onToggleHide: () => ref
                                          .read(hideBalancesProvider.notifier)
                                          .toggle(),
                                      onOpen: () => context
                                          .push('/cuentas/${b.account.id}'),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (var i = 0; i < balances.length; i++)
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    width: i == _pageIndex ? 18 : 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: i == _pageIndex ? 1 : 0.35,
                                      ),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Desliza para cambiar de cuenta',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ).animate().fadeIn(duration: 350.ms),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
              sliver: SliverList.list(
                children: [
                  month.when(
                    loading: () => const SizedBox.shrink(),
                    error: (e, st) => const SizedBox.shrink(),
                    data: (m) {
                      final rateE4 = rates.maybeWhen(
                        data: (r) =>
                            prefs.fxPreference == FxPreference.parallel
                                ? r.parallelE4
                                : r.officialE4,
                        orElse: () => 100000,
                      );
                      final income =
                          m.incomeBob + Money.usdToBob(m.incomeUsd, rateE4);
                      final expense =
                          m.expenseBob + Money.usdToBob(m.expenseUsd, rateE4);
                      return Row(
                        children: [
                          Expanded(
                            child: _StatTile(
                              label: 'Ingresos del mes',
                              value: hide
                                  ? '••••'
                                  : Money.formatSigned(
                                      income, 'BOB',
                                      income: true),
                              positive: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatTile(
                              label: 'Gastos del mes',
                              value: hide
                                  ? '••••'
                                  : Money.formatSigned(
                                      expense, 'BOB',
                                      income: false),
                              positive: false,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Acciones rápidas',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _QuickGrid(
                    onExpense: () =>
                        context.push('/movimientos/nuevo?kind=expense'),
                    onIncome: () =>
                        context.push('/movimientos/nuevo?kind=income'),
                    onTransfer: () => context.push('/transferir'),
                    onPurchases: () => context.push('/compras'),
                    onInvest: () => context.push('/inversiones'),
                    onReports: () => context.push('/reportes'),
                    onCards: () => context.push('/cuentas'),
                  ),
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Últimos movimientos',
                    actionLabel: 'Ver todo',
                    onAction: () => context.push('/movimientos'),
                  ),
                  const SizedBox(height: 8),
                  recent.when(
                    loading: () => const SizedBox.shrink(),
                    error: (e, _) => Text('$e'),
                    data: (txs) {
                      if (txs.isEmpty) {
                        return const Text(
                          'Todavía no hay movimientos. Registra un gasto o ingreso.',
                        );
                      }
                      final accMap = {
                        for (final b
                            in accounts.asData?.value ?? <AccountBalance>[])
                          b.account.id: b.account,
                      };
                      return Column(
                        children: [
                          for (final t in txs.take(8))
                            _TxRow(
                              tx: t,
                              account: accMap[t.accountId],
                              hide: hide,
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _quickAdd(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '¿Qué quieres registrar?',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 14),
                ActionTile(
                  icon: Icons.south_west_rounded,
                  title: 'Gasto',
                  subtitle: 'Comida, servicios, compras…',
                  color: AppColors.expense,
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/movimientos/nuevo?kind=expense');
                  },
                ),
                const SizedBox(height: 10),
                ActionTile(
                  icon: Icons.north_east_rounded,
                  title: 'Ingreso',
                  subtitle: 'Sueldo u otro dinero que entra',
                  color: AppColors.income,
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/movimientos/nuevo?kind=income');
                  },
                ),
                const SizedBox(height: 10),
                ActionTile(
                  icon: Icons.swap_horiz_rounded,
                  title: 'Transferir entre cuentas',
                  subtitle: 'Pasar dinero de una cuenta a otra',
                  color: AppColors.teal,
                  onTap: () {
                    Navigator.pop(ctx);
                    context.push('/transferir');
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AccountHeroCard extends StatelessWidget {
  const _AccountHeroCard({
    required this.template,
    required this.name,
    required this.lastFour,
    required this.balanceText,
    required this.currency,
    required this.hide,
    required this.onToggleHide,
    required this.onOpen,
  });

  final BankTemplate template;
  final String name;
  final String? lastFour;
  final String balanceText;
  final String currency;
  final bool hide;
  final VoidCallback onToggleHide;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      elevation: 4,
      shadowColor: AppColors.navy.withValues(alpha: 0.18),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: AppColors.navy,
                          ),
                        ),
                        if (lastFour != null && lastFour!.isNotEmpty)
                          Text(
                            '•••• $lastFour',
                            style: const TextStyle(
                              color: AppColors.inkMutedLight,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: hide ? 'Mostrar saldo' : 'Ocultar saldo',
                    onPressed: onToggleHide,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      hide
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: AppColors.inkMutedLight,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.center,
                  child: BankCardVisual(
                    template: template,
                    name: name,
                    lastFour: lastFour,
                    currency: currency,
                    compact: true,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Saldo',
                style: TextStyle(
                  color: AppColors.inkMutedLight.withValues(alpha: 0.95),
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
              Text(
                balanceText,
                style: GoogleFonts.fraunces(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHero extends StatelessWidget {
  const _EmptyHero({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Text(
            'Aún no tienes cuentas',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Registra tu banco o billetera para ver el saldo aquí.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: onAdd,
            child: const Text('Agregar cuenta'),
          ),
        ],
      ),
    );
  }
}

class _QuickGrid extends StatelessWidget {
  const _QuickGrid({
    required this.onExpense,
    required this.onIncome,
    required this.onTransfer,
    required this.onPurchases,
    required this.onInvest,
    required this.onReports,
    required this.onCards,
  });

  final VoidCallback onExpense;
  final VoidCallback onIncome;
  final VoidCallback onTransfer;
  final VoidCallback onPurchases;
  final VoidCallback onInvest;
  final VoidCallback onReports;
  final VoidCallback onCards;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.south_west_rounded, 'Gasto', onExpense, AppColors.expense),
      (Icons.north_east_rounded, 'Ingreso', onIncome, AppColors.income),
      (Icons.swap_horiz_rounded, 'Transferir', onTransfer, AppColors.teal),
      (Icons.savings_outlined, 'Compras', onPurchases, const Color(0xFF6A4C93)),
      (Icons.show_chart_rounded, 'Invertir', onInvest, const Color(0xFFF7931A)),
      (Icons.credit_card_rounded, 'Cuentas', onCards, AppColors.royal),
      (Icons.insights_rounded, 'Reportes', onReports, AppColors.tealDark),
    ];
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.92,
      children: [
        for (final it in items)
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: it.$3,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: it.$4.withValues(alpha: 0.12),
                      child: Icon(it.$1, color: it.$4, size: 22),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      it.$2,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.positive,
  });

  final String label;
  final String value;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final color = positive ? AppColors.income : AppColors.expense;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: color,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        TextButton(
          onPressed: onAction,
          child: Text(
            actionLabel,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.tealDark,
            ),
          ),
        ),
      ],
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow({
    required this.tx,
    this.account,
    this.hide = false,
  });

  final Transaction tx;
  final Account? account;
  final bool hide;

  @override
  Widget build(BuildContext context) {
    final income = tx.kind == 'income' ||
        tx.kind == 'transfer_in' ||
        tx.kind == 'loan_in' ||
        tx.kind == 'invest_in';
    final title = (tx.note?.trim().isNotEmpty ?? false)
        ? tx.note!.trim()
        : switch (tx.kind) {
            'income' => 'Ingreso',
            'expense' => 'Gasto',
            'transfer_in' => 'Transferencia entrante',
            'transfer_out' => 'Transferencia saliente',
            'loan_in' => 'Préstamo recibido',
            'loan_out' => 'Préstamo entregado',
            'invest_in' => 'Venta inversión',
            'invest_out' => 'Inversión',
            _ => tx.kind,
          };
    final when = DateFormat('d MMM · HH:mm', 'es_BO').format(tx.date.toLocal());
    final cur = account?.currency ?? 'BOB';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.line),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: (income ? AppColors.income : AppColors.expense)
              .withValues(alpha: 0.12),
          child: Icon(
            income ? Icons.south_west_rounded : Icons.north_east_rounded,
            color: income ? AppColors.income : AppColors.expense,
            size: 20,
          ),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text('${account?.name ?? 'Cuenta'} · $when'),
        trailing: hide
            ? const Text('••••', style: TextStyle(fontWeight: FontWeight.w800))
            : MoneyText(
                tx.amount,
                currency: cur,
                signed: true,
                income: income,
              ),
      ),
    );
  }
}
