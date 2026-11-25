import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../core/money/split.dart';
import '../../core/share/collection_message.dart';
import '../../shared/widgets/amount_field.dart';
import '../finanzas/dictado/dictation_logic.dart';

/// Abre «Dividir con…». Devuelve el reparto confirmado o `null` si se cierra.
///
/// Los nombres se escriben a mano: la app nunca lee los contactos.
Future<SplitPlan?> showSplitSheet(
  BuildContext context, {
  required int totalCents,
  required String currency,
  SplitPlan? initial,
}) {
  return showModalBottomSheet<SplitPlan>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SplitSheet(
      totalCents: totalCents,
      currency: currency,
      initial: initial,
    ),
  );
}

enum _Mode { equal, amounts }

class SplitSheet extends StatefulWidget {
  const SplitSheet({
    super.key,
    required this.totalCents,
    required this.currency,
    this.initial,
  });

  final int totalCents;
  final String currency;
  final SplitPlan? initial;

  @override
  State<SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<SplitSheet> {
  static const _maxPeople = 30;

  final _nameCtl = TextEditingController();
  final List<String> _names = []; // sin «yo»
  final List<TextEditingController> _amountCtls = []; // con «yo» al inicio
  _Mode _mode = _Mode.equal;
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _amountCtls.add(TextEditingController());
    final initial = widget.initial;
    if (initial != null && initial.totalCents == widget.totalCents) {
      for (final s in initial.shares.skip(1)) {
        _names.add(s.name);
        _amountCtls.add(TextEditingController());
      }
      final equal = splitEqual(widget.totalCents, initial.shares.length);
      final sameAsEqual = [
        for (final s in initial.shares) s.cents,
      ].toString() == equal.toString();
      if (!sameAsEqual) {
        _mode = _Mode.amounts;
        for (var i = 0; i < initial.shares.length; i++) {
          _amountCtls[i].text = centsToField(initial.shares[i].cents);
        }
      }
    }
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    for (final c in _amountCtls) {
      c.dispose();
    }
    super.dispose();
  }

  int get _people => _names.length + 1;

  void _addName() {
    final name = _nameCtl.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Escribe un nombre.');
      return;
    }
    if (_names.any((n) => n.toLowerCase() == name.toLowerCase())) {
      setState(() => _nameError = 'Ya agregaste a $name.');
      return;
    }
    if (_people >= _maxPeople) {
      setState(() => _nameError = 'Máximo $_maxPeople personas.');
      return;
    }
    setState(() {
      _names.add(name);
      _amountCtls.add(TextEditingController());
      _nameCtl.clear();
      _nameError = null;
      if (_mode == _Mode.amounts) _fillEqual();
    });
  }

  void _removeName(int index) {
    setState(() {
      _names.removeAt(index);
      _amountCtls.removeAt(index + 1).dispose();
      if (_mode == _Mode.amounts) _fillEqual();
    });
  }

  void _fillEqual() {
    final parts = splitEqual(widget.totalCents, _people);
    for (var i = 0; i < parts.length; i++) {
      _amountCtls[i].text = centsToField(parts[i]);
    }
  }

  /// Los montos tal como están ahora; `null` si algún texto no es un monto.
  List<int>? _currentParts() {
    if (_mode == _Mode.equal) return splitEqual(widget.totalCents, _people);
    final out = <int>[];
    for (final c in _amountCtls) {
      try {
        out.add(Money.parse(c.text));
      } catch (_) {
        return null;
      }
    }
    return out;
  }

  String? _problem(List<int>? parts) {
    if (_names.isEmpty) return 'Agrega al menos a una persona.';
    if (parts == null) return 'Hay un monto que no se entiende.';
    return validateSplit(totalCents: widget.totalCents, parts: parts);
  }

  void _confirm(List<int> parts) {
    final plan = SplitPlan(
      totalCents: widget.totalCents,
      currency: widget.currency,
      shares: [
        SplitShare(name: 'Yo', cents: parts.first, isMe: true),
        for (var i = 0; i < _names.length; i++)
          SplitShare(name: _names[i], cents: parts[i + 1]),
      ],
    );
    Navigator.of(context).pop(plan);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final parts = _currentParts();
    final problem = _problem(parts);
    final total = plainMoney(widget.totalCents, widget.currency);
    final sum = parts?.fold<int>(0, (s, p) => s + p);

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Dividir con…', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Total: $total. Escribe los nombres de quienes te deben una parte. '
              'Tu parte queda como gasto y la de cada uno como un préstamo que '
              'te deben. Los nombres no salen de este teléfono.',
              style: TextStyle(color: tokens.mutedText),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('dividir-nombre'),
                    controller: _nameCtl,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addName(),
                    onChanged: (_) {
                      if (_nameError != null) setState(() => _nameError = null);
                    },
                    decoration: InputDecoration(
                      labelText: 'Nombre',
                      errorText: _nameError,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FilledButton(
                    key: const ValueKey('dividir-agregar'),
                    style: FilledButton.styleFrom(minimumSize: const Size(44, 52)),
                    onPressed: _addName,
                    child: const Text('Agregar'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SegmentedButton<_Mode>(
              key: const ValueKey('dividir-modo'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _Mode.equal,
                  label: Text('En partes iguales'),
                ),
                ButtonSegment(value: _Mode.amounts, label: Text('Por montos')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() {
                _mode = s.first;
                if (_mode == _Mode.amounts) _fillEqual();
              }),
            ),
            const SizedBox(height: 12),
            _personRow(
              tokens,
              label: 'Yo',
              index: 0,
              cents: parts == null || parts.isEmpty ? null : parts[0],
            ),
            for (var i = 0; i < _names.length; i++)
              _personRow(
                tokens,
                label: _names[i],
                index: i + 1,
                cents: parts == null || parts.length <= i + 1 ? null : parts[i + 1],
                onRemove: () => _removeName(i),
              ),
            const SizedBox(height: 8),
            if (_mode == _Mode.amounts && sum != null)
              Text(
                'Suma: ${plainMoney(sum, widget.currency)} de $total',
                key: const ValueKey('dividir-suma'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: sum == widget.totalCents ? tokens.income : tokens.warning,
                ),
              ),
            if (problem != null && _names.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  problem,
                  key: const ValueKey('dividir-error'),
                  style: TextStyle(
                    color: tokens.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            FilledButton(
              key: const ValueKey('dividir-listo'),
              style: FilledButton.styleFrom(minimumSize: const Size(44, 52)),
              onPressed: problem == null && parts != null
                  ? () => _confirm(parts)
                  : null,
              child: const Text('Listo'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _personRow(
    AppTokens tokens, {
    required String label,
    required int index,
    required int? cents,
    VoidCallback? onRemove,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 8),
          if (_mode == _Mode.equal)
            Text(
              cents == null ? '' : plainMoney(cents, widget.currency),
              key: ValueKey('dividir-parte-$index'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            )
          else
            SizedBox(
              width: 140,
              child: AmountField(
                key: ValueKey('dividir-monto-$index'),
                controller: _amountCtls[index],
                label: 'Monto',
                currencyHint: widget.currency == 'USD' ? 'USD' : 'Bs',
                onChanged: (_) => setState(() {}),
              ),
            ),
          if (onRemove != null)
            IconButton(
              key: ValueKey('dividir-quitar-$index'),
              tooltip: 'Quitar a $label',
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded),
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}
