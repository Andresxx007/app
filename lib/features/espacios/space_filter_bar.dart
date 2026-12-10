import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'space_providers.dart';

/// Filtro «Todo / espacio» para la lista Movimientos. No aparece mientras solo
/// exista «Personal». Los saldos de las cuentas no cambian: el espacio etiqueta.
class SpaceFilterBar extends ConsumerWidget {
  const SpaceFilterBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spaces = ref.watch(spacesProvider).asData?.value;
    if (spaces == null || spaces.length < 2) return const SizedBox.shrink();
    final active = ref.watch(activeSpaceProvider);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            key: const ValueKey('space-filter-all'),
            label: const Text('Todo'),
            selected: active == null,
            onSelected: (_) =>
                ref.read(activeSpaceProvider.notifier).set(null),
          ),
          for (final s in spaces)
            ChoiceChip(
              key: ValueKey('space-filter-${s.id}'),
              label: Text(s.name),
              selected: active == s.id,
              onSelected: (_) =>
                  ref.read(activeSpaceProvider.notifier).set(s.id),
            ),
        ],
      ),
    );
  }
}
