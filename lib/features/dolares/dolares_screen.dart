import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../finanzas/providers.dart';
import 'dolares_providers.dart';
import 'fx_ledger_repository.dart';
import '../../shared/friendly_error.dart';

/// Sin espacios de más: la moneda de la app va al final y a veces con
/// espacios duros alrededor.
String _clean(String s) => s.replaceAll('\u00a0', ' ').trim();

String _qty(int cents, String asset) => asset == 'USD'
    ? _clean(Money.format(cents, 'USD'))
    : '${Money.formatDecimal(cents / 100)} USDT';

String _bs(int cents) => _clean(Money.format(cents, 'BOB'));
String _signedBs(int cents) => '${cents < 0 ? '-' : '+'}${_bs(cents.abs())}';

String _day(DateTime d) => DateFormat('d MMM y', 'es_BO').format(d.toLocal());

/// Libro de dólares y USDT: lotes con su cambio, costo promedio y ganancia por
/// el cambio. Es una cuenta aparte de tus cuentas: nunca las corrige solo.
class DolaresScreen extends ConsumerStatefulWidget {
  const DolaresScreen({super.key});

  @override
  ConsumerState<DolaresScreen> createState() => _DolaresScreenState();
}

class _DolaresScreenState extends ConsumerState<DolaresScreen> {
  String _asset = 'USD';

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final summary = ref.watch(fxSummaryProvider(_asset));
    final lots = ref.watch(fxLotsProvider(_asset)).asData?.value ?? const [];
    final disposals =
        ref.watch(fxDisposalsProvider(_asset)).asData?.value ?? const [];
    final rate = ref.watch(fxLedgerRateProvider);
    final prefs = ref.watch(financePrefsProvider);
    final rates = ref.watch(fxRatesProvider).asData?.value;
    final rateDate = rates?.updatedAt(prefs.fxKind);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final usdAccounts = accounts
        .where((b) => b.account.currency == 'USD' && !b.account.archived)
        .fold<int>(0, (s, b) => s + b.balance);

