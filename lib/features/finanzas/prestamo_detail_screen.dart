import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/money_text.dart';
import '../compartir/collection_sheet.dart';
import 'data/loan_repository.dart';
import 'loan_providers.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class PrestamoDetailScreen extends ConsumerWidget {
  const PrestamoDetailScreen({super.key, required this.loanId});

  final int loanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(loanDetailProvider(loanId));
    final accounts = ref.watch(accountsProvider);
    final tokens = context.tokens;
    final accent = tokens.accent;

    return detail.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(body: Center(child: Text(loadErrorText))),
      data: (view) {
        if (view == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('Préstamo no encontrado')),
          );
        }
        final loan = view.loan;
        final progress = view.owed == 0 ? 1.0 : (view.paid / view.owed).clamp(0.0, 1.0);
        final accMap = {
          for (final b in accounts.asData?.value ?? []) b.account.id: b.account,
        };

        return Scaffold(
          appBar: AppBar(
            title: Text(loan.person),
            actions: [
              if (loan.status == 'open')
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'close') {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Cerrar préstamo'),
                          content: const Text(
                            'Se marcará como cerrado y se completará el aviso en la agenda.',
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
                        ),
                      );
                      if (ok == true) {
                        try {
                          await ref
                              .read(loanRepositoryProvider)
                              .closeLoan(loanId);
                          ref.invalidate(loansProvider);
                          ref.invalidate(loanDetailProvider(loanId));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Préstamo cerrado'),
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(friendlyError(e, fallback: 'No se pudo cerrar el préstamo.')),
                              ),
                            );
                          }
                        }
                      }
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'close',
                      child: Text('Marcar como cerrado'),
                    ),
                  ],
                ),
            ],
          ),
          floatingActionButton: loan.status == 'open' && view.remaining > 0
              ? FloatingActionButton.extended(
                  onPressed: () => context.push('/prestamos/$loanId/pago'),
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(view.isLent ? 'Cobrar' : 'Pagar'),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: tokens.heroGradient,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      view.isLent ? 'Te deben' : 'Debes',
                      style: const TextStyle(color: AppColors.heroMuted),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      Money.format(view.remaining, loan.currency),
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: AppColors.heroText,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        backgroundColor: AppColors.heroText.withValues(alpha: 0.24),
                        color: AppColors.heroText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${Money.format(view.paid, loan.currency)} de '
                      '${Money.format(view.owed, loan.currency)}'
                      '${loan.interestBps > 0 ? ' (con interés)' : ''}',
                      style: const TextStyle(color: AppColors.heroMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (canRemindLoan(view)) ...[
                const SizedBox(height: 12),
                RemindLoanButton(view: view),
              ],
              const SizedBox(height: 16),
              _InfoRow(
                label: 'Estado',
                value: switch (view.health) {
                  LoanHealth.closed => 'Cerrado',
                  LoanHealth.overdue => 'Vencido',
                  LoanHealth.soon => 'Por vencer',
                  LoanHealth.ok => 'Al día',
                },
                color: switch (view.health) {
                  LoanHealth.overdue => tokens.expense,
                  LoanHealth.soon => tokens.warning,
                  LoanHealth.closed => null,
                  LoanHealth.ok => tokens.income,
                },
              ),
              if (loan.sourceTransactionId != null)
                const _InfoRow(
                  label: 'Origen',
                  value: 'Parte de una cuenta dividida',
                ),
              _InfoRow(
                label: 'Principal',
                value: Money.format(loan.principal, loan.currency),
              ),
              if (loan.interestBps > 0)
                _InfoRow(
                  label: 'Interés mensual',
                  value:
                      '${Money.formatDecimal(loan.interestBps / 100)} % simple (cada 30 días)',
                ),
              _InfoRow(
                label: 'Inicio',
                value: DateFormat('d MMM y', 'es_BO')
                    .format(loan.startDate.toLocal()),
              ),
              if (loan.dueDate != null)
                _InfoRow(
                  label: 'Vence',
                  value: DateFormat('d MMM y', 'es_BO')
                      .format(loan.dueDate!.toLocal()),
                ),
              if (loan.note != null && loan.note!.isNotEmpty)
                _InfoRow(label: 'Nota', value: loan.note!),
              const SizedBox(height: 20),
              Text('Pagos', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              if (view.payments.isEmpty)
                Text(
                  'Todavía no hay ${view.isLent ? 'cobros' : 'pagos'}.',
                  style: Theme.of(context).textTheme.bodyMedium,
                )
              else
                for (final p in view.payments)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: accent.withValues(alpha: 0.12),
                      child: Icon(
                        view.isLent
                            ? Icons.call_received_rounded
                            : Icons.call_made_rounded,
                        color: accent,
                        size: 18,
                      ),
                    ),
                    title: MoneyText(p.amount, currency: loan.currency),
                    subtitle: Text(
                      '${accMap[p.accountId]?.name ?? 'Cuenta'} · '
                      '${DateFormat('d MMM y', 'es_BO').format(p.date.toLocal())}',
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: color ?? context.tokens.text,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
