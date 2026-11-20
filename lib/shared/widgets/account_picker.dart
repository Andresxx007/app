import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/money.dart';
import '../../features/finanzas/data/finance_repository.dart';
import 'bank_card.dart';

IconData accountIcon(AccountBalance balance) {
  return iconForAccount(
    type: balance.account.type,
    bankCode: balance.account.bankCode,
  );
}

class AccountPickerCard extends StatelessWidget {
  const AccountPickerCard({
    super.key,
    required this.label,
    required this.balance,
    required this.selected,
    required this.onTap,
    this.accent = AppColors.teal,
  });

  final String label;
  final AccountBalance? balance;
  final bool selected;
  final VoidCallback onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final template = balance == null
        ? null
        : templateForAccount(
            type: balance!.account.type,
            bankCode: balance!.account.bankCode,
            accountName: balance!.account.name,
            cardColor: balance!.account.cardColor,
          );

    return Material(
      color: selected ? AppColors.tealWash : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? accent : AppColors.line,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Row(
            children: [
              if (template != null)
                Container(
                  width: 56,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: LinearGradient(
                      colors: [template.colorA, template.colorB],
                    ),
                    border: template.darkText
                        ? Border.all(color: const Color(0xFFD0D7E8))
                        : null,
                  ),
                  child: Icon(
                    template.icon,
                    size: 18,
                    color: template.darkText ? template.accent : Colors.white,
                  ),
                )
              else
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.add_rounded, color: accent),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.inkMutedLight,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      balance?.account.name ?? 'Elegir cuenta',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    if (balance != null)
                      Text(
                        Money.format(
                          balance!.balance,
                          balance!.account.currency,
                        ),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: accent == AppColors.expense
                              ? AppColors.expense
                              : AppColors.tealDark,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.expand_more_rounded,
                color: selected ? accent : AppColors.inkMutedLight,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<AccountBalance?> showAccountSheet({
  required BuildContext context,
  required List<AccountBalance> accounts,
  required String title,
  int? selectedId,
}) {
  return showModalBottomSheet<AccountBalance>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Toca la tarjeta de la cuenta',
                style: TextStyle(color: AppColors.inkMutedLight),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.55,
                ),
                child: accounts.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'No hay cuentas. Crea una primero.',
                          style: TextStyle(color: AppColors.inkMutedLight),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: accounts.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final b = accounts[i];
                          final selected = b.account.id == selectedId;
                          final t = templateForAccount(
                            type: b.account.type,
                            bankCode: b.account.bankCode,
                            accountName: b.account.name,
                            cardColor: b.account.cardColor,
                          );
                          return InkWell(
                            onTap: () => Navigator.pop(ctx, b),
                            borderRadius: BorderRadius.circular(18),
                            child: BankCardVisual(
                              template: t,
                              name: b.account.name,
                              lastFour: b.account.lastFour,
                              currency: b.account.currency,
                              balanceLabel: Money.format(
                                b.balance,
                                b.account.currency,
                              ),
                              selected: selected,
                              compact: false,
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