    return Scaffold(
      appBar: AppBar(title: const Text('Dólares')),
      body: summary.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (s) => ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            safeBottom(context, extra: 24),
          ),
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'USD', label: Text('Dólares')),
                ButtonSegment(value: 'USDT', label: Text('USDT')),
              ],
              selected: {_asset},
              onSelectionChanged: (v) => setState(() => _asset = v.first),
            ),
            const SizedBox(height: 16),
            if (lots.isEmpty)
              _EmptyBook(asset: _asset, onAdd: () => _addLot(rate))
            else
              _SummaryCard(
                summary: s,
                rate: rate,
                rateDate: rateDate,
                onSetRate: () => context.push('/ajustes/tipo-cambio'),
              ),
            const SizedBox(height: 12),
            _DifferenceCard(
              asset: _asset,
              bookCents: s.bookCents,
              accountsCents: usdAccounts,
              onInitial: (diff) => _addLot(rate, initial: true, qty: diff),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _addLot(rate),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Agregar compra'),
                ),
                OutlinedButton.icon(
                  onPressed: s.bookCents > 0 ? () => _sell(rate) : null,
                  icon: const Icon(Icons.remove_rounded),
                  label: const Text('Registrar salida'),
                ),
              ],
            ),
            if (lots.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                'Lotes',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: t.text,
                ),
              ),
              const SizedBox(height: 8),
              for (final l in lots)
                _LotTile(lot: l, onDelete: () => _delete(l)),
            ],
            if (disposals.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                'Ventas y gastos',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: t.text,
                ),
              ),
              const SizedBox(height: 8),
              for (final d in disposals) _DisposalTile(view: d),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _addLot(int? rate, {bool initial = false, int? qty}) async {
    final res = await showDialog<_LotInput>(
      context: context,
      builder: (_) => _LotDialog(
        asset: _asset,
        initial: initial,
        initialQty: qty,
        suggestedRateE4: rate,
      ),
    );
    if (res == null || !mounted) return;
    try {
      await ref
          .read(fxLedgerRepositoryProvider)
          .addLot(
            asset: _asset,
            date: res.date,
            qtyCents: res.qtyCents,
            rateE4: res.rateE4,
            note: initial ? 'Saldo inicial' : null,
          );
    } on FxLedgerException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  Future<void> _sell(int? rate) async {
    final res = await showDialog<_LotInput>(
      context: context,
      builder: (_) =>
          _LotDialog(asset: _asset, sale: true, suggestedRateE4: rate),
    );
    if (res == null || res.rateE4 == null || !mounted) return;
    try {
      final d = await ref
          .read(fxLedgerRepositoryProvider)
          .sell(
            asset: _asset,
            qtyCents: res.qtyCents,
            sellRateE4: res.rateE4!,
            date: res.date,
          );
      if (!mounted) return;
      _snack(
        d.unknownCostCents > 0 && d.knownCostBobCents == 0
            ? 'Salida anotada. Esos dólares no tenían costo conocido.'
            : 'Salida anotada: ${d.gainBobCents >= 0 ? 'ganancia' : 'pérdida'} '
                  'de ${_bs(d.gainBobCents.abs())} por el cambio.',
      );
    } on FxLedgerException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  Future<void> _delete(FxLot lot) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar lote'),
        content: Text(
          '¿Eliminar el lote de ${_qty(lot.qtyCents, lot.asset)} del '
          '${_day(lot.date)}? No toca tus cuentas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(fxLedgerRepositoryProvider).deleteLot(lot.id);
    } on FxLedgerException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _EmptyBook extends StatelessWidget {
  const _EmptyBook({required this.asset, required this.onAdd});

  final String asset;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tu libro de ${asset == 'USD' ? 'dólares' : 'USDT'} está vacío',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: t.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Cada compra es un lote con su fecha y el cambio de ese día. Así '
            'puedes separar lo que ahorraste de lo que cambió el dólar. '
            'Nada se registra solo: tú decides qué anotar.',
            style: TextStyle(color: t.mutedText),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onAdd,
            child: const Text('Agregar una compra'),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.cardBorder),
      ),
      child: child,
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.summary,
    required this.rate,
    required this.rateDate,
    required this.onSetRate,
  });

  final FxSummary summary;
  final int? rate;
  final DateTime? rateDate;
  final VoidCallback onSetRate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = summary;
    final style = TextStyle(color: t.text, fontWeight: FontWeight.w700);
    final muted = TextStyle(color: t.mutedText);
    final gain = s.gainBobCents;

    String? phrase;
    if (s.knownCostCents > 0 && s.valueBobCents != null) {
      final diff = s.valueBobCents! - s.costBobCents;
      phrase =
          'Tus ${_qty(s.knownCostCents, s.asset)} te costaron '
          '${_bs(s.costBobCents)}. Hoy valen ${_bs(s.valueBobCents!)}: '
          '${_signedBs(diff)} por el cambio.';
    }

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('En el libro', style: muted),
          Text(
            _qty(s.bookCents, s.asset),
            key: const ValueKey('fx-book'),
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: t.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.averageRateE4 == null
                ? 'Costo promedio: sin costo conocido'
                : 'Costo promedio: Bs ${Money.formatRate(s.averageRateE4!)} '
                      'por ${s.asset == 'USD' ? 'dólar' : 'USDT'}',
            style: style,
          ),
          if (s.valueBobCents != null) ...[
            const SizedBox(height: 4),
            Text(
              'Valor hoy: ${_bs(s.valueBobCents!)}'
              '${rate == null ? '' : ' (cambio Bs ${Money.formatRate(rate!)}'
                        '${rateDate == null ? '' : ' del ${_day(rateDate!)}'})'}',
              style: style,
            ),
          ],
          if (gain != null) ...[
            const SizedBox(height: 4),
            Text(
              'Ganancia por el cambio: ${_signedBs(gain)}',
              key: const ValueKey('fx-gain'),
              style: style,
            ),
          ],
          if (phrase != null) ...[
            const SizedBox(height: 8),
            Text(phrase, key: const ValueKey('fx-phrase'), style: muted),
          ],
          if (rate == null && s.knownCostCents > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Guarda un tipo de cambio para ver cuánto valen hoy.',
              style: muted,
            ),
            TextButton(
              onPressed: onSetRate,
              child: const Text('Guardar tipo de cambio'),
            ),
          ],
          if (s.unknownCents > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${_qty(s.unknownCents, s.asset)} no tienen costo conocido: no '
              'entran en el costo promedio ni en la ganancia.',
              style: muted,
            ),
          ],
        ],
      ),
    );
  }
}

