import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../app/theme.dart';

class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.length,
    required this.maxLength,
    required this.onDigit,
    required this.onBackspace,
    this.enabled = true,
    this.error = false,
  });

  final int length;
  final int maxLength;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final active = tokens.accent;
    final errorColor = tokens.expense;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(maxLength, (i) {
            final filled = i < length;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: filled ? 14 : 12,
              height: filled ? 14 : 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled
                    ? (error ? errorColor : active)
                    : Colors.transparent,
                border: Border.all(
                  color: error ? errorColor : (filled ? active : tokens.mutedText),
                  width: 2,
                ),
              ),
            );
          }),
        )
            .animate(target: error ? 1 : 0)
            .shake(hz: 4, duration: 360.ms, curve: Curves.easeInOut),
        const SizedBox(height: 28),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          ['', '0', '⌫'],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: row.map((key) {
                if (key.isEmpty) {
                  return const SizedBox(width: 72, height: 72);
                }
                final isBack = key == '⌫';
                return _Key(
                  label: key,
                  enabled: enabled,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    if (isBack) {
                      onBackspace();
                    } else {
                      onDigit(key);
                    }
                  },
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    required this.label,
    required this.onTap,
    required this.enabled,
  });

  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final dark = context.isDark;
    final isBack = label == '⌫';

    return Material(
      color: tokens.chipFill,
      shape: const CircleBorder(),
      elevation: dark ? 0 : 1,
      shadowColor: tokens.cardShadows.isEmpty
          ? Colors.transparent
          : tokens.cardShadows.first.color,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: enabled ? onTap : null,
        child: SizedBox(
          width: 72,
          height: 72,
          child: Center(
            child: isBack
                ? Icon(
                    Icons.backspace_outlined,
                    color: tokens.mutedText,
                  )
                : Text(
                    label,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: tokens.text,
                        ),
                  ),
          ),
        ),
      ),
    );
  }
}
