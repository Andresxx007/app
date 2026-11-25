import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/bcb_rate.dart';
import '../../core/money/fx_service.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'providers.dart';

class FxSettingsScreen extends ConsumerStatefulWidget {
  const FxSettingsScreen({super.key});

  @override
  ConsumerState<FxSettingsScreen> createState() => _FxSettingsScreenState();
}

class _FxSettingsScreenState extends ConsumerState<FxSettingsScreen> {
  final _official = TextEditingController();
  final _parallel = TextEditingController();
  var _srcOfficial = 'oficial';
  var _srcParallel = 'paralelo';
  var _loaded = false;
  var _saving = false;
  var _fetching = false;

  @override
  void dispose() {
    _official.dispose();
    _parallel.dispose();
    super.dispose();
  }

  void _hydrate(FxRates r) {
    if (_loaded) return;
    _loaded = true;
    _official.text =
        (r.officialE4 ?? 0) > 0 ? Money.formatRate(r.officialE4!) : '';
    _parallel.text =
        (r.parallelE4 ?? 0) > 0 ? Money.formatRate(r.parallelE4!) : '';
    _srcOfficial = r.officialSource;
    _srcParallel = r.parallelSource;
  }

  int? _read(TextEditingController c) {
    final t = c.text.trim();
    if (t.isEmpty) return null;
    final v = Money.parseRateE4(t);
    if (v <= 0) throw const FormatException('Tipo de cambio inválido');
    return v;
  }

  Future<void> _fetchBcb() async {
    setState(() => _fetching = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await const BcbRateClient().fetch();
      if (!mounted) return;
      setState(() {
        _official.text = Money.formatRate(r.rateE4);
        _srcOfficial = 'oficial';
      });
      final when = r.publishedOn == null
          ? ''
          : ' del ${DateFormat("d MMM", 'es_BO').format(r.publishedOn!)}';
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'El BCB publica Bs ${Money.formatRate(r.rateE4)}$when. '
            'Revísalo y toca Guardar.',
          ),
        ),
      );
    } on BcbRateException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No se pudo consultar el BCB. Escríbelo a mano.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _fetching = false);
    }
  }

  Future<void> _save(String principalKind) async {
    int? official;
    int? parallel;
    try {
      official = _read(_official);
      parallel = _read(_parallel);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Revisa los valores del tipo de cambio')),
      );
      return;
    }
    final principal = principalKind == 'parallel' ? parallel : official;
    if (principal == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Escribe el tipo de cambio principal'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final fx = ref.read(fxServiceProvider);
      if (official != null) {
        await fx.setRate(
          kind: 'official',
          bobPerUsdE4: official,
          sourceLabel: _srcOfficial,
        );
      }
      if (parallel != null) {
        await fx.setRate(
          kind: 'parallel',
          bobPerUsdE4: parallel,
          sourceLabel: _srcParallel,
        );
      }
      ref.invalidate(fxRatesProvider);
      ref.invalidate(monthSummaryProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tipo de cambio guardado')),
      );
      context.pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rates = ref.watch(fxRatesProvider);
    final prefs = ref.watch(financePrefsProvider);
    final tokens = context.tokens;
    final principalKind = prefs.fxKind;
    final secondKind = principalKind == 'parallel' ? 'official' : 'parallel';

    rates.whenData(_hydrate);

    Widget field(String kind, {required bool principal}) {
      final isOfficial = kind == 'official';
      final controller = isOfficial ? _official : _parallel;
      final src = isOfficial ? _srcOfficial : _srcParallel;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: principal
                  ? 'Bs por 1 USD (principal)'
                  : 'Bs por 1 USD (segundo, opcional)',
              hintText: 'Ej. 11,78',
              prefixText: 'Bs ',
            ),
          ),
          const SizedBox(height: 10),
          Text('Origen', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final label in fxSourceLabels)
                ChoiceChip(
                  label: Text(fxSourceDisplay(label)),
                  selected: src == label,
                  onSelected: (_) => setState(() {
                    if (isOfficial) {
                      _srcOfficial = label;
                    } else {
                      _srcParallel = label;
                    }
                  }),
                ),
            ],
          ),
          if (isOfficial) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 48),
              ),
              onPressed: _fetching ? null : _fetchBcb,
              icon: _fetching
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_download_outlined),
              label: Text(
                _fetching ? 'Consultando…' : 'Traer el oficial del BCB',
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Hace una sola consulta a la página pública del BCB cuando tocas '
              'el botón. No se guarda nada hasta que toques Guardar.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Tipo de cambio')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context)),
        children: [
          Text(
            'Escribe el tipo de cambio que usas. Bitácora guarda su fecha para '
            'avisarte cuando esté viejo: el cambio se mueve a diario.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          rates.maybeWhen(
            data: (r) {
              final used = r.activeKind(principalKind);
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  used == null
                      ? 'Todavía no guardaste ninguno.'
                      : 'Ahora: Bs ${Money.formatRate(r.activeE4(principalKind))} '
                          '· ${fxSourceDisplay(r.sourceOf(used))} '
                          '· ${r.freshnessLabel(principalKind)}',
                  style: TextStyle(
                    color: used == null ? tokens.warning : tokens.mutedText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
          const SizedBox(height: 20),
          Text(
            'Principal para los totales',
            style: Theme.of(context).textTheme.titleMedium,
          ),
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
              ref.read(financePrefsProvider.notifier).setFxPreference(s.first);
            },
          ),
          const SizedBox(height: 18),
          field(principalKind, principal: true),
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: (secondKind == 'parallel'
                          ? _parallel.text
                          : _official.text)
                      .trim()
                      .isNotEmpty,
              title: Text(
                'Agregar un segundo valor (opcional)',
                style: TextStyle(
                  color: tokens.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: field(secondKind, principal: false),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              color: tokens.cardSurface,
              border: Border.all(color: tokens.cardBorder),
            ),
            child: Text(
              'Los movimientos guardan su moneda original. El tipo de cambio '
              'solo convierte totales en pantalla.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : () => _save(principalKind),
            child: Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
        ],
      ),
    );
  }
}