class _DifferenceCard extends StatelessWidget {
  const _DifferenceCard({
    required this.asset,
    required this.bookCents,
    required this.accountsCents,
    required this.onInitial,
  });

  final String asset;
  final int bookCents;
  final int accountsCents;
  final ValueChanged<int> onInitial;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (asset != 'USD') {
      return _Panel(
        child: Text(
          'USDT no tiene cuentas en la app: el libro es la única fuente de '
          'este saldo. Se valora con tu tipo de cambio guardado, igual que '
          'los dólares.',
          style: TextStyle(color: t.mutedText),
        ),
      );
    }
    final diff = fxLedgerDifferenceCents(
      accountsCents: accountsCents,
      bookCents: bookCents,
    );
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Libro y cuentas',
            style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
          ),
          const SizedBox(height: 6),
          Text(
            'Tus cuentas en dólares: ${_qty(accountsCents, 'USD')}',
            style: TextStyle(color: t.text),
          ),
          Text(
            'Libro: ${_qty(bookCents, 'USD')}',
            style: TextStyle(color: t.text),
          ),
          const SizedBox(height: 4),
          Text(
            diff == 0
                ? 'Coinciden.'
                : 'Diferencia: ${_qty(diff.abs(), 'USD')} '
                      '${diff > 0 ? 'más en tus cuentas que en el libro' : 'más en el libro que en tus cuentas'}.',
            key: const ValueKey('fx-diff'),
            style: TextStyle(color: t.text, fontWeight: FontWeight.w700),
          ),
          if (diff > 0) ...[
            const SizedBox(height: 4),
            Text(
              'Puedes anotar esos dólares como saldo inicial. La app nunca '
              'corrige la diferencia por su cuenta.',
              style: TextStyle(color: t.mutedText),
            ),
            TextButton(
              onPressed: () => onInitial(diff),
              child: const Text('Saldo inicial sin costo conocido'),
            ),
          ],
        ],
      ),
    );
  }
}

class _LotTile extends StatelessWidget {
  const _LotTile({required this.lot, required this.onDelete});

  final FxLot lot;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cost = lot.rateE4 == null
        ? 'sin costo conocido'
        : 'a Bs ${Money.formatRate(lot.rateE4!)}';
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: t.cardBorder),
      ),
      child: ListTile(
        title: Text(
          '${_qty(lot.qtyCents, lot.asset)} $cost',
          style: TextStyle(fontWeight: FontWeight.w700, color: t.text),
        ),
        subtitle: Text(
          '${_day(lot.date)} · quedan ${_qty(lot.remainingCents, lot.asset)}'
          '${lot.note == null ? '' : ' · ${lot.note}'}',
          style: TextStyle(color: t.mutedText),
        ),
        trailing: IconButton(
          tooltip: 'Eliminar lote',
          style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
          icon: Icon(Icons.delete_outline_rounded, color: t.mutedText),
          onPressed: onDelete,
        ),
      ),
    );
  }
}

class _DisposalTile extends StatelessWidget {
  const _DisposalTile({required this.view});

