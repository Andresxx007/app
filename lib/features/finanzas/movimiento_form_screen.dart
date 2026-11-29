import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/icons/category_icons.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/money.dart';
import '../../core/money/quick_entry_parser.dart';
import '../../core/money/split.dart';
import '../../core/share/collection_message.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/bank_card.dart';
import '../../shared/widgets/safe_bottom.dart';
import '../compartir/collection_sheet.dart';
import '../dividir/split_providers.dart';
import '../dividir/split_sheet.dart';
import '../espacios/space_field.dart';
import '../espacios/space_providers.dart';
import '../recibos/lost_photo.dart';
import '../recibos/receipt_cipher.dart';
import '../recibos/receipt_providers.dart';
import '../recibos/receipts_field.dart';
import 'data/finance_repository.dart';
import 'loan_providers.dart';
import 'dictado/dictation_logic.dart';
import 'dictado/dictation_sheet.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class MovimientoFormScreen extends ConsumerStatefulWidget {
  const MovimientoFormScreen({
    super.key,
    this.initialKind = 'expense',
    this.initialAccountId,
    this.editId,
  });

  final String initialKind;
  final int? initialAccountId;
  final int? editId;

  @override
  ConsumerState<MovimientoFormScreen> createState() =>
      _MovimientoFormScreenState();
}

class _MovimientoFormScreenState extends ConsumerState<MovimientoFormScreen> {
  late String _kind;
  int? _accountId;
  int? _categoryId;
  int? _spaceId;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  List<Uint8List> _pendingReceipts = const [];
  SplitPlan? _split;
  bool _saving = false;
  bool _syncedAccount = false;
  bool _loadedEdit = false;
  Transaction? _original;

