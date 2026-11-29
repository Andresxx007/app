import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/account_picker.dart';
import '../../shared/widgets/amount_field.dart';
import '../dolares/dolares_providers.dart';
import '../dolares/fx_ledger_repository.dart';
import '../espacios/space_field.dart';
import '../espacios/space_providers.dart';
import 'data/finance_repository.dart';
import 'dictado/dictation_logic.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key, this.prefill});

  /// «Compré 100 dólares a 11,80» dictado: cuentas y montos ya puestos.
  final TransferPrefill? prefill;

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  int? _fromId;
  int? _toId;
  int? _spaceId;
  final _amountFrom = TextEditingController();
  final _amountTo = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;
  bool _crossAuto = true;

  @override
  void initState() {
    super.initState();
    final p = widget.prefill;
    if (p != null) {
      _fromId = p.fromId;
      _toId = p.toId;
      if (p.amountFrom != null) _amountFrom.text = centsToField(p.amountFrom!);
      if (p.amountTo != null) {
        _amountTo.text = centsToField(p.amountTo!);
        _crossAuto = false;
      }
      _note.text = p.note ?? '';
    }
  }

  @override
  void dispose() {
    _amountFrom.dispose();
    _amountTo.dispose();
    _note.dispose();
    super.dispose();
  }

  AccountBalance? _find(List<AccountBalance> list, int? id) {
    if (id == null) return null;
    for (final b in list) {
      if (b.account.id == id) return b;
    }
    return null;
  }

  void _syncCrossAmount(int rateE4, String? fromCur, String? toCur) {
    if (!_crossAuto || fromCur == null || toCur == null || fromCur == toCur) {
      return;
    }
    try {
      final from = Money.parse(_amountFrom.text);
      if (from <= 0) return;
      final to = Money.convert(from, fromCur, toCur, rateE4);
      _amountTo.text = (to / 100).toStringAsFixed(2).replaceAll('.', ',');
    } catch (_) {}
  }

  void _swap() {
    setState(() {
      final a = _fromId;
      _fromId = _toId;
      _toId = a;
      _crossAuto = true;
    });
  }

  Future<void> _pickFrom(List<AccountBalance> list) async {
    final picked = await showAccountSheet(
      context: context,
      accounts: list,
      title: '¿Desde qué cuenta sale?',
      selectedId: _fromId,
    );
    if (picked == null) return;
    setState(() {
      _fromId = picked.account.id;
      if (_toId == _fromId) {
        for (final b in list) {
          if (b.account.id != _fromId) {
            _toId = b.account.id;
            break;
          }
        }
      }
      _crossAuto = true;
    });
  }

  Future<void> _pickTo(List<AccountBalance> list) async {
    final picked = await showAccountSheet(
      context: context,
      accounts: list,
      title: '¿A qué cuenta entra?',
      selectedId: _toId,
    );
    if (picked == null) return;
    setState(() {
      _toId = picked.account.id;
      _crossAuto = true;
    });
  }

  /// Cambio × 10.000 que resulta de [bobCents] por [usdCents], redondeado.
  int _impliedRateE4(int bobCents, int usdCents) =>
      (bobCents * 20000 + usdCents) ~/ (usdCents * 2);

  /// Libro de dólares: una compra (Bs → USD) pregunta si se registra; una
  /// venta (USD → Bs) consume lotes por FIFO si el libro ya se usa.
  Future<String?> _ledgerFollowUp({
    required int group,
    required String fromCur,
    required String toCur,
    required int amountFrom,
    required int amountTo,
    required int toAccountId,
  }) async {
    final ledger = ref.read(fxLedgerRepositoryProvider);
    if (fromCur == 'BOB' && toCur == 'USD') {
      final rate = _impliedRateE4(amountFrom, amountTo);
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Registrar en el libro de dólares?'),
          content: Text(
            'Compraste ${Money.format(amountTo, 'USD')} a '
            '${Money.formatRate(rate)} Bs por dólar. Si lo registras, el libro '
            'recordará a qué cambio los compraste.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Ahora no'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Registrar'),
            ),
          ],
        ),
      );
      if (yes != true) return null;
      await ledger.addLot(
        asset: 'USD',
        date: DateTime.now(),
        qtyCents: amountTo,
        rateE4: rate,
        accountId: toAccountId,
        transferGroup: group,
      );
      return 'Anotado en el libro de dólares';
    }
    if (fromCur == 'USD' && toCur == 'BOB' && await ledger.hasLots('USD')) {
      try {
        final d = await ledger.sell(
          asset: 'USD',
          qtyCents: amountFrom,
          sellRateE4: _impliedRateE4(amountTo, amountFrom),
          date: DateTime.now(),
          transferGroup: group,
        );
        if (d.unknownCostCents > 0 && d.knownCostBobCents == 0) {
          return 'Salió del libro de dólares (sin costo conocido)';
        }
        final g = d.gainBobCents;
        return 'Libro de dólares: ${g >= 0 ? 'ganancia' : 'pérdida'} de '
            '${Money.format(g.abs(), 'BOB')} por el cambio';
      } on FxLedgerException catch (e) {
        return 'No se anotó en el libro: ${e.message}';
      }
    }
    return null;
  }

  Future<void> _save(int rateE4, String fxKind, List<AccountBalance> list) async {
    final from = _find(list, _fromId);
    final to = _find(list, _toId);
    if (from == null || to == null || from.account.id == to.account.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige dos cuentas distintas')),
      );
      return;
    }

    final fromCur = from.account.currency;
    final toCur = to.account.currency;
    int amountFrom;
    int amountTo;
    try {
      amountFrom = Money.parse(_amountFrom.text);
      amountTo = fromCur == toCur ? amountFrom : Money.parse(_amountTo.text);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Revisa el monto')),
      );
      return;
    }
    if (amountFrom <= 0 || amountTo <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El monto debe ser mayor a 0')),
      );
      return;
    }
    if (amountFrom > from.balance) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saldo insuficiente en ${from.account.name} '
            '(${Money.format(from.balance, from.account.currency)})',
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final group = await ref.read(financeRepositoryProvider).transfer(
            fromId: from.account.id,
            toId: to.account.id,
            amountFrom: amountFrom,
            amountTo: amountTo,
            date: DateTime.now(),
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            fxRateE4: (fromCur == toCur || rateE4 <= 0) ? null : rateE4,
            fxKind: (fromCur == toCur || rateE4 <= 0) ? null : fxKind,
            spaceId: _spaceId,
          );
      if (_spaceId != null) await rememberLastSpace(_spaceId!);
      ref.invalidate(accountsProvider);
      ref.invalidate(recentTransactionsProvider);
      ref.invalidate(allTransactionsProvider);
      ref.invalidate(monthSummaryProvider);
      if (!mounted) return;
      final ledgerNote = await _ledgerFollowUp(
        group: group,
        fromCur: fromCur,
        toCur: toCur,
        amountFrom: amountFrom,
        amountTo: amountTo,
        toAccountId: to.account.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Listo: ${from.account.name} → ${to.account.name}'
            '${ledgerNote == null ? '' : '. $ledgerNote'}',
          ),
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final rates = ref.watch(fxRatesProvider);
    final prefs = ref.watch(financePrefsProvider);
    final spokenRate = widget.prefill?.rateE4;
    final int rateE4 = spokenRate ??
        rates.maybeWhen<int>(
          data: (r) => r.activeE4(prefs.fxKind),
          orElse: () => 0,
        );
    final fxKind = spokenRate != null ? 'manual' : prefs.fxKind;

    return Scaffold(
      appBar: AppBar(title: const Text('Pasar de una cuenta a otra')),
      body: accounts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(loadErrorText)),
        data: (list) {
          if (list.length < 2) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.account_balance_wallet_outlined,
                        size: 48, color: context.tokens.accent),
                    const SizedBox(height: 12),
                    Text(
                      'Necesitas al menos 2 cuentas para transferir.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: context.tokens.text,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.push('/cuentas/nueva'),
                      child: const Text('Crear cuenta'),
                    ),
                  ],
                ),
              ),
            );
          }

          if (_fromId == null || _toId == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                _fromId ??= list.first.account.id;
                _toId ??=
                    list.length > 1 ? list[1].account.id : list.first.account.id;
              });
            });
          }
          final from = _find(list, _fromId);
          final to = _find(list, _toId);
          final fromCur = from?.account.currency;
          final toCur = to?.account.currency;
          final cross = fromCur != null && toCur != null && fromCur != toCur;

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
            children: [
              Text(
                'Elige de dónde sale el dinero y a dónde entra.',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: context.tokens.mutedText,
                ),
              ),
              const SizedBox(height: 16),
              AccountPickerCard(
                label: 'SALE DE',
                balance: from,
                selected: true,
                accentColor: context.tokens.expense,
                onTap: () => _pickFrom(list),
              ),
              const SizedBox(height: 8),
              Center(
                child: Material(
                  color: context.tokens.chipFill,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _swap,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                        Icons.swap_vert_rounded,
                        color: context.tokens.accent,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              AccountPickerCard(
                label: 'ENTRA A',
                balance: to,
                selected: true,
                accentColor: context.tokens.income,
                onTap: () => _pickTo(list),
              ),
              const SizedBox(height: 20),
              Text(
                'Monto',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: context.tokens.text,
                ),
              ),
              const SizedBox(height: 8),
              AmountField(
                controller: _amountFrom,
                label: fromCur == 'USD' ? 'Cuánto sale (USD)' : 'Cuánto sale (Bs)',
                currencyHint: fromCur == 'USD' ? 'USD' : 'Bs',
                onChanged: (_) => setState(
                  () => _syncCrossAmount(rateE4, fromCur, toCur),
                ),
              ),
              if (cross) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.tokens.chipFill,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: context.tokens.accent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'Cuentas en distinta moneda.\n'
                    '${spokenRate != null ? 'Tipo dicho: ${Money.formatRate(rateE4)}.' : rateE4 > 0 ? 'Tipo ${prefs.fxLabel}: ${Money.formatRate(rateE4)}.' : 'Aún no guardaste un tipo de cambio: escribe tú cuánto entra.'}\n'
                    'Puedes ajustar cuánto entra abajo.',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: context.tokens.text,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AmountField(
                  controller: _amountTo,
                  label: toCur == 'USD' ? 'Cuánto entra (USD)' : 'Cuánto entra (Bs)',
                  currencyHint: toCur == 'USD' ? 'USD' : 'Bs',
                  onChanged: (_) => setState(() => _crossAuto = false),
                ),
              ],
              const SizedBox(height: 14),
              SpaceField(
                value: _spaceId,
                onChanged: (id) => setState(() => _spaceId = id),
              ),
              TextField(
                controller: _note,
                decoration: const InputDecoration(
                  labelText: 'Nota (opcional)',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _saving
                    ? null
                    : () => _save(rateE4, fxKind, list),
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  _saving ? 'Guardando…' : 'Confirmar transferencia',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
