import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/db/database.dart';
import '../../../core/money/money.dart';
import '../../../core/money/quick_entry_parser.dart';
import '../../../core/security/lock_timeout.dart';
import '../../../shared/friendly_error.dart';
import '../../../shared/widgets/amount_field.dart';
import '../../../shared/widgets/safe_bottom.dart';
import '../../notas/notes_providers.dart';
import '../../notas/voice_service.dart';
import '../../cuenta/module_settings.dart';
import '../../garaje/garaje_providers.dart';
import '../../libreta/libreta_providers.dart';
import '../data/finance_repository.dart';
import '../providers.dart';
import 'dictation_logic.dart';

/// Escucha una frase. Devuelve lo oído, o nulo si se canceló.
Future<String?> listenMoneyPhrase(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _ListenSheet(),
  );
}

/// Desde Resumen: escuchar → tarjeta de confirmación (o formulario de préstamo).
/// Nada se guarda sin tocar «Guardar».
Future<void> startMoneyDictation(BuildContext context) async {
  final text = await listenMoneyPhrase(context);
  if (text == null || text.isEmpty || !context.mounted) return;
  final entry = QuickEntryParser.parse(text);
  final loan = LoanPrefill.fromEntry(entry);
  if (loan != null) {
    context.push('/prestamos/nuevo', extra: loan);
    return;
  }
  final tab = TabChargePrefill.fromEntry(entry);
  if (tab != null) {
    await showTabChargeCard(context, prefill: tab, transcript: text);
    return;
  }
  final fuel = FuelFillPrefill.fromEntry(entry);
  if (fuel != null) {
    await openFuelFillFromDictation(context, prefill: fuel);
    return;
  }
  if (!entry.isComplete && !entry.ambiguousAmount) {
    final again = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('«$text»'),
        content: const Text(dictationNoAmount),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Escribirlo'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Decirlo de nuevo'),
          ),
        ],
      ),
    );
    if (again == null || !context.mounted) return;
    if (again) return startMoneyDictation(context);
  }
  await showDictationCard(context, entry: entry, transcript: text);
}

Future<void> showDictationCard(
  BuildContext context, {
  required ParsedEntry entry,
  required String transcript,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DictationCard(entry: entry, transcript: transcript),
  );
}

Future<void> showTabChargeCard(
  BuildContext context, {
  required TabChargePrefill prefill,
  required String transcript,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => TabChargeCard(prefill: prefill, transcript: transcript),
  );
}

/// Abre la carga de combustible (o el Garaje si aún no hay vehículo).
Future<void> openFuelFillFromDictation(
  BuildContext context, {
  required FuelFillPrefill prefill,
}) async {
  final container = ProviderScope.containerOf(context);
  final garajeOn = await ModuleSettings.isGarajeEnabled();
  if (!context.mounted) return;
  if (!garajeOn) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Activa Garaje en Módulos para anotar combustible')),
    );
    return;
  }
  final vehicles =
      await container.read(garajeRepositoryProvider).watchVehicles().first;
  if (!context.mounted) return;
  if (vehicles.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Primero agrega un vehículo en Garaje')),
    );
    context.push('/cuenta/garaje');
    return;
  }
  Vehicle? pick;
  for (final v in vehicles) {
    if (v.fuelType == prefill.fuelType) {
      pick = v;
      break;
    }
  }
  pick ??= vehicles.first;
  context.push(
    '/cuenta/garaje/${pick.id}/carga',
    extra: prefill.amountCents,
  );
}

/// Confirma un cargo de fiado dictado («fié 25 en doña Rosa»).
class TabChargeCard extends ConsumerStatefulWidget {
  const TabChargeCard({
    super.key,
    required this.prefill,
    required this.transcript,
  });
  final TabChargePrefill prefill;
  final String transcript;

  @override
  ConsumerState<TabChargeCard> createState() => _TabChargeCardState();
}

