import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/capture/capture_providers.dart';

/// Franja visible mientras el modo diagnóstico está encendido. Avisa de que se
/// están guardando (solo en memoria) los textos de las apps marcadas.
class DiagnosticStrip extends ConsumerStatefulWidget {
  const DiagnosticStrip({super.key, this.margin = EdgeInsets.zero});

  final EdgeInsets margin;

  @override
  ConsumerState<DiagnosticStrip> createState() => _DiagnosticStripState();
}

class _DiagnosticStripState extends ConsumerState<DiagnosticStrip> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// Texto «quedan N min», redondeando hacia arriba.
  static String leftLabel(Duration left) {
    final mins = (left.inSeconds / 60).ceil();
    if (mins <= 1) return 'menos de 1 min';
    return '$mins min';
  }

  @override
  Widget build(BuildContext context) {
    final end = ref.watch(diagnosticProvider);
    if (end == null) {
      _tick?.cancel();
      _tick = null;
      return const SizedBox.shrink();
    }
    _tick ??= Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
    final tokens = context.tokens;
    final left = end.difference(DateTime.now());
    return Container(
      margin: widget.margin,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: tokens.warningSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.warning.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.bug_report_outlined, color: tokens.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Modo diagnóstico encendido: se guardan en memoria los textos de '
              'las apps que marcaste. Se apaga solo en ${leftLabel(left)}.',
              style: TextStyle(color: tokens.text, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: () => ref.read(diagnosticProvider.notifier).stop(),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
  }
}
