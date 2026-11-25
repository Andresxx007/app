import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/theme.dart';
import '../../../core/db/database.dart';
import '../../../core/money/money.dart';
import '../../../core/money/recurrence.dart';
import '../../../shared/widgets/amount_field.dart';
import '../../../shared/widgets/safe_bottom.dart';
import '../../espacios/space_field.dart';
import '../../espacios/space_providers.dart';
import '../data/finance_repository.dart';
import '../data/recurring_repository.dart';
import '../providers.dart';
import 'recurring_labels.dart';
import 'recurring_providers.dart';

class RecurrenteFormScreen extends ConsumerStatefulWidget {
  const RecurrenteFormScreen({super.key, this.editId});

  final int? editId;

  @override
  ConsumerState<RecurrenteFormScreen> createState() =>
      _RecurrenteFormScreenState();
}

class _RecurrenteFormScreenState extends ConsumerState<RecurrenteFormScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  String _kind = 'expense';
  int? _accountId;
  int? _categoryId;
  int? _spaceId;
  RecurrenceFrequency _frequency = RecurrenceFrequency.monthly;
  int _dayOfMonth = DateTime.now().day;
  int _weekday = DateTime.now().weekday;
  DateTime? _endDate;
  bool _remind = true;
  bool _saving = false;
  bool _loaded = false;
  String? _error;

  bool get _editing => widget.editId != null;

  bool get _usesWeekday =>
      _frequency == RecurrenceFrequency.weekly ||
      _frequency == RecurrenceFrequency.biweekly;

  @override
  void initState() {
    super.initState();
    if (_editing) _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final r = await ref.read(recurringRepositoryProvider).get(widget.editId!);
    if (!mounted) return;
    if (r == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se encontró el pago recurrente.')),
      );
      context.pop();
      return;
    }
    setState(() {
      _title.text = r.title;
      _kind = r.kind;
      _accountId = r.accountId;
      _categoryId = r.categoryId;
      _spaceId = r.spaceId;
      final whole = r.amount ~/ 100;
      _amount.text = '$whole,${(r.amount % 100).toString().padLeft(2, '0')}';
      _frequency = recurringFrequency(r);
      _dayOfMonth = r.dayOfMonth ?? r.nextDue.toLocal().day;
      _weekday = r.weekday ?? r.nextDue.toLocal().weekday;
      _endDate = r.endDate?.toLocal();
      _remind = r.remind;
      _loaded = true;
    });
  }

  DateTime _firstDue() => RecurringRepository.firstDue(
        frequency: _frequency,
        today: DateTime.now(),
        dayOfMonth: _frequency == RecurrenceFrequency.monthly ? _dayOfMonth : null,
        weekday: _usesWeekday ? _weekday : null,
      );

  Future<void> _pickEnd() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? DateTime(now.year, now.month + 6, now.day),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 20, 12, 31),
      helpText: 'Termina el',
      locale: const Locale('es', 'BO'),
    );
    if (picked != null) setState(() => _endDate = picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Escribe un nombre. Por ejemplo: Internet.');
      return;
    }
    int cents;
    try {
      cents = Money.parse(_amount.text);
    } on FormatException {
      setState(() => _error = 'Escribe un monto válido.');
      return;
    }
    if (cents <= 0) {
      setState(() => _error = 'El monto debe ser mayor a cero.');
      return;
    }
    if (_accountId == null) {
      setState(() => _error = 'Elige una cuenta.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });

    final repo = ref.read(recurringRepositoryProvider);
    final monthly = _frequency == RecurrenceFrequency.monthly;
    final weekday = _usesWeekday ? _weekday : null;
    final today = DateTime.now();
    try {
      if (_editing) {
        await repo.update(
          widget.editId!,
          title: title,
          kind: _kind,
          accountId: _accountId!,
          categoryId: _categoryId,
          amount: cents,
          frequency: _frequency,
          dayOfMonth: monthly ? _dayOfMonth : null,
          weekday: weekday,
          today: today,
          endDate: _endDate,
          remind: _remind,
          spaceId: _spaceId,
        );
      } else {
        await repo.create(
          title: title,
          kind: _kind,
          accountId: _accountId!,
          categoryId: _categoryId,
          amount: cents,
          frequency: _frequency,
          dayOfMonth: monthly ? _dayOfMonth : null,
          weekday: weekday,
          today: today,
          endDate: _endDate,
          remind: _remind,
          spaceId: _spaceId,
        );
      }
      if (_spaceId != null) await rememberLastSpace(_spaceId!);
      if (mounted) context.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar. Revisa los datos e inténtalo de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final accounts = ref.watch(accountsProvider);
    final categories = ref.watch(categoriesProvider(_kind));
    final list = accounts.asData?.value ?? <AccountBalance>[];

    // Cuenta por defecto: la primera, recién cuando cargan (solo al crear).
    if (!_editing && _accountId == null && list.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _accountId == null) {
          setState(() => _accountId = list.first.account.id);
        }
      });
    }
    final currency = list
            .where((b) => b.account.id == _accountId)
            .map((b) => b.account.currency)
            .firstOrNull ??
        'BOB';
    final monthly = _frequency == RecurrenceFrequency.monthly;
    final cats = categories.asData?.value ?? <Category>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Editar pago recurrente' : 'Nuevo pago recurrente'),
      ),
      body: (_editing && !_loaded)
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context) + 24),
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'expense',
                      label: Text('Gasto'),
                      icon: Icon(Icons.north_east_rounded),
                    ),
                    ButtonSegment(
                      value: 'income',
                      label: Text('Ingreso'),
                      icon: Icon(Icons.south_west_rounded),
                    ),
                  ],
                  selected: {_kind},
                  onSelectionChanged: (s) => setState(() {
                    _kind = s.first;
                    _categoryId = null;
                  }),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: '¿Qué es?',
                    hintText: _kind == 'income' ? 'Sueldo' : 'Internet',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                AmountField(
                  controller: _amount,
                  label: 'Monto',
                  currencyHint: currency == 'USD' ? 'USD' : 'Bs',
                ),
                const SizedBox(height: 12),
                if (list.isEmpty)
                  Text(
                    'Primero crea una cuenta en «Cuentas y tarjetas».',
                    style: TextStyle(color: tokens.warning),
                  )
                else
                  DropdownButtonFormField<int>(
                    initialValue: _accountId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText:
                          _kind == 'income' ? 'Entra a la cuenta' : 'Sale de la cuenta',
                    ),
                    items: [
                      for (final b in list)
                        DropdownMenuItem(
                          value: b.account.id,
                          child: Text(
                            '${b.account.name} · ${b.account.currency}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _accountId = v),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  key: ValueKey('cat-$_kind-${cats.length}'),
                  initialValue: cats.any((c) => c.id == _categoryId)
                      ? _categoryId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Categoría (opcional)',
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Sin categoría'),
                    ),
                    for (final c in cats)
                      DropdownMenuItem<int?>(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _categoryId = v),
                ),
                const SizedBox(height: 16),
                SpaceField(
                  value: _spaceId,
                  onChanged: (id) => setState(() => _spaceId = id),
                ),
                const SizedBox(height: 4),
                Text(
                  '¿Cada cuánto?',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final f in RecurrenceFrequency.values)
                      ChoiceChip(
                        label: Text(frequencyChoiceLabel(f)),
                        selected: _frequency == f,
                        onSelected: (_) => setState(() => _frequency = f),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (monthly) ...[
                  DropdownButtonFormField<int>(
                    initialValue: _dayOfMonth,
                    decoration: const InputDecoration(
                      labelText: 'Día del mes',
                      helperText: 'En los meses más cortos se usa el último día.',
                    ),
                    items: [
                      for (var d = 1; d <= 31; d++)
                        DropdownMenuItem(value: d, child: Text('$d')),
                    ],
                    onChanged: (v) => setState(() => _dayOfMonth = v ?? 1),
                  ),
                ] else if (_frequency == RecurrenceFrequency.semimonthly)
                  Text(
                    'Vence el día 15 y el último día de cada mes (28, 29, 30 o 31 según el mes).',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  DropdownButtonFormField<int>(
                    initialValue: _weekday,
                    decoration: const InputDecoration(labelText: 'Día de la semana'),
                    items: [
                      for (var d = 1; d <= 7; d++)
                        DropdownMenuItem(value: d, child: Text(weekdayName(d))),
                    ],
                    onChanged: (v) => setState(() => _weekday = v ?? 1),
                  ),
                const SizedBox(height: 8),
                if (!_editing)
                  Text(
                    'Primer vencimiento: ${longDayLabel(_firstDue())}.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minVerticalPadding: 12,
                  title: const Text('Termina'),
                  subtitle: Text(
                    _endDate == null
                        ? 'Nunca'
                        : DateFormat("d 'de' MMMM 'de' y", 'es_BO')
                            .format(_endDate!),
                  ),
                  trailing: _endDate == null
                      ? const Icon(Icons.calendar_today_outlined)
                      : IconButton(
                          tooltip: 'Quitar fecha final',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() => _endDate = null),
                        ),
                  onTap: _pickEnd,
                ),
                SwitchListTile(
                  key: const ValueKey('recurring-remind'),
                  contentPadding: EdgeInsets.zero,
                  value: _remind,
                  onChanged: (v) => setState(() => _remind = v),
                  title: const Text('Avisarme'),
                  subtitle: Text(
                    'Una notificación el día anterior a las 9:00 '
                    '(${_kind == 'income' ? '«Mañana cobras»' : '«Vence mañana»'}).',
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.chipFill,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Cuando llegue la fecha, Bitácora te preguntará si ya lo '
                    '${_kind == 'income' ? 'cobraste' : 'pagaste'}. No registra '
                    'nada por su cuenta.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: tokens.expense)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Guardando…' : 'Guardar'),
                ),
              ],
            ),
    );
  }
}
