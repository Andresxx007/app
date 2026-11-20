import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import 'providers.dart';

class FxSettingsScreen extends ConsumerStatefulWidget {
  const FxSettingsScreen({super.key});

  @override
  ConsumerState<FxSettingsScreen> createState() => _FxSettingsScreenState();
}

class _FxSettingsScreenState extends ConsumerState<FxSettingsScreen> {
  final _official = TextEditingController();
  final _parallel = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _official.dispose();
    _parallel.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    int official;
    int parallel;
    try {
      official = Money.parseRateE4(_official.text);
      parallel = Money.parseRateE4(_parallel.text);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Revisa los valores del tipo de cambio')),
      );
      return;
    }
    if (official <= 0 || parallel <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Los tipos deben ser mayores a 0')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final fx = ref.read(fxServiceProvider);
      await fx.setRate(kind: 'official', bobPerUsdE4: official);
      await fx.setRate(kind: 'parallel', bobPerUsdE4: parallel);
      ref.invalidate(fxRatesProvider);
      ref.invalidate(monthSummaryProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tipo de cambio actualizado')),
      );
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rates = ref.watch(fxRatesProvider);
    final prefs = ref.watch(financePrefsProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;

    ref.listen(fxRatesProvider, (prev, next) {
      next.whenData((r) {
        if (!_loaded) {
          _official.text = Money.formatRate(r.officialE4);
          _parallel.text = Money.formatRate(r.parallelE4);
          _loaded = true;
        }
      });
    });
    if (!_loaded) {
      rates.whenData((r) {
        _official.text = Money.formatRate(r.officialE4);
        _parallel.text = Money.formatRate(r.parallelE4);
        _loaded = true;
      });
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Tipo de cambio')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'Defines tú el tipo oficial y el paralelo. No usamos APIs: refleja tu realidad en Bolivia.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          Text('Usar para totales',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<FxPreference>(
            segments: const [
              ButtonSegment(
                value: FxPreference.official,
                label: Text('Oficial'),
              ),
              ButtonSegment(
                value: FxPreference.parallel,
                label: Text('Paralelo'),
              ),
            ],
            selected: {prefs.fxPreference},
            onSelectionChanged: (s) {
              ref
                  .read(financePrefsProvider.notifier)
                  .setFxPreference(s.first);
            },
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _official,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Oficial (Bs por 1 USD)',
              hintText: '6,96',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _parallel,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Paralelo (Bs por 1 USD)',
              hintText: '10,00',
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: dark ? const Color(0xFF0A3366) : Colors.white,
              border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .outline
                    .withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              'Los movimientos guardan su moneda original. El tipo de cambio solo convierte totales en pantalla.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: dark ? Colors.white70 : AppColors.navy,
                  ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar tipos'),
          ),
        ],
      ),
    );
  }
}
