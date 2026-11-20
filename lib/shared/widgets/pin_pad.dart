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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final active = dark ? AppColors.teal : AppColors.royal;
    final idle = dark ? const Color(0xFF2A4A70) : const Color(0xFFCDD7E4);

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
                    ? (error ? AppColors.expense : active)
                    : Colors.transparent,
                border: Border.all(
                  color: error ? AppColors.expense : (filled ? active : idle),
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isBack = label == '⌫';

    return Material(
      color: dark ? const Color(0xFF0A3366) : Colors.white,
      shape: const CircleBorder(),
      elevation: dark ? 0 : 1,
      shadowColor: AppColors.navy.withValues(alpha: 0.08),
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
                    color: dark ? AppColors.inkMutedDark : AppColors.inkMutedLight,
                  )
                : Text(
                    label,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: dark ? Colors.white : AppColors.navy,
                        ),
                  ),
          ),
        ),
      ),
    );
  }
}
