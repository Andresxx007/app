import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../app/theme_mode.dart';
import '../espacios/space_filter_bar.dart';
import '../espacios/space_providers.dart';
import '../../core/backup/backup_policy.dart';
import '../../core/backup/backup_providers.dart';
import '../../core/db/database.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/fx_service.dart';
import '../../core/money/money.dart';
import '../../core/providers.dart';
import '../../shared/widgets/action_tile.dart';
import '../../shared/widgets/bank_card.dart';
import '../../shared/widgets/money_text.dart';
import '../hoy/hoy_card.dart';
import 'data/finance_repository.dart';
import 'data/movement_query.dart';
import 'dictado/dictation_sheet.dart';
import 'fx_prompt.dart';
import 'movement_filters.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class ResumenScreen extends ConsumerStatefulWidget {
  const ResumenScreen({super.key});

  @override
  ConsumerState<ResumenScreen> createState() => _ResumenScreenState();
}

class _ResumenScreenState extends ConsumerState<ResumenScreen> {
  final _page = PageController(viewportFraction: 0.92);
  int _pageIndex = 0;
  bool _fxPromptShown = false;
  String _moveQuery = '';
  DateTime? _moveFrom;
  DateTime? _moveTo;

  /// Movimientos que se piden a la base cuando hay búsqueda o fechas.
  static const _movePageSize = 50;
  int _moveLimit = _movePageSize;

