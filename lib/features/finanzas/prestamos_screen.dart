import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/money_text.dart';
import '../../shared/widgets/responsive.dart';
import '../../shared/widgets/section_search_bar.dart';
import 'data/loan_repository.dart';
import 'loan_providers.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class PrestamosScreen extends ConsumerStatefulWidget {
  const PrestamosScreen({super.key});

  @override
  ConsumerState<PrestamosScreen> createState() => _PrestamosScreenState();
}

class _PrestamosScreenState extends ConsumerState<PrestamosScreen> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loans = ref.watch(loansProvider);
    final rates = ref.watch(fxRatesProvider);
    final prefs = ref.watch(financePrefsProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final q = _query.text.trim().toLowerCase();

    return Scaffold(
      appBar: AppBar(title: const Text('Préstamos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/prestamos/nuevo');
          ref.invalidate(loansProvider);
          ref.invalidate(accountsProvider);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo'),
      ),
      body: loans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          final filtered = q.isEmpty
              ? list
              : list.where((v) {
                  final p = v.loan.person.toLowerCase();
                  final n = (v.loan.note ?? '').toLowerCase();
                  return p.contains(q) || n.contains(q);
                }).toList();
          final lent = filtered.where((v) => v.isLent).toList();
          final borrowed = filtered.where((v) => !v.isLent).toList();
          final rateE4 = rates.maybeWhen(
            data: (r) => r.activeE4(prefs.fxKind),
            orElse: () => 0,
          );

          int sumBob(List<LoanView> items) {
            var t = 0;
            for (final v in items) {
              t += Money.convert(v.remaining, v.loan.currency, 'BOB', rateE4);
            }
            return t;
          }

          if (list.isEmpty) {
            return _Empty(onAdd: () => context.push('/prestamos/nuevo'));
          }

          return ListView(
            padding: ScreenPad.paddingOf(context, bottom: 100),
            children: [
              SectionSearchBar(
                controller: _query,
                hint: 'Buscar por persona…',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              Text(
                'A quién prestaste y cuánto queda',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _SummaryChip(
                      label: 'Me deben',
                      amount: Money.format(sumBob(lent), 'BOB'),
                      color: context.tokens.income,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryChip(
                      label: 'Yo debo',
                      amount: Money.format(sumBob(borrowed), 'BOB'),
                      color: context.tokens.expense,
                    ),
                  ),
                ],
              ).animate().fadeIn().slideY(begin: 0.06, end: 0),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => context.push('/prestamos/historial'),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: const Text('Historial'),
                ),
              ),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: Text('Ningún préstamo coincide')),
                ),
              if (lent.isNotEmpty) ...[
                Text('Me deben',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                for (var i = 0; i < lent.length; i++)
                  _LoanCard(view: lent[i], dark: dark)
                      .animate()
                      .fadeIn(delay: (50 * i).ms),
                const SizedBox(height: 16),
              ],
              if (borrowed.isNotEmpty) ...[
                Text('Yo debo',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                for (var i = 0; i < borrowed.length; i++)
                  _LoanCard(view: borrowed[i], dark: dark)
                      .animate()
                      .fadeIn(delay: (50 * i).ms),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final String amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.tokens.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.tokens.cardBorder),
        boxShadow: context.tokens.cardShadows,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(
            amount,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.view, required this.dark});

  final LoanView view;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final loan = view.loan;
    final due = loan.dueDate?.toLocal();
    String dueLabel = 'Sin fecha límite';
    if (due != null) {
      final days = DateTime(due.year, due.month, due.day)
          .difference(DateTime(DateTime.now().year, DateTime.now().month,
              DateTime.now().day))
          .inDays;
      if (days < 0) {
        dueLabel = 'Vencido hace ${-days} días';
      } else if (days == 0) {
        dueLabel = 'Vence hoy';
      } else if (days <= 14) {
        dueLabel = 'Vence en $days días';
      } else {
        dueLabel = 'Vence ${DateFormat('d MMM', 'es_BO').format(due)}';
      }
    }

    final healthColor = switch (view.health) {
      LoanHealth.overdue => tokens.expense,
      LoanHealth.soon => tokens.warning,
      LoanHealth.closed => tokens.mutedText,
      LoanHealth.ok => tokens.accent,
    };

    final progress = view.owed <= 0 ? 1.0 : (view.paid / view.owed).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: tokens.cardSurface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push('/prestamos/${loan.id}'),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: healthColor.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: (view.isLent
                              ? tokens.income
                              : tokens.expense)
                          .withValues(alpha: 0.12),
                      child: Text(
                        loan.person.isEmpty
                            ? '?'
                            : loan.person.trim()[0].toUpperCase(),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: view.isLent
                              ? tokens.income
                              : tokens.expense,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            loan.person,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: onSurface,
                            ),
                          ),
                          Text(
                            view.isLent
                                ? 'Le prestaste'
                                : 'Te prestó / tú debes',
                            style: TextStyle(
                              fontSize: 12,
                              color: tokens.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: healthColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        dueLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: healthColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _Amt(
                        label: 'Prestado',
                        child: MoneyText(loan.principal, currency: loan.currency),
                      ),
                    ),
                    Expanded(
                      child: _Amt(
                        label: view.isLent ? 'Cobrado' : 'Pagado',
                        child: MoneyText(view.paid, currency: loan.currency),
                      ),
                    ),
                    Expanded(
                      child: _Amt(
                        label: 'Quedan',
                        child: MoneyText(
                          view.remaining,
                          currency: loan.currency,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: tokens.chipFill,
                    color: healthColor,
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () =>
                        context.push('/prestamos/${loan.id}/pago'),
                    child: Text(
                      view.isLent ? 'Registrar cobro' : 'Registrar pago',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: tokens.accent,
                      ),
                    ),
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

class _Amt extends StatelessWidget {
  const _Amt({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: context.tokens.mutedText,
          ),
        ),
        const SizedBox(height: 2),
        child,
      ],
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
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.handshake_rounded,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Sin préstamos abiertos',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Registra a quién le prestaste (o de quién pediste) y cuánto. Aquí verás el avance.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: onAdd, child: const Text('Nuevo préstamo')),
          ],
        ),
      ),
    );
  }
}
