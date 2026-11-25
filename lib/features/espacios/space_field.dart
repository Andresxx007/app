import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import 'space_providers.dart';

/// Selector de espacio para los formularios (movimiento, transferencia,
/// recurrente). No aparece mientras solo exista «Personal».
///
/// Si [value] es nulo (movimiento nuevo), propone el último espacio usado y lo
/// avisa por [onChanged].
class SpaceField extends ConsumerStatefulWidget {
  const SpaceField({super.key, required this.value, required this.onChanged});

  final int? value;
  final ValueChanged<int> onChanged;

  @override
  ConsumerState<SpaceField> createState() => _SpaceFieldState();
}

class _SpaceFieldState extends ConsumerState<SpaceField> {
  bool _defaulted = false;

  Future<void> _applyDefault(List<Space> spaces) async {
    if (_defaulted || widget.value != null) return;
    _defaulted = true;
    final id = await lastUsedSpaceId(spaces);
    if (mounted && widget.value == null) widget.onChanged(id);
  }

  @override
  Widget build(BuildContext context) {
    final spaces = ref.watch(spacesProvider).asData?.value;
    if (spaces == null) return const SizedBox.shrink();
    _applyDefault(spaces);

    // Un movimiento viejo puede estar en un espacio archivado: se muestra igual.
    final all = ref.watch(allSpacesProvider).asData?.value ?? spaces;
    final shown = [
      for (final s in all)
        if (!s.archived || s.id == widget.value) s,
    ];
    if (shown.length < 2) return const SizedBox.shrink();

    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Espacio',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: t.text,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in shown)
                ChoiceChip(
                  label: Text(s.name),
                  selected: widget.value == s.id,
                  onSelected: (_) => widget.onChanged(s.id),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