  /// Cambia el filtro y vuelve a la primera página.
  void _setMoveFilter(VoidCallback change) {
    setState(() {
      change();
      _moveLimit = _movePageSize;
    });
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  /// Sin tipo de cambio guardado y con cuentas en dólares, lo pedimos una vez.
  void _maybePromptFx(
    AsyncValue<FxRates> rates,
    AsyncValue<List<AccountBalance>> accounts,
  ) {
    if (_fxPromptShown || fxPromptShownThisSession) return;
    final r = rates.asData?.value;
    final list = accounts.asData?.value;
    if (r == null || list == null || r.hasAny || !mounted) return;
    if (!list.any((b) => b.account.currency == 'USD')) return;
    _fxPromptShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showFxPrompt(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final filtering = _moveQuery.trim().isNotEmpty ||
        _moveFrom != null ||
        _moveTo != null;
    // Con búsqueda o fechas, la base devuelve solo lo que coincide (por
    // páginas); sin filtro, los últimos movimientos de siempre.
    var moveHasMore = false;
    final AsyncValue<List<Transaction>> recent;
    if (filtering) {
      final page = ref.watch(
        movementPageProvider((
          query: MovementQuery(
            spaceId: ref.watch(activeSpaceProvider),
            text: _moveQuery,
            from: _moveFrom,
            to: _moveTo,
          ),
          limit: _moveLimit,
        )),
      );
      moveHasMore = page.value?.hasMore ?? false;
      recent = page.whenData((p) => p.rows);
    } else {
      recent = ref.watch(recentTransactionsProvider);
    }
    final month = ref.watch(monthSummaryProvider);
    final rates = ref.watch(fxRatesProvider);
    final prefs = ref.watch(financePrefsProvider);
    final displayName = ref.watch(
      authControllerProvider.select((a) => a.displayName),
    );
    final hide = ref.watch(hideBalancesProvider);
    final name = displayName?.split(' ').first ?? 'tú';
    final tokens = context.tokens;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    _maybePromptFx(rates, accounts);
    final backup = ref.watch(backupStatusProvider).asData?.value;
    final usdBalances = accounts.asData?.value
            .where((b) => b.account.currency == 'USD' && b.balance != 0)
            .isNotEmpty ??
        false;
    final staleDays =
        usdBalances ? rates.asData?.value.staleDays(prefs.fxKind) : null;
    final needsRate = usdBalances && rates.asData?.value.hasAny == false;

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _quickAdd(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Movimiento'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(accountsProvider);
          ref.invalidate(recentTransactionsProvider);
          ref.invalidate(allTransactionsProvider);
          ref.invalidate(movementPageProvider);
          ref.invalidate(monthSummaryProvider);
          ref.invalidate(fxRatesProvider);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverSafeArea(
              bottom: false,
              sliver: SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 96 + bottomSafe),
                sliver: SliverList.list(
                  children: [
                    // —— Encabezado ——
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Hola, $name',
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('resumen-dictar'),
                          tooltip: 'Dictar un movimiento',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          onPressed: () => startMoneyDictation(context),
                          icon: const Icon(Icons.mic_none_rounded),
                        ),
                        IconButton(
                          tooltip: 'Buscar',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          onPressed: () =>
                              context.push('/buscar?scope=finanzas'),
                          icon: const Icon(Icons.search_rounded),
                        ),
                        const ThemeToggleButton(),
                        IconButton(
                          tooltip: 'Mi cuenta',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          onPressed: () => context.go('/mi-cuenta'),
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ],
                    )
                        .animate()
                        .fadeIn(duration: 280.ms)
                        .slideY(begin: -0.06, end: 0, curve: Curves.easeOutCubic),
                    const SizedBox(height: 12),
                    const SpaceFilterBar(),

                    // —— Avisos: respaldo y tipo de cambio ——
                    if (backup != null &&
                        backup.level != BackupBannerLevel.none) ...[
                      _InfoStrip(
                        warning: backup.level == BackupBannerLevel.warning,
                        icon: Icons.backup_outlined,
                        text: 'Hace ${backup.days ?? 0} días que no respaldas.',
                        actionLabel: 'Respaldar ahora',
                        onAction: () => _backupNow(backup.hasCode),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (staleDays != null) ...[
                      _InfoStrip(
                        warning: true,
                        icon: Icons.currency_exchange_rounded,
                        text:
                            'Tu tipo de cambio es de hace $staleDays días. Actualízalo.',
                        actionLabel: 'Actualizar',
                        onAction: () => context.push('/ajustes/tipo-cambio'),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // —— Hoy ——
                    const HoyCard(),
                    const SizedBox(height: 12),

                    // —— Tarjeta principal / cuentas ——
                    accounts.when(
                      loading: () => SizedBox(
                        height: 180,
                        child: Center(
                          child: CircularProgressIndicator(color: tokens.accent),
                        ),
                      ),
                      error: (e, _) => Text(loadErrorText,
                          style: TextStyle(color: tokens.expense)),
                      data: (balances) {
                        if (balances.isEmpty) {
                          return _EmptyHero(
                            onAdd: () => context.push('/cuentas'),
                          )
                              .animate()
                              .fadeIn(delay: 60.ms)
                              .slideY(begin: 0.06, end: 0);
                        }
                        final withTotal = balances.length > 1;
                        final pages = balances.length + (withTotal ? 1 : 0);
                        return Column(
                          children: [
                            SizedBox(
                              height: 220,
                              child: PageView.builder(
                                controller: _page,
                                itemCount: pages,
                                onPageChanged: (i) =>
                                    setState(() => _pageIndex = i),
                                itemBuilder: (context, i) {
                                  if (withTotal && i == 0) {
                                    final total = _totalLines(
                                      balances,
                                      rates.asData?.value
                                              .activeE4(prefs.fxKind) ??
                                          0,
                                      hide,
                                    );
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: _HeroBalanceCard(
                                        name: 'Todas tus cuentas',
                                        label: 'Saldo total',
                                        lastFour: null,
                                        balanceText: total.main,
                                        usdLine: total.detail,
                                        hide: hide,
                                        showFxChip: needsRate,
                                        pageDots: pages,
                                        pageIndex: _pageIndex,
                                        onToggleHide: () => ref
                                            .read(hideBalancesProvider.notifier)
                                            .toggle(),
                                        onOpen: () => context.push('/cuentas'),
                                        onFx: () => context
                                            .push('/ajustes/tipo-cambio'),
                                      ),
                                    );
                                  }
                                  final b = balances[withTotal ? i - 1 : i];
                                  final balText = hide
                                      ? '••••••'
                                      : Money.format(
                                          b.balance,
                                          b.account.currency,
                                        );
                                  final bankLook = templateForAccount(
                                    type: b.account.type,
                                    bankCode: b.account.bankCode,
                                    accountName: b.account.name,
                                    cardColor: b.account.cardColor,
                                  );
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: _HeroBalanceCard(
                                      name: b.account.name,
                                      label: 'Saldo de la cuenta',
                                      lastFour: b.account.lastFour,
                                      balanceText: balText,
                                      usdLine: null,
                                      hide: hide,
                                      showFxChip: needsRate &&
                                          !withTotal &&
                                          b.account.currency == 'USD',
                                      pageDots: pages,
                                      pageIndex: _pageIndex,
                                      template: bankLook,
                                      onToggleHide: () => ref
                                          .read(hideBalancesProvider.notifier)
                                          .toggle(),
                                      onOpen: () => context
                                          .push('/cuentas/${b.account.id}'),
                                      onFx: () => context
                                          .push('/ajustes/tipo-cambio'),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        )
                            .animate()
                            .fadeIn(delay: 60.ms, duration: 320.ms)
                            .slideY(begin: 0.05, end: 0);
                      },
                    ),
                    const SizedBox(height: 12),

                    // —— Primer gasto (solo hasta que exista un movimiento) ——
                    if ((accounts.asData?.value.isNotEmpty ?? false) &&
                        ref.watch(hasAnyTransactionProvider).asData?.value == false) ...[
                      _FirstExpenseCard(onTap: () => _quickAdd(context)),
                      const SizedBox(height: 12),
                    ],

                    // —— Ingresos / gastos ——
                    month.when(
                      loading: () => const SizedBox.shrink(),
                      error: (e, st) => const SizedBox.shrink(),
                      data: (m) {
                        final rateE4 = rates.maybeWhen(
                          data: (r) => r.activeE4(prefs.fxKind),
                          orElse: () => 0,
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
                            const SizedBox(width: 12),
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
                        )
                            .animate()
                            .fadeIn(delay: 100.ms)
                            .slideY(begin: 0.05, end: 0);
                      },
                    ),
                    const SizedBox(height: 20),

                    // —— Acciones rápidas ——
                    Text(
                      'Acciones rápidas',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _QuickGrid(
                      onExpense: () =>
                          context.push('/movimientos/nuevo?kind=expense'),
                      onIncome: () =>
                          context.push('/movimientos/nuevo?kind=income'),
                      onTransfer: () => context.push('/transferir'),
                      onCards: () => context.push('/cuentas'),
                      onPurchases: () => context.push('/compras'),
                      onInvest: () => context.push('/inversiones'),
                      onPasanaku: () => context.push('/cuenta/pasanaku'),
                      onRecurring: () => context.push('/recurrentes'),
                    )
                        .animate()
                        .fadeIn(delay: 140.ms)
                        .slideY(begin: 0.04, end: 0),
                    const SizedBox(height: 20),

                    // —— Movimientos ——
                    _SectionHeader(
                      title: 'Últimos movimientos',
                      actionLabel: 'Ver todo',
                      onAction: () => context.push('/movimientos'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Buscar por nombre o monto',
                        prefixIcon: Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                      onChanged: (v) => _setMoveFilter(() => _moveQuery = v),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        InputChip(
                          label: Text(
                            _moveFrom == null
                                ? 'Desde'
                                : 'Desde ${DateFormat('d MMM', 'es_BO').format(_moveFrom!)}',
                          ),
                          selected: _moveFrom != null,
                          onPressed: () => _pickMoveDate(from: true),
                          onDeleted: _moveFrom == null
                              ? null
                              : () => _setMoveFilter(() => _moveFrom = null),
                        ),
                        InputChip(
                          label: Text(
                            _moveTo == null
                                ? 'Hasta'
                                : 'Hasta ${DateFormat('d MMM', 'es_BO').format(_moveTo!)}',
                          ),
                          selected: _moveTo != null,
                          onPressed: () => _pickMoveDate(from: false),
                          onDeleted: _moveTo == null
                              ? null
                              : () => _setMoveFilter(() => _moveTo = null),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    recent.when(
                      skipLoadingOnReload: true,
                      loading: () => const SizedBox.shrink(),
                      error: (e, _) => Text(
                        'No se pudieron cargar los movimientos.',
                        style: TextStyle(color: tokens.mutedText),
                      ),
                      data: (txs) {
                        final accMap = {
                          for (final b
                              in accounts.asData?.value ?? <AccountBalance>[])
                            b.account.id: b.account,
                        };
                        // Con filtro, la base ya entregó solo lo que coincide.
                        final shown = filtering ? txs : txs.take(8).toList();
                        if (shown.isEmpty && !filtering) {
                          return _EmptyMoves(
                            onAdd: () => context
                                .push('/movimientos/nuevo?kind=expense'),
                          );
                        }
                        if (shown.isEmpty) {
                          return Text(
                            'Ningún movimiento con ese filtro.',
                            style: TextStyle(color: tokens.mutedText),
                          );
                        }
                        return Column(
                          children: [
                            for (var i = 0; i < shown.length; i++)
                              _TxRow(
                                tx: shown[i],
                                account: accMap[shown[i].accountId],
                                hide: hide,
                                onTap: () => showMovementDetail(
                                  context,
                                  tx: shown[i],
                                  accountName:
                                      accMap[shown[i].accountId]?.name ?? 'Cuenta',
                                  currency:
                                      accMap[shown[i].accountId]?.currency ??
                                          'BOB',
                                ),
                              )
                                  .animate()
                                  .fadeIn(
                                    delay: (160 + i * 40).ms,
                                    duration: 280.ms,
                                  )
                                  .slideY(begin: 0.04, end: 0),
                            if (filtering && moveHasMore)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: TextButton(
                                  key: const Key('resumen-ver-mas'),
                                  onPressed: () => setState(
                                    () => _moveLimit += _movePageSize,
                                  ),
                                  child: const Text('Ver más'),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _backupNow(bool hasCode) async {
    if (!hasCode) {
      context.push('/ajustes/respaldo');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await ref.read(backupCoordinatorProvider).backupNowShare();
      if (res != null && res.completed) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Respaldo listo. Guárdalo en un lugar privado.')),
        );
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo respaldar. Inténtalo de nuevo.')),
      );
    }
  }

  Future<void> _pickMoveDate({required bool from}) async {
    final now = DateTime.now();
    final initial = (from ? _moveFrom : _moveTo) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: from ? 'Desde' : 'Hasta',
      locale: const Locale('es', 'BO'),
    );
    if (picked == null) return;
    _setMoveFilter(() {
      final day = DateTime(picked.year, picked.month, picked.day);
      if (from) {
        _moveFrom = day;
        if (_moveTo != null && _moveTo!.isBefore(day)) _moveTo = day;
      } else {
        _moveTo = day;
        if (_moveFrom != null && _moveFrom!.isAfter(day)) _moveFrom = day;
      }
    });
  }

  /// Total de todas las cuentas en Bs. Los dólares se convierten solo si hay
  /// tipo de cambio; si no, se muestran aparte para no inventar un valor.
  ({String main, String? detail}) _totalLines(
    List<AccountBalance> balances,
    int rateE4,
    bool hide,
  ) {
    var bob = 0, usd = 0;
    for (final b in balances) {
      if (b.account.currency == 'USD') {
        usd += b.balance;
      } else {
        bob += b.balance;
      }
    }
    if (hide) return (main: '••••••', detail: null);
    if (usd == 0) return (main: Money.format(bob, 'BOB'), detail: null);
    if (rateE4 <= 0) {
      return (
        main: Money.format(bob, 'BOB'),
        detail: '+ ${Money.format(usd, 'USD')} sin convertir',
      );
    }
    return (
      main: Money.format(bob + Money.usdToBob(usd, rateE4), 'BOB'),
      detail: 'Incluye ${Money.format(usd, 'USD')} a Bs ${Money.formatRate(rateE4)}',
    );
  }

  void _quickAdd(BuildContext context) {
    final tokens = context.tokens;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final t = ctx.tokens;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '¿Qué quieres registrar?',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                ActionTile(
                  icon: Icons.south_west_rounded,
                  title: 'Gasto',
                  subtitle: 'Comida, servicios, compras…',
                  iconColor: t.expense,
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
                  iconColor: t.income,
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
                  iconColor: tokens.accent,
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

/// Franja de aviso (respaldo, tipo de cambio). Con [warning] usa el color de aviso.
class _InfoStrip extends StatelessWidget {
  const _InfoStrip({
    required this.warning,
    required this.icon,
    required this.text,
    required this.actionLabel,
    required this.onAction,
  });

  final bool warning;
  final IconData icon;
  final String text;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: warning ? tokens.warningSurface : tokens.chipFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: warning ? tokens.warning : tokens.cardBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: warning ? tokens.warning : tokens.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: tokens.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            onPressed: onAction,
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

class _HeroBalanceCard extends StatelessWidget {
  const _HeroBalanceCard({
    required this.name,
    required this.label,
    required this.lastFour,
    required this.balanceText,
    required this.usdLine,
    required this.hide,
    required this.showFxChip,
    required this.pageDots,
    required this.pageIndex,
    required this.onToggleHide,
    required this.onOpen,
    required this.onFx,
    this.template,
  });

  final String name;
  final String label;
  final String? lastFour;
  final String balanceText;
  final String? usdLine;
  final bool hide;
  final bool showFxChip;
  final int pageDots;
  final int pageIndex;
  final VoidCallback onToggleHide;
  final VoidCallback onOpen;
  final VoidCallback onFx;

  /// Si viene, la tarjeta usa el mismo fondo y colores del banco/billetera.
  final BankTemplate? template;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bank = template;
    final darkInk = bank?.darkText ?? false;
    final fg = darkInk ? AppColors.dayText : AppColors.heroText;
    final muted = darkInk
        ? AppColors.dayMuted
        : AppColors.heroMuted;
    final warn = darkInk ? AppColors.dayWarning : AppColors.heroWarning;
    final shadowColor = bank?.colorB.withValues(alpha: 0.38) ??
        AppColors.heroA.withValues(alpha: 0.35);
    const radius = 28.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(radius),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: darkInk
                ? Border.all(color: tokens.cardBorder)
                : null,
            boxShadow: [
              BoxShadow(
                color: shadowColor,
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (bank != null)
                  CustomPaint(painter: BankCardBgPainter(bank))
                else
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: tokens.heroGradient,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (bank != null) ...[
                            Icon(bank.icon, color: fg, size: 18),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: fg,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (pageDots > 1)
                            Row(
                              children: [
                                for (var i = 0; i < pageDots; i++)
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    margin: const EdgeInsets.only(left: 4),
                                    width: i == pageIndex ? 14 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: fg.withValues(
                                        alpha: i == pageIndex ? 1 : 0.35,
                                      ),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                              ],
                            ),
                          IconButton(
                            tooltip: hide ? 'Mostrar saldo' : 'Ocultar saldo',
                            style: IconButton.styleFrom(
                              foregroundColor: fg,
                              minimumSize: const Size(40, 40),
                            ),
                            onPressed: onToggleHide,
                            icon: Icon(
                              hide
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        label,
                        style: TextStyle(
                          color: muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        balanceText,
                        style: Theme.of(context)
                            .textTheme
                            .displaySmall
                            ?.copyWith(color: fg, fontSize: 34)
                            .tabular,
                      ),
                      if (usdLine != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          usdLine!,
                          style: TextStyle(
                            color: muted,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const Spacer(),
                      Row(
                        children: [
                          if (lastFour != null && lastFour!.isNotEmpty)
                            Text(
                              '•••• $lastFour',
                              style: TextStyle(
                                color: muted,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            )
                          else if (bank != null)
                            Text(
                              switch (bank.type) {
                                'cash' => 'Efectivo',
                                'wallet' => 'Billetera',
                                _ => 'Banco',
                              },
                              style: TextStyle(
                                color: muted,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          const Spacer(),
                          if (showFxChip)
                            Material(
                              color: warn.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(99),
                              child: InkWell(
                                onTap: onFx,
                                borderRadius: BorderRadius.circular(99),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    'Fijar tipo de cambio',
                                    style: TextStyle(
                                      color: warn,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: tokens.heroGradient,
        ),
        boxShadow: tokens.cardShadows,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Aún no tienes cuentas',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              color: AppColors.heroText,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Registra tu banco o billetera para ver el saldo aquí.',
            style: TextStyle(
              color: AppColors.heroMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: onAdd,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.heroText,
              foregroundColor: AppColors.heroA,
            ),
            child: const Text('Agregar cuenta'),
          ),
        ],
      ),
    );
  }
}

class _EmptyMoves extends StatelessWidget {
  const _EmptyMoves({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.cardBorder),
        boxShadow: tokens.cardShadows,
      ),
      child: Column(
        children: [
          Text(
            'Aún no hay movimientos',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: tokens.text,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: onAdd,
            child: const Text('Registrar gasto'),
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
    required this.onCards,
    required this.onPurchases,
    required this.onInvest,
    required this.onPasanaku,
    required this.onRecurring,
  });

  final VoidCallback onExpense;
  final VoidCallback onIncome;
  final VoidCallback onTransfer;
  final VoidCallback onCards;
  final VoidCallback onPurchases;
  final VoidCallback onInvest;
  final VoidCallback onPasanaku;
  final VoidCallback onRecurring;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final items = <(IconData, String, VoidCallback, Color)>[
      (Icons.south_west_rounded, 'Gasto', onExpense, tokens.expense),
      (Icons.north_east_rounded, 'Ingreso', onIncome, tokens.income),
      (Icons.swap_horiz_rounded, 'Transferir', onTransfer, tokens.accent),
      (Icons.credit_card_rounded, 'Cuentas', onCards, tokens.accent),
      (Icons.savings_outlined, 'Compras', onPurchases, tokens.accent),
      (Icons.show_chart_rounded, 'Invertir', onInvest, tokens.accent),
      (Icons.groups_outlined, 'Pasanaku', onPasanaku, tokens.accent),
      (Icons.event_repeat_rounded, 'Recurrentes', onRecurring, tokens.accent),
    ];
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.85,
      children: [
        for (final it in items)
          Material(
            color: tokens.cardSurface,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: it.$3,
              borderRadius: BorderRadius.circular(16),
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: tokens.cardBorder),
                  boxShadow: tokens.cardShadows,
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: tokens.chipFill,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(it.$1, color: it.$4, size: 20),
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          it.$2,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: tokens.text,
                          ),
                        ),
                      ),
                    ],
                  ),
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
    final tokens = context.tokens;
    final color = positive ? tokens.income : tokens.expense;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.cardBorder),
        boxShadow: tokens.cardShadows,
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
              fontSize: 18,
            ).tabular,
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
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        TextButton(
          onPressed: onAction,
          child: Text(actionLabel),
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
    this.onTap,
  });

  final Transaction tx;
  final Account? account;
  final bool hide;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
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
    final when = DateFormat('d MMM, HH:mm', 'es_BO').format(tx.date.toLocal());
    final cur = account?.currency ?? 'BOB';
    final tint = income ? tokens.income : tokens.expense;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.cardBorder),
        boxShadow: tokens.cardShadows,
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: tokens.chipFill,
            shape: BoxShape.circle,
          ),
          child: Icon(
            income ? Icons.south_west_rounded : Icons.north_east_rounded,
            color: tint,
            size: 18,
          ),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: tokens.text,
          ),
        ),
        subtitle: Text(
          '${account?.name ?? 'Cuenta'} · $when',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        trailing: hide
            ? Text(
                '••••',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: tokens.text,
                ),
              )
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

/// «Registra tu primer gasto»: desaparece al existir un movimiento.
class _FirstExpenseCard extends StatelessWidget {
  const _FirstExpenseCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: t.accent.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        key: const Key('resumen-primer-gasto'),
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.edit_note_rounded, color: t.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  firstExpenseText,
                  style: TextStyle(
                    color: t.text,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}