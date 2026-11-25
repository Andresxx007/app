import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import 'hoy_providers.dart';
import 'hoy_repository.dart';

/// Líneas cortas de la tarjeta (solo con datos reales).
List<String> hoyCardLines(HoyData d) {
  final lines = <String>[];
  final waiting = d.pendingRecurring.length;
  if (waiting > 0) {
    lines.add(
      waiting == 1
          ? '1 pago espera tu respuesta'
          : '$waiting pagos esperan tu respuesta',
    );
  }
  final loans = d.dues.where((x) => x.isLoan).length;
  if (loans > 0) {
    lines.add(loans == 1 ? '1 préstamo por atender' : '$loans préstamos por atender');
  }
  final tomorrow = d.dues
      .where((x) => x.isRecurring && x.date.isAfter(d.today))
      .length;
  if (tomorrow > 0) {
    lines.add(tomorrow == 1 ? '1 pago vence mañana' : '$tomorrow pagos vencen mañana');
  }
  if (d.agenda.isNotEmpty) {
    lines.add(
      d.agenda.length == 1
          ? '1 cosa en tu agenda'
          : '${d.agenda.length} cosas en tu agenda',
    );
  }
  if (d.budget != null) {
    lines.add('Hoy puedes gastar ${Money.format(d.budget!.allowanceCents, 'BOB')}');
  }
  return lines;
}

/// Tarjeta «Hoy» del Resumen. Toca para ver el detalle.
class HoyCard extends ConsumerWidget {
  const HoyCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final hoy = ref.watch(hoyProvider);
    final theme = Theme.of(context);

    final data = hoy.asData?.value;
    final lines = data == null ? <String>[] : hoyCardLines(data);

    return Semantics(
      button: true,
      label: 'Hoy. Toca para ver el detalle.',
      child: Container(
        decoration: BoxDecoration(
          color: tokens.cardSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: tokens.cardBorder),
          boxShadow: tokens.cardShadows,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => context.push('/hoy'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
              child: Row(
                children: [
                  Icon(Icons.today_rounded, color: tokens.accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hoy',
                          style: theme.textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        if (data == null)
                          Text('…', style: theme.textTheme.bodyMedium)
                        else if (lines.isEmpty)
                          Text(
                            'No tienes nada pendiente para hoy.',
                            style: theme.textTheme.bodyMedium,
                          )
                        else
                          for (final l in lines.take(3))
                            Text(l, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: tokens.mutedText),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
