import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'hoy_providers.dart';
import 'hoy_repository.dart';
import 'hoy_screen.dart';

String _sum(Map<String, int> byCurrency) {
  if (byCurrency.isEmpty) return Money.format(0, 'BOB');
  return [
    for (final cur in const ['BOB', 'USD'])
      if (byCurrency[cur] != null) Money.format(byCurrency[cur]!, cur),
  ].join(' y ');
}

String closeDayMovementsLabel(int n) => n == 0
    ? 'Hoy no anotaste movimientos.'
    : 'Anotaste $n ${n == 1 ? 'movimiento' : 'movimientos'}.';

/// Se abre desde el aviso «¿Cerramos el día?».
class CierreScreen extends ConsumerWidget {
  const CierreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(closeDayProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Cierre del día')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No se pudo armar el cierre. Cierra y vuelve a abrir la app.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (d) => _CierreBody(data: d),
      ),
    );
  }
}

class _CierreBody extends StatelessWidget {
  const _CierreBody({required this.data});
  final CloseDayData data;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final totals = data.totals;
    final today = data.hoy.today;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, safeBottom(context) + 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Text(
            hoyHeader(today),
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        HoySection(
          title: 'Lo de hoy',
          children: [
            _Line(
              icon: Icons.south_west_rounded,
              color: tokens.expense,
              label: 'Gastaste',
              value: _sum(totals.spent),
            ),
            _Line(
              icon: Icons.north_east_rounded,
              color: tokens.income,
              label: 'Cobraste',
              value: _sum(totals.collected),
            ),
            const SizedBox(height: 4),
            Text(
              closeDayMovementsLabel(totals.movements),
              style: theme.textTheme.bodyMedium?.copyWith(color: tokens.mutedText),
            ),
            if (totals.movements == 0) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () => context.push('/movimientos/nuevo'),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Anotar un movimiento'),
              ),
            ],
          ],
        ),
        if (data.pending.isNotEmpty)
          HoySection(
            title: 'Pendiente de confirmar',
            children: [
              for (final d in data.pending) HoyDueRow(due: d, today: today),
            ],
          ),
        HoySection(
          title: 'Para mañana',
          children: [
            if (data.dueTomorrow.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'Mañana no vence nada.',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: tokens.mutedText),
                ),
              )
            else
              for (final d in data.dueTomorrow) HoyDueRow(due: d, today: today),
          ],
        ),
        if (data.hoy.phrases.isNotEmpty)
          HoySection(
            title: 'En palabras',
            children: [
              for (final p in data.hoy.phrases)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(p, style: theme.textTheme.bodyLarge),
                ),
            ],
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/resumen'),
          child: const Text('Listo'),
        ),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
