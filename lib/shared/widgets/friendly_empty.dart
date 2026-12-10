import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../motion.dart';

/// Estado vacío: ilustración, mensaje claro y un botón de acción.
class FriendlyEmpty extends StatelessWidget {
  const FriendlyEmpty({
    super.key,
    required this.message,
    this.title,
    this.asset,
    this.actionLabel,
    this.onAction,
    this.icon = Icons.inbox_outlined,
  });

  final String message;
  final String? title;
  final String? asset;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduced = AppMotion.reduced(context);
    Widget content = Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (asset != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                width: 200,
                height: 160,
                child: Image.asset(
                  asset!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _IconBlob(icon: icon),
                ),
              ),
            )
          else
            _IconBlob(icon: icon),
          const SizedBox(height: 20),
          if (title != null) ...[
            Text(
              title!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.text,
                fontWeight: FontWeight.w800,
                fontSize: 18,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: tokens.mutedText,
              fontWeight: FontWeight.w600,
              height: 1.4,
              fontSize: 15,
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );

    if (!reduced) {
      content = TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: AppMotion.base,
        curve: AppMotion.curve,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 10 * (1 - t)),
            child: child,
          ),
        ),
        child: content,
      );
    }

    return Center(child: content);
  }
}

class _IconBlob extends StatelessWidget {
  const _IconBlob({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: 96,
      height: 96,
      decoration: BoxDecoration(
        color: tokens.chipFill,
        shape: BoxShape.circle,
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Icon(icon, size: 42, color: tokens.accent),
    );
  }
}
