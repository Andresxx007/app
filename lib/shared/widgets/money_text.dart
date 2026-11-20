import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';

class MoneyText extends StatelessWidget {
  const MoneyText(
    this.cents, {
    super.key,
    required this.currency,
    this.signed = false,
    this.income,
    this.style,
    this.compact = false,
  });

  final int cents;
  final String currency;
  final bool signed;
  final bool? income;
  final TextStyle? style;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isIncome = income ?? cents >= 0;
    final text = signed
        ? Money.formatSigned(cents, currency, income: isIncome)
        : Money.format(cents, currency);

    Color? color;
    if (signed) {
      color = isIncome ? AppColors.income : AppColors.expense;
    }

    return Text(
      text,
      style: (style ?? Theme.of(context).textTheme.titleMedium)?.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