  final FxDisposalView view;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final d = view.disposal;
    final gain = d.costBobCents == null
        ? 'sin costo conocido'
        : '${d.proceedsBobCents - d.costBobCents! >= 0 ? 'ganancia' : 'pérdida'} '
              '${_bs((d.proceedsBobCents - d.costBobCents!).abs())}';
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      color: t.cardSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: t.cardBorder),
      ),
      child: ListTile(
        title: Text(
          '${_qty(d.qtyCents, view.lot.asset)} a Bs ${Money.formatRate(d.sellRateE4)}',
          style: TextStyle(fontWeight: FontWeight.w700, color: t.text),
        ),
        subtitle: Text(
          '${_day(d.date)} · $gain · del lote del ${_day(view.lot.date)}',
          style: TextStyle(color: t.mutedText),
        ),
      ),
    );
  }
}

class _LotInput {
  const _LotInput(this.qtyCents, this.rateE4, this.date);
  final int qtyCents;
  final int? rateE4;
  final DateTime date;
}

/// Compra a mano, saldo inicial o salida. Es un widget con estado propio para
/// que los controladores no se destruyan mientras el diálogo se cierra.
class _LotDialog extends StatefulWidget {
  const _LotDialog({
    required this.asset,
    this.sale = false,
    this.initial = false,
    this.initialQty,
    this.suggestedRateE4,
  });

  final String asset;
  final bool sale;
  final bool initial;
  final int? initialQty;
  final int? suggestedRateE4;

  @override
  State<_LotDialog> createState() => _LotDialogState();
}

class _LotDialogState extends State<_LotDialog> {
  late final TextEditingController _qty = TextEditingController(
    text: widget.initialQty == null
        ? ''
        : '${widget.initialQty! ~/ 100},'
              '${(widget.initialQty! % 100).toString().padLeft(2, '0')}',
  );
  late final TextEditingController _rate = TextEditingController(
    text: widget.sale && widget.suggestedRateE4 != null
        ? Money.formatRate(widget.suggestedRateE4!)
        : '',
  );
  DateTime _date = DateTime.now();
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _rate.dispose();
    super.dispose();
  }

  void _save() {
    int qty;
    try {
      qty = Money.parse(_qty.text);
    } catch (_) {
      qty = 0;
    }
    if (qty <= 0) {
      setState(() => _error = 'Escribe una cantidad mayor a cero.');
      return;
    }
    final rateText = _rate.text.trim();
    int? rate;
    if (rateText.isNotEmpty) {
      rate = Money.parseRateE4(rateText);
      if (rate <= 0) {
        setState(() => _error = 'Revisa el cambio.');
        return;
      }
    } else if (widget.sale) {
      setState(() => _error = 'Escribe el cambio al que salió.');
      return;
    }
    Navigator.pop(context, _LotInput(qty, rate, _date));
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.sale
        ? 'Registrar salida'
        : widget.initial
        ? 'Saldo inicial'
        : 'Agregar compra';
    final hint = widget.asset == 'USD' ? 'USD' : 'USDT';
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.sale)
              const Text(
                'Una venta o un gasto en dólares. Sale de los lotes más '
                'antiguos primero.',
              ),
            if (widget.initial)
              const Text(
                'Si no sabes a qué cambio los compraste, déjalo vacío: '
                'quedarán «sin costo conocido».',
              ),
            const SizedBox(height: 12),
            AmountField(
              controller: _qty,
              label: 'Cantidad',
              currencyHint: hint,
            ),
            const SizedBox(height: 12),
            AmountField(
              controller: _rate,
              label: widget.sale
                  ? 'Cambio al que salió'
                  : widget.initial
                  ? 'Cambio estimado (opcional)'
                  : 'Cambio de ese día',
              currencyHint: 'Bs',
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Fecha'),
              subtitle: Text(_day(_date)),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 1)),
                  locale: const Locale('es', 'BO'),
                );
                if (d != null) setState(() => _date = d);
              },
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}
