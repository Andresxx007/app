import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'data/finance_repository.dart';
import 'investment_providers.dart';
import 'providers.dart';

class InversionFormScreen extends ConsumerStatefulWidget {
  const InversionFormScreen({super.key});

  @override
  ConsumerState<InversionFormScreen> createState() =>
      _InversionFormScreenState();
}

class _InversionFormScreenState extends ConsumerState<InversionFormScreen> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _symbol = TextEditingController();
  final _qty = TextEditingController();
  final _rate = TextEditingController();
  var _kind = 'simple'; // simple | yield | crypto
  var _period = 'monthly'; // daily | monthly
  var _currency = 'BOB';
  DateTime _start = DateTime.now();
  int? _accountId;
  var _touchAccount = true;
  var _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _symbol.dispose();
    _qty.dispose();
    _rate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe un nombre')),
      );
      return;
    }

    late final int cents;
    try {
      cents = Money.parse(_amount.text);
      if (cents <= 0) throw FormatException('monto');
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Monto inválido')),
      );
      return;
    }

    if (_touchAccount) {
      if (_accountId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Elige una cuenta o desactiva el descuento'),
          ),
        );
        return;
      }
      final balances = ref.read(accountsProvider).value ?? [];
      AccountBalance? picked;
      for (final b in balances) {
        if (b.account.id == _accountId) {
          picked = b;
          break;
        }
      }
      if (picked == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cuenta no encontrada')),
        );
        return;
      }
      if (picked.balance <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${picked.account.name} no tiene saldo. '
              'Elige otra cuenta o desactiva “Descontar de una cuenta”.',
            ),
          ),
        );
        return;
      }
      if (cents > picked.balance) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Saldo insuficiente en ${picked.account.name} '
              '(${Money.format(picked.balance, _currency)}). '
              'No puedes invertir más de lo que hay en la cuenta.',
            ),
          ),
        );
        return;
      }
    }

    setState(() => _busy = true);
    try {
      final qty = _qty.text.trim().isEmpty
          ? null
          : double.tryParse(_qty.text.trim().replaceAll(',', '.'));

      var interestBps = 0;
      String? interestPeriod;
      if (_kind == 'yield') {
        final pct = double.parse(_rate.text.trim().replaceAll(',', '.'));
        if (pct <= 0) throw FormatException('tasa');
        interestBps = (pct * 100).round();
        interestPeriod = _period;
      }

      await ref.read(investmentRepositoryProvider).createInvestment(
            name: name,
            kind: _kind,
            currency: _currency,
            amountInvested: cents,
            startDate: _start,
            symbol: _kind == 'crypto'
                ? (_symbol.text.trim().isEmpty
                    ? null
                    : _symbol.text.trim().toUpperCase())
                : null,
            quantity: _kind == 'crypto' ? qty : null,
            interestBps: interestBps,
            interestPeriod: interestPeriod,
            accountId: _touchAccount ? _accountId : null,
            touchAccount: _touchAccount && _accountId != null,
          );
      ref.invalidate(investmentsProvider);
      ref.invalidate(netWorthProvider);
      ref.invalidate(accountsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Inversión “$name” guardada')),
      );
      context.pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Revisa nombre, monto y tasa de interés'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final filtered = accounts.maybeWhen(
      data: (list) =>
          list.where((b) => b.account.currency == _currency).toList(),
      orElse: () => const <AccountBalance>[],
    );
    final usable = _touchAccount
        ? filtered.where((b) => b.balance > 0).toList()
        : filtered;

    if (_touchAccount && usable.isNotEmpty) {
      final ok = usable.any((b) => b.account.id == _accountId);
      if (!ok) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() => _accountId = usable.first.account.id);
          }
        });
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Nueva inversión')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, safeBottom(context)),
        children: [
          const Text(
            'Tipo de inversión',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'simple',
                label: Text('Manual'),
                icon: Icon(Icons.edit_rounded),
              ),
              ButtonSegment(
                value: 'yield',
                label: Text('Interés'),
                icon: Icon(Icons.percent_rounded),
              ),
              ButtonSegment(
                value: 'crypto',
                label: Text('Cripto'),
                icon: Icon(Icons.currency_bitcoin_rounded),
              ),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          const SizedBox(height: 8),
          Text(
            switch (_kind) {
              'yield' =>
                'Para DPFs u otros que generan % diario o mensual. Verás la proyección automática.',
              'crypto' =>
                'Registra cripto y actualiza el valor cuando quieras.',
              _ =>
                'Actualizas tú el valor actual cuando cambie (fondos, acciones, etc.).',
            },
            style: const TextStyle(
              color: AppColors.inkMutedLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: 'Nombre',
              hintText: _kind == 'crypto'
                  ? 'Ej. Bitcoin'
                  : (_kind == 'yield' ? 'Ej. DPF Banco Unión' : 'Ej. Fondo X'),
            ),
            textCapitalization: TextCapitalization.sentences,
          ),
          if (_kind == 'crypto') ...[
            const SizedBox(height: 10),
            TextField(
              controller: _symbol,
              decoration: const InputDecoration(
                labelText: 'Símbolo',
                hintText: 'BTC',
              ),
              textCapitalization: TextCapitalization.characters,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _qty,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Cantidad (opcional)',
                hintText: '0.05',
              ),
            ),
          ],
          if (_kind == 'yield') ...[
            const SizedBox(height: 12),
            TextField(
              controller: _rate,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Tasa de interés (%)',
                hintText: 'Ej. 5 o 0,5',
                helperText: 'Porcentaje por período (diario o mensual)',
                prefixIcon: Icon(Icons.percent_rounded),
              ),
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'daily',
                  label: Text('Diaria'),
                  icon: Icon(Icons.today_rounded),
                ),
                ButtonSegment(
                  value: 'monthly',
                  label: Text('Mensual'),
                  icon: Icon(Icons.calendar_month_rounded),
                ),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
          ],
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'BOB', label: Text('Bs')),
              ButtonSegment(value: 'USD', label: Text('USD')),
            ],
            selected: {_currency},
            onSelectionChanged: (s) => setState(() {
              _currency = s.first;
              _accountId = null;
            }),
          ),
          const SizedBox(height: 12),
          AmountField(
            controller: _amount,
            label: 'Monto invertido',
            currencyHint: _currency == 'USD' ? 'USD' : 'Bs',
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fecha de inicio'),
            subtitle: Text(DateFormat('d MMM y', 'es_BO').format(_start)),
            trailing: const Icon(Icons.event_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _start,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );
              if (d != null) setState(() => _start = d);
            },
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Descontar de una cuenta'),
            subtitle: const Text(
              'El monto sale del saldo de la cuenta. '
              'Desactívalo si la inversión ya existía y solo quieres llevar el control.',
            ),
            value: _touchAccount,
            onChanged: (v) => setState(() => _touchAccount = v),
          ),
          if (_touchAccount) ...[
            const SizedBox(height: 4),
            if (usable.isEmpty)
              Text(
                filtered.isEmpty
                    ? 'No hay cuentas en ${_currency == 'USD' ? 'USD' : 'Bs'}.'
                    : 'Ninguna cuenta tiene saldo para invertir. '
                        'Agrega dinero o desactiva el descuento.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.tokens.expense,
                      fontWeight: FontWeight.w600,
                    ),
              )
            else
              DropdownButtonFormField<int>(
                // ignore: deprecated_member_use
                value: usable.any((b) => b.account.id == _accountId)
                    ? _accountId
                    : usable.first.account.id,
                decoration: const InputDecoration(
                  labelText: 'Cuenta de donde sale el dinero',
                  helperText: 'Solo cuentas con saldo',
                ),
                items: [
                  for (final b in usable)
                    DropdownMenuItem(
                      value: b.account.id,
                      child: Text(
                        '${b.account.name} · ${Money.format(b.balance, b.account.currency)}',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Guardar inversión'),
          ),
        ],
      ),
    );
  }
}