class _TabChargeCardState extends ConsumerState<TabChargeCard> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  int? _tabId;
  var _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.prefill.amountCents;
    _amount = TextEditingController(
      text: c == null ? '' : centsToField(c),
    );
    _note = TextEditingController();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final tabId = _tabId;
    if (tabId == null) {
      setState(() => _error = 'Elige el fiado.');
      return;
    }
    int cents;
    try {
      cents = Money.parse(_amount.text);
    } on FormatException {
      setState(() => _error = 'Revisa el monto.');
      return;
    }
    if (cents <= 0) {
      setState(() => _error = 'El monto debe ser mayor a 0.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(libretaRepositoryProvider).addCharge(
            tabId: tabId,
            amountCents: cents,
            description: _note.text,
            date: dictationDate(DateTime.now(), widget.prefill.daysAgo),
          );
      ref.invalidate(tabBalanceProvider(tabId));
      ref.invalidate(fiadoPendingProvider);
      ref.invalidate(tabsClosingSoonProvider);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(content: Text('Fiado anotado')),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'No se pudo guardar. Inténtalo de nuevo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottom =
        MediaQuery.viewInsetsOf(context).bottom + safeBottom(context);
    final tabs = ref.watch(openTabsProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottom + 16),
      child: tabs.when(
        loading: () => const SizedBox(
          height: 160,
          child: Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => const Text(loadErrorText),
        data: (list) {
          final matched = matchTabByHint(
            widget.prefill.storeHint,
            [for (final t in list) (t.id, t.name)],
          );
          final tabId = _tabId ?? matched ?? (list.isEmpty ? null : list.first.id);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Anotar fiado',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                '«${widget.transcript}»',
                style: TextStyle(color: tokens.mutedText, fontSize: 13),
              ),
              const SizedBox(height: 12),
              if (list.isEmpty)
                Text(
                  'Primero crea un fiado en Libreta.',
                  style: TextStyle(color: tokens.mutedText),
                )
              else
                DropdownButtonFormField<int>(
                  key: ValueKey('dict-tab-$tabId'),
                  initialValue: tabId,
                  decoration: const InputDecoration(labelText: 'Fiado'),
                  items: [
                    for (final t in list)
                      DropdownMenuItem(value: t.id, child: Text(t.name)),
                  ],
                  onChanged: (v) => setState(() => _tabId = v),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _amount,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Monto (Bs)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Concepto (opcional)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: tokens.expense)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving || list.isEmpty
                    ? null
                    : () {
                        _tabId = tabId;
                        _save();
                      },
                child: Text(_saving ? 'Guardando…' : 'Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ListenSheet extends ConsumerStatefulWidget {
  const _ListenSheet();

  @override
  ConsumerState<_ListenSheet> createState() => _ListenSheetState();
}

class _ListenSheetState extends ConsumerState<_ListenSheet> {
  late final VoiceService _voice;
  String _text = '';
  String? _error;
  bool _listening = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _voice = ref.read(voiceServiceProvider);
    _start();
  }

  @override
  void dispose() {
    if (_voice.isListening) _voice.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _text = '';
      _done = false;
    });
    final ok = await ExternalActivity.run(_voice.ensureReady);
    if (!mounted) return;
    if (!ok) {
      setState(() => _error = _voice.lastError ?? dictationNoSpanish);
      return;
    }
    final locale = pickMoneyLocale(await _voice.localeIds());
    if (!mounted) return;
    if (locale == null) {
      setState(() => _error = dictationNoSpanish);
      return;
    }
    setState(() => _listening = true);
    await _voice.start(
      localeId: locale,
      once: true,
      onText: (t) {
        if (mounted) setState(() => _text = t);
      },
      onStatus: (s) {
        if (!mounted || _done) return;
        if (!_voice.isListening &&
            (s == 'done' || s == 'notListening' || s == 'error')) {
          _finish();
        }
      },
    );
  }

  Future<void> _finish() async {
    if (_done) return;
    _done = true;
    final text = (await _voice.stop()).trim();
    if (!mounted) return;
    if (text.isEmpty) {
      setState(() {
        _listening = false;
        _error = 'No te escuché. Toca «Intentar de nuevo» y habla cerca del '
            'teléfono.';
      });
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final error = _error;
    final title = error ??
        (_listening ? 'Te escucho…' : 'Preparando el micrófono…');
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, safeBottom(context) + 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (error == null ? tokens.accent : tokens.warning)
                  .withValues(alpha: 0.12),
            ),
            child: Icon(
              error == null ? Icons.mic_rounded : Icons.mic_off_rounded,
              size: 40,
              color: error == null ? tokens.accent : tokens.warning,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (error == null) ...[
            const SizedBox(height: 4),
            Text(
              'Por ejemplo: «Gasté 20 en el mercado con QR»',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: tokens.mutedText),
            ),
          ],
          if (_text.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: tokens.chipFill,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(_text, style: theme.textTheme.bodyLarge),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ),
              if (error != null && error != dictationNoSpanish) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _start,
                    child: const Text('Intentar de nuevo'),
                  ),
                ),
              ] else if (_listening) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _finish,
                    child: const Text('Listo'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

List<DictationAccount> dictationAccounts(List<AccountBalance> list) => [
      for (final b in list)
        DictationAccount(
          id: b.account.id,
          name: b.account.name,
          type: b.account.type,
          currency: b.account.currency,
        ),
    ];

/// Tarjeta de confirmación: todo se puede corregir antes de «Guardar».
class DictationCard extends ConsumerStatefulWidget {
  const DictationCard({
    super.key,
    required this.entry,
    required this.transcript,
    this.now,
  });

  final ParsedEntry entry;
  final String transcript;
  final DateTime? now;

  @override
  ConsumerState<DictationCard> createState() => _DictationCardState();
}

class _DictationCardState extends ConsumerState<DictationCard> {
  late String _kind;
  late String _currency;
  late DateTime _date;
  late final TextEditingController _amount;
  late final TextEditingController _concept;
  final _rate = TextEditingController();
  List<AccountBalance> _accounts = const [];
  int? _accountId;
  int? _lastUsed;
  int? _categoryId;
  List<(int, String)> _categories = const [];

  /// El usuario eligió la categoría a mano: ya no se cambia sola.
  bool _categoryManual = false;
  bool _categoryAuto = false;
  int _matchRun = 0;
  int _savedRate = 0;
  String _savedKind = 'official';
  bool _ready = false;
  bool _saving = false;
  String? _error;

  ParsedEntry get _entry => widget.entry;

  @override
  void initState() {
    super.initState();
    _kind = _entry.kind == EntryKind.income ? 'income' : 'expense';
    _currency = _entry.currency;
    _date = dictationDate(widget.now ?? DateTime.now(), _entry.daysAgo);
    _amount = TextEditingController(
      text: _entry.amountCents == null ? '' : centsToField(_entry.amountCents!),
    );
    _concept = TextEditingController(text: dictationConcept(_entry.what));
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    _concept.dispose();
    _rate.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(financeRepositoryProvider);
    final accounts = await repo.watchAccountBalances().first;
    final last = await repo.lastUsedAccountId();
    final rates = await ref.read(fxServiceProvider).watchRates().first;
    final prefs = ref.read(financePrefsProvider);
    if (!mounted) return;
    _savedKind = prefs.fxKind;
    _savedRate = rates.activeE4(prefs.fxKind);
    final rate = _entry.rateE4 ?? _savedRate;
    if (rate > 0) _rate.text = Money.formatRate(rate);
    setState(() {
      _accounts = accounts;
      _lastUsed = last;
      _accountId = resolveDictationAccount(
        accounts: dictationAccounts(accounts),
        currency: _entry.currency,
        hint: _entry.accountHint,
        lastUsedId: last,
      );
      _ready = true;
    });
    await _matchCategory();
  }

  /// Elige la categoría por lo dicho y por lo que usaste antes con ese
  /// concepto. Si el usuario ya eligió una a mano, solo refresca la lista.
  Future<void> _matchCategory() async {
    final run = ++_matchRun;
    final repo = ref.read(financeRepositoryProvider);
    final kind = _kind;
    final concept = _concept.text;
    final cats = await repo.watchCategories(kind).first;
    final history = await repo.categoryUsedForNote(kind, concept);
    if (!mounted || run != _matchRun) return;
    final list = [for (final c in cats) (c.id, c.name)];
    setState(() {
      _categories = list;
      if (_categoryManual && list.any((c) => c.$1 == _categoryId)) return;
      _categoryManual = false;
      _categoryId = matchDictationCategory(
        concept,
        list,
        transcript: widget.transcript,
        historyId: history,
      );
      _categoryAuto = _categoryId != null;
    });
  }

  AccountBalance? get _account {
    for (final b in _accounts) {
      if (b.account.id == _accountId) return b;
    }
    return null;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 1)),
    );
    if (d == null) return;
    setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
  }

  Future<void> _save() async {
    final acc = _account;
    if (acc == null) {
      setState(() => _error = 'Elige una cuenta.');
      return;
    }
    final r = prepareDictationSave(
      amountText: _amount.text,
      currency: _currency,
      accountCurrency: acc.account.currency,
      rateText: _rate.text,
      concept: _concept.text,
      savedRateE4: _savedRate,
      savedFxKind: _savedKind,
    );
    final save = r.save;
    if (save == null) {
      setState(() => _error = r.error);
      return;
    }
    if (_kind == 'expense' && save.amount > acc.balance) {
      setState(() => _error = 'Saldo insuficiente en ${acc.account.name} '
          '(${Money.format(acc.balance, acc.account.currency)}).');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(financeRepositoryProvider).addTransaction(
            accountId: acc.account.id,
            kind: _kind,
            amount: save.amount,
            date: _date,
            categoryId: _categoryId,
            note: save.note,
            fxRateE4: save.fxRateE4,
            fxKind: save.fxKind,
          );
      ref.invalidate(monthSummaryProvider);
      ref.invalidate(accountsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(allTransactionsProvider);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(_kind == 'expense' ? 'Gasto guardado' : 'Ingreso guardado'),
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'No se pudo guardar. Inténtalo de nuevo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom + safeBottom(context);
    if (!_ready) {
      return const SizedBox(
        height: 200,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final acc = _account;
    final cross = acc != null && acc.account.currency != _currency;
    String? notice;
    if (_entry.ambiguousAmount) {
      notice = dictationAmbiguous;
    } else if (!_entry.isComplete) {
      notice = dictationNoAmount;
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Revisa antes de guardar',
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Escuché: «${widget.transcript}»',
              style: theme.textTheme.bodyMedium?.copyWith(color: tokens.mutedText),
            ),
            if (notice != null) ...[
              const SizedBox(height: 10),
              _Notice(text: notice),
            ],
            if (_entry.dollarPurchase) ...[
              const SizedBox(height: 10),
              _dollarPurchaseBox(context),
            ],
            const SizedBox(height: 14),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'expense', label: Text('Gasto')),
                ButtonSegment(value: 'income', label: Text('Ingreso')),
              ],
              selected: {_kind},
              onSelectionChanged: (s) {
                setState(() {
                  _kind = s.first;
                  _categoryManual = false;
                });
                _matchCategory();
              },
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AmountField(
                    key: const ValueKey('dictation-amount'),
                    controller: _amount,
                    label: 'Monto',
                    currencyHint: _currency == 'USD' ? 'USD' : 'Bs',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'BOB', label: Text('Bs')),
                      ButtonSegment(value: 'USD', label: Text('USD')),
                    ],
                    selected: {_currency},
                    onSelectionChanged: (s) => setState(() => _currency = s.first),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('dictation-concept'),
              controller: _concept,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Concepto',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
              onChanged: (_) {
                if (!_categoryManual) _matchCategory();
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              key: ValueKey('dictation-category-$_kind-${_categoryId ?? 'none'}'),
              initialValue: _categories.any((c) => c.$1 == _categoryId)
                  ? _categoryId
                  : null,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Categoría',
                prefixIcon: const Icon(Icons.sell_outlined),
                helperText: _categoryAuto && !_categoryManual
                    ? 'Elegida por lo que dijiste. Puedes cambiarla.'
                    : null,
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Sin categoría'),
                ),
                for (final (id, name) in _categories)
                  DropdownMenuItem<int?>(
                    value: id,
                    child: Text(name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() {
                _categoryId = v;
                _categoryManual = true;
                _categoryAuto = false;
              }),
            ),
            const SizedBox(height: 12),
            if (_accounts.isEmpty)
              Text(
                'Aún no tienes cuentas. Crea una para guardar movimientos.',
                style: TextStyle(color: tokens.warning, fontWeight: FontWeight.w700),
              )
            else
              DropdownButtonFormField<int>(
                key: const ValueKey('dictation-account'),
                initialValue: _accountId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Cuenta',
                  prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                ),
                items: [
                  for (final b in _accounts)
                    DropdownMenuItem(
                      value: b.account.id,
                      child: Text(
                        '${b.account.name} · '
                        '${Money.format(b.balance, b.account.currency)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            if (cross) ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('dictation-rate'),
                controller: _rate,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Tipo de cambio (Bs por 1 USD)',
                  prefixIcon: Icon(Icons.currency_exchange_rounded),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 4),
              Text(
                _conversionPreview(acc.account.currency),
                style: theme.textTheme.bodySmall?.copyWith(color: tokens.mutedText),
              ),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_month_outlined, color: tokens.accent),
              title: const Text('Fecha', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(
                DateFormat("EEEE d 'de' MMMM", 'es_BO').format(_date),
              ),
              trailing: const Icon(Icons.edit_calendar_outlined),
              onTap: _pickDate,
            ),
            if (_error != null) ...[
              Text(
                _error!,
                style: TextStyle(color: tokens.expense, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    child: const Text('Descartar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving || _accounts.isEmpty ? null : _save,
                    child: Text(_saving ? 'Guardando…' : 'Guardar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _conversionPreview(String accountCurrency) {
    try {
      final cents = Money.parse(_amount.text);
      final rate = Money.parseRateE4(_rate.text);
      if (cents <= 0 || rate <= 0) throw const FormatException();
      final out = Money.convert(cents, _currency, accountCurrency, rate);
      return 'Se guarda en la cuenta como ${Money.format(out, accountCurrency)}.';
    } catch (_) {
      return 'Escribe el tipo de cambio para convertir a la moneda de la cuenta.';
    }
  }

  Widget _dollarPurchaseBox(BuildContext context) {
    final tokens = context.tokens;
    final prefill = dollarPurchasePrefill(
      entry: _entry,
      accounts: dictationAccounts(_accounts),
      savedRateE4: _savedRate,
      lastUsedId: _lastUsed,
    );
    final hasUsd = _accounts.any((b) => b.account.currency == 'USD');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            prefill != null
                ? 'Parece una compra de dólares: sale de bolivianos y entra a '
                    'tu cuenta en dólares.'
                : hasUsd
                    ? 'Parece una compra de dólares, pero no tienes una cuenta '
                        'en bolivianos. $dictationUsdFallback'
                    : 'Parece una compra de dólares, pero no tienes una cuenta '
                        'en dólares. Crea una o elige una cuenta abajo. '
                        '$dictationUsdFallback',
            style: TextStyle(color: tokens.text, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          if (prefill != null)
            FilledButton.tonalIcon(
              icon: const Icon(Icons.currency_exchange_rounded),
              label: const Text('Compra de dólares'),
              onPressed: () {
                final router = GoRouter.of(context);
                Navigator.pop(context);
                router.push('/transferir', extra: prefill);
              },
            )
          else if (!hasUsd)
            TextButton.icon(
              icon: const Icon(Icons.add_card_rounded),
              label: const Text('Crear cuenta en dólares'),
              onPressed: () async {
                await context.push('/cuentas/nueva');
                if (!mounted) return;
                final accounts = await ref
                    .read(financeRepositoryProvider)
                    .watchAccountBalances()
                    .first;
                if (mounted) setState(() => _accounts = accounts);
              },
            ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.warningSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: tokens.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(color: tokens.text)),
          ),
        ],
      ),
    );
  }
}