  bool get _editing => widget.editId != null;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind == 'income' ? 'income' : 'expense';
    _accountId = widget.initialAccountId;
    // Foto recuperada tras un cierre de la app con la cámara abierta (B5).
    if (widget.editId == null) {
      final recovered = ref.read(recoveredPhotoProvider);
      if (recovered != null) {
        _pendingReceipts = [recovered];
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.read(recoveredPhotoProvider.notifier).take();
        });
      }
    }
  }

  Future<void> _loadForEdit() async {
    if (_loadedEdit || widget.editId == null) return;
    _loadedEdit = true;
    final tx = await ref
        .read(financeRepositoryProvider)
        .transactionById(widget.editId!);
    _original = tx;
    if (tx == null || !mounted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se encontró el movimiento')),
        );
        context.pop();
      }
      return;
    }
    if (tx.kind != 'income' && tx.kind != 'expense') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Solo se pueden editar ingresos y gastos'),
          ),
        );
        context.pop();
      }
      return;
    }
    setState(() {
      _kind = tx.kind;
      _accountId = tx.accountId;
      _categoryId = tx.categoryId;
      _spaceId = tx.spaceId;
      final whole = tx.amount ~/ 100;
      final frac = (tx.amount.abs() % 100).toString().padLeft(2, '0');
      _amount.text = '$whole,$frac';
      _note.text = tx.note ?? '';
      _date = tx.date.toLocal();
      _syncedAccount = true;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _ensureAccount(List<AccountBalance> list) {
    if (list.isEmpty) {
      if (_accountId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _accountId = null);
        });
      }
      return;
    }
    final ids = {for (final b in list) b.account.id};
    final needs =
        _accountId == null || !ids.contains(_accountId) || !_syncedAccount;
    if (!needs) return;
    final next = ids.contains(_accountId) ? _accountId! : list.first.account.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _accountId = next;
        _syncedAccount = true;
      });
    });
  }

  /// Llena el formulario con lo dictado. Se guarda solo con «Guardar».
  Future<void> _dictate() async {
    final text = await listenMoneyPhrase(context);
    if (text == null || text.isEmpty || !mounted) return;
    final entry = QuickEntryParser.parse(text);
    final loan = LoanPrefill.fromEntry(entry);
    if (loan != null) {
      context.pushReplacement('/prestamos/nuevo', extra: loan);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final accounts = ref.read(accountsProvider).value ?? const <AccountBalance>[];
    final last = await ref.read(financeRepositoryProvider).lastUsedAccountId();
    if (!mounted) return;
    final accountId = resolveDictationAccount(
      accounts: dictationAccounts(accounts),
      currency: entry.currency,
      hint: entry.accountHint,
      lastUsedId: last,
    );
    String? accountCurrency;
    for (final b in accounts) {
      if (b.account.id == accountId) accountCurrency = b.account.currency;
    }

    String? amountText;
    String? message;
    var note = dictationConcept(entry.what);
    final cents = entry.amountCents;
    if (entry.ambiguousAmount) {
      message = dictationAmbiguous;
    } else if (cents == null) {
      message = dictationNoAmount;
    } else if (accountCurrency == null || accountCurrency == entry.currency) {
      amountText = centsToField(cents);
    } else {
      final rates = await ref.read(fxServiceProvider).watchRates().first;
      if (!mounted) return;
      final rate = entry.rateE4 ??
          rates.activeE4(ref.read(financePrefsProvider).fxKind);
      if (rate > 0) {
        amountText = centsToField(
          Money.convert(cents, entry.currency, accountCurrency, rate),
        );
        final detail = dictationFxDetail(cents, entry.currency, rate);
        note = note.isEmpty ? detail : '$note · $detail';
      } else {
        message = 'Dijiste ${Money.format(cents, entry.currency)}, pero no hay '
            'tipo de cambio guardado. Escribe el monto en la moneda de la cuenta.';
      }
    }
    if (entry.dollarPurchase) {
      message = 'Para comprar dólares usa «Pasar de una cuenta a otra». '
          '$dictationUsdFallback';
    }

    final kind = entry.kind == EntryKind.income ? 'income' : 'expense';
    final repo = ref.read(financeRepositoryProvider);
    final cats = await repo.watchCategories(kind).first;
    final history =
        await repo.categoryUsedForNote(kind, dictationConcept(entry.what));
    if (!mounted) return;
    setState(() {
      _kind = entry.kind == EntryKind.income ? 'income' : 'expense';
      if (accountId != null) {
        _accountId = accountId;
        _syncedAccount = true;
      }
      _amount.text = amountText ?? '';
      if (note.isNotEmpty) _note.text = note;
      _date = dictationDate(DateTime.now(), entry.daysAgo);
      _categoryId = matchDictationCategory(
        entry.what,
        [for (final c in cats) (c.id, c.name)],
        transcript: text,
        historyId: history,
      );
    });
    messenger.showSnackBar(
      SnackBar(content: Text(message ?? 'Revisa los datos y toca «Guardar».')),
    );
  }

  String _accountCurrency() {
    final list = ref.read(accountsProvider).value ?? const <AccountBalance>[];
    for (final b in list) {
      if (b.account.id == _accountId) return b.account.currency;
    }
    return 'BOB';
  }

  int? _typedCents() {
    try {
      final c = Money.parse(_amount.text);
      return c > 0 ? c : null;
    } catch (_) {
      return null;
    }
  }

  bool get _splitStale => _split != null && _split!.totalCents != _typedCents();

  Future<void> _openSplit() async {
    final cents = _typedCents();
    if (cents == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe primero el monto del gasto.')),
      );
      return;
    }
    final plan = await showSplitSheet(
      context,
      totalCents: cents,
      currency: _accountCurrency() == 'USD' ? 'USD' : 'BOB',
      initial: _split,
    );
    if (plan != null && mounted) setState(() => _split = plan);
  }

  Future<void> _save() async {
    if (_accountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige una cuenta')),
      );
      return;
    }
    int cents;
    try {
      cents = Money.parse(_amount.text);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Monto inválido')),
      );
      return;
    }
    if (cents <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El monto debe ser mayor a 0')),
      );
      return;
    }

    if (_kind == 'expense') {
      final balances = ref.read(accountsProvider).value ?? [];
      AccountBalance? picked;
      for (final b in balances) {
        if (b.account.id == _accountId) {
          picked = b;
          break;
        }
      }
      var available = picked?.balance ?? 0;
      if (_editing) {
        final t = _original;
        if (t != null && t.accountId == _accountId && t.kind == 'expense') {
          available += t.amount;
        }
      }
      if (picked != null && cents > available) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Saldo insuficiente en ${picked.account.name} '
              '(${Money.format(picked.balance, picked.account.currency)})',
            ),
          ),
        );
        return;
      }
    }

    final split = (!_editing && _kind == 'expense') ? _split : null;
    if (split != null && split.totalCents != cents) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cambiaste el monto después de dividir. Toca «Dividir con…» otra vez.',
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(financeRepositoryProvider);
      final note = _note.text.trim().isEmpty ? null : _note.text.trim();
      int? newId;
      if (_editing) {
        await repo.updateTransaction(
          id: widget.editId!,
          accountId: _accountId!,
          kind: _kind,
          amount: cents,
          date: _date,
          categoryId: _categoryId,
          note: note,
          spaceId: _spaceId,
        );
      } else if (split != null) {
        newId = await ref.read(splitRepositoryProvider).saveSplitExpense(
              accountId: _accountId!,
              plan: split,
              date: _date,
              categoryId: _categoryId,
              note: note,
              spaceId: _spaceId,
            );
        ref.invalidate(loansProvider);
      } else {
        newId = await repo.addTransaction(
          accountId: _accountId!,
          kind: _kind,
          amount: cents,
          date: _date,
          categoryId: _categoryId,
          note: note,
          spaceId: _spaceId,
        );
      }
      if (_spaceId != null) await rememberLastSpace(_spaceId!);
      var receiptsFailed = false;
      if (newId != null && _pendingReceipts.isNotEmpty) {
        final receipts = ref.read(receiptRepositoryProvider);
        for (final bytes in _pendingReceipts) {
          try {
            await receipts.attach(newId, bytes);
          } on ReceiptException {
            receiptsFailed = true;
          }
        }
      }
      ref.invalidate(monthSummaryProvider);
      ref.invalidate(accountsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(allTransactionsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (_editing
                    ? 'Movimiento actualizado'
                    : (split != null
                          ? 'Gasto dividido guardado'
                          : (_kind == 'expense'
                                ? 'Gasto guardado'
                                : 'Ingreso guardado'))) +
                (receiptsFailed ? '. No se pudo guardar algún recibo.' : ''),
          ),
        ),
      );
      if (split != null) {
        // El detalle se comparte solo si el usuario toca «Compartir».
        await showShareTextSheet(
          context,
          title: 'Detalle para compartir',
          initialText: splitMessage(concept: note ?? '', plan: split),
        );
        if (!mounted) return;
      }
      context.pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar. Inténtalo de nuevo.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_editing && !_loadedEdit) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadForEdit());
    }
    final accounts = ref.watch(accountsProvider);
    final categories = ref.watch(categoriesProvider(_kind));
    final isExpense = _kind == 'expense';
    final tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _editing
              ? 'Editar movimiento'
              : (isExpense ? 'Registrar gasto' : 'Registrar ingreso'),
        ),
        actions: [
          if (!_editing)
            IconButton(
              key: const ValueKey('movimiento-dictar'),
              tooltip: 'Dictar',
              onPressed: _dictate,
              icon: const Icon(Icons.mic_none_rounded),
            ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context)),
        children: [
          Row(
            children: [
              Expanded(
                child: _KindCard(
                  selected: isExpense,
                  icon: Icons.south_west_rounded,
                  label: 'Gasto',
                  color: tokens.expense,
                  onTap: () => setState(() {
                    _kind = 'expense';
                    _categoryId = null;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KindCard(
                  selected: !isExpense,
                  icon: Icons.north_east_rounded,
                  label: 'Ingreso',
                  color: tokens.income,
                  onTap: () => setState(() {
                    _kind = 'income';
                    _categoryId = null;
                    _split = null;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            isExpense ? 'Sale de esta cuenta' : 'Entra a esta cuenta',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: tokens.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Elige la tarjeta o billetera donde se mueve el dinero',
            style: TextStyle(
              color: tokens.mutedText,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          accounts.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text(loadErrorText),
            data: (list) {
              _ensureAccount(list);
              if (list.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: tokens.chipFill,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: tokens.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aún no tienes cuentas',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: tokens.text,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Registra cuánto tienes en cada banco o billetera para poder anotar ingresos y gastos.',
                        style: TextStyle(color: tokens.mutedText),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: () async {
                          await context.push('/cuentas/nueva');
                          ref.invalidate(accountsProvider);
                        },
                        icon: const Icon(Icons.add_card_rounded),
                        label: const Text('Crear cuenta'),
                      ),
                    ],
                  ),
                );
              }

              AccountBalance? selected;
              for (final b in list) {
                if (b.account.id == _accountId) selected = b;
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 120,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: list.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(width: 12),
                      itemBuilder: (context, i) {
                        final b = list[i];
                        final t = templateForAccount(
                          type: b.account.type,
                          bankCode: b.account.bankCode,
                          accountName: b.account.name,
                          cardColor: b.account.cardColor,
                        );
                        final isSel = b.account.id == _accountId;
                        return BankCardVisual(
                          template: t,
                          name: b.account.name,
                          lastFour: b.account.lastFour,
                          currency: b.account.currency,
                          compact: true,
                          selected: isSel,
                          balanceLabel: Money.format(
                            b.balance,
                            b.account.currency,
                          ),
                          onTap: () => setState(() {
                            _accountId = b.account.id;
                            _syncedAccount = true;
                          }),
                        );
                      },
                    ),
                  ),
                  if (selected != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Saldo actual: ${Money.format(selected.balance, selected.account.currency)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isExpense ? tokens.expense : tokens.income,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Text(
            'Monto',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: tokens.text,
            ),
          ),
          const SizedBox(height: 8),
          AmountField(
            controller: _amount,
            label: '¿Cuánto?',
            currencyHint: accounts.maybeWhen(
              data: (list) {
                for (final b in list) {
                  if (b.account.id == _accountId) {
                    return b.account.currency == 'USD' ? 'USD' : 'Bs';
                  }
                }
                return 'Bs';
              },
              orElse: () => 'Bs',
            ),
            onChanged: (_) {
              if (_split != null) setState(() {});
            },
          ),
          if (isExpense && !_editing) _splitTile(tokens),
          if (_editing) _linkedLoansNote(tokens),
          const SizedBox(height: 18),
          Text(
            'Categoría',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: tokens.text,
            ),
          ),
          const SizedBox(height: 8),
          categories.when(
            loading: () => const SizedBox.shrink(),
            error: (e, st) => const SizedBox.shrink(),
            data: (cats) {
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _CatChip(
                    label: 'Sin categoría',
                    selected: _categoryId == null,
                    onTap: () => setState(() => _categoryId = null),
                  ),
                  for (final Category c in cats)
                    _CatChip(
                      label: c.name,
                      icon: CategoryIconCatalog.resolve(
                        CategoryIconRef(
                          name: c.name,
                          kind: c.kind,
                          iconCode: c.iconCode,
                        ),
                      ),
                      selected: _categoryId == c.id,
                      onTap: () => setState(() => _categoryId = c.id),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          SpaceField(
            value: _spaceId,
            onChanged: (id) => setState(() => _spaceId = id),
          ),
          TextField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              hintText: 'Ej. Supermercado',
              prefixIcon: Icon(Icons.notes_rounded),
            ),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 16),
          ReceiptsField(
            transactionId: widget.editId,
            pending: _pendingReceipts,
            onPendingChanged: (list) => setState(() => _pendingReceipts = list),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.calendar_month_outlined,
              color: tokens.accent,
            ),
            title: const Text(
              'Fecha',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              DateFormat("EEEE d MMM · HH:mm", 'es_BO').format(_date),
            ),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 1)),
              );
              if (d == null || !context.mounted) return;
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(_date),
              );
              if (!context.mounted) return;
              setState(() {
                _date = DateTime(
                  d.year,
                  d.month,
                  d.day,
                  t?.hour ?? _date.hour,
                  t?.minute ?? _date.minute,
                );
              });
            },
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor:
                  isExpense ? tokens.expense : tokens.income,
              foregroundColor: context.isDark
                  ? tokens.pageBackground
                  : tokens.cardSurface,
            ),
            onPressed: _saving ? null : _save,
            icon: Icon(isExpense ? Icons.remove_rounded : Icons.add_rounded),
            label: Text(
              _saving
                  ? 'Guardando…'
                  : (isExpense ? 'Guardar gasto' : 'Guardar ingreso'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _splitTile(AppTokens tokens) {
    final plan = _split;
    final stale = _splitStale;
    final String subtitle;
    if (plan == null) {
      subtitle = 'Opcional: lo de los demás queda como préstamos que te deben.';
    } else if (stale) {
      subtitle = 'Cambiaste el monto. Toca para dividir otra vez.';
    } else {
      subtitle = [
        for (final s in plan.shares)
          '${s.isMe ? 'Yo' : s.name} ${plainMoney(s.cents, plan.currency)}',
      ].join(' · ');
    }
    return ListTile(
      key: const ValueKey('movimiento-dividir'),
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 12,
      leading: Icon(Icons.groups_2_outlined, color: tokens.accent),
      title: const Text(
        'Dividir con…',
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: stale ? tokens.warning : tokens.mutedText),
      ),
      trailing: plan == null
          ? const Icon(Icons.chevron_right_rounded)
          : IconButton(
              key: const ValueKey('movimiento-dividir-quitar'),
              tooltip: 'Quitar la división',
              onPressed: () => setState(() => _split = null),
              icon: const Icon(Icons.close_rounded),
            ),
      onTap: _openSplit,
    );
  }

  /// Al editar el gasto de una cuenta dividida: avisa de los préstamos ligados.
  Widget _linkedLoansNote(AppTokens tokens) {
    final loans = ref.watch(linkedLoansProvider(widget.editId!)).value;
    if (loans == null || loans.isEmpty) return const SizedBox.shrink();
    final names = loans.map((l) => l.person).join(', ');
    return Container(
      key: const ValueKey('movimiento-ligados'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.cardBorder),
      ),
      child: Text(
        'Este gasto es tu parte de una cuenta dividida. Lo que te deben '
        '($names) está en Préstamos y no cambia si cambias este monto; '
        'ajústalo allí si hace falta.',
        style: TextStyle(color: tokens.mutedText),
      ),
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({
    required this.selected,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: selected ? color.withValues(alpha: 0.12) : tokens.cardSurface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? color : tokens.cardBorder,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatChip extends StatelessWidget {
  const _CatChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ChoiceChip(
      avatar: icon == null
          ? null
          : Icon(
              icon,
              size: 18,
              color: selected ? tokens.onAccent : tokens.text,
            ),
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: selected ? tokens.onAccent : tokens.text,
        ),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: tokens.accent,
      backgroundColor: tokens.chipFill,
      showCheckmark: false,
    );
  }
}
