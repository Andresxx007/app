import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/bank_card.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'data/finance_repository.dart';
import 'fx_prompt.dart';
import 'providers.dart';
import '../../shared/friendly_error.dart';

class CuentaFormScreen extends ConsumerStatefulWidget {
  const CuentaFormScreen({super.key});

  @override
  ConsumerState<CuentaFormScreen> createState() => _CuentaFormScreenState();
}

class _CuentaFormScreenState extends ConsumerState<CuentaFormScreen> {
  final _name = TextEditingController();
  final _lastFour = TextEditingController();
  final _balance = TextEditingController();
  BankTemplate _template = bankTemplates.firstWhere((t) => t.code == 'bnb');
  Color _customColor = customCardPalette.first;
  String _currency = 'BOB';
  String _filter = 'all'; // all | bank | wallet | cash
  bool _saving = false;

  static const _genericLabels = {
    'Efectivo',
    'BNB',
    'BCP',
    'Banco Unión',
    'Mercantil Santa Cruz',
    'BancoSol',
    'Banco Ganadero',
    'Banco Bisa',
    'Banco Fassil',
    'Banco Económico',
    'Mi banco',
    'Mi billetera',
    'Otro banco',
    'Otra billetera',
    'Yape',
    'Yolo Pago',
    'Altoke',
    'Tigo Money',
    'Billetera QR',
  };

  @override
  void initState() {
    super.initState();
    _name.text = _template.label;
    _lastFour.addListener(() => setState(() {}));
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _lastFour.dispose();
    _balance.dispose();
    super.dispose();
  }

  List<BankTemplate> get _filtered {
    if (_filter == 'all') return bankTemplates;
    return bankTemplates.where((t) => t.type == _filter).toList();
  }

  BankTemplate get _previewTemplate {
    if (!_template.customizable) return _template;
    return _template.copyWith(
      label: _name.text.trim().isEmpty ? _template.label : _name.text.trim(),
      colorA: _customColor,
      colorB: darkenColor(_customColor),
    );
  }

  void _selectTemplate(BankTemplate t) {
    HapticFeedback.selectionClick();
    setState(() {
      final previousWasGeneric = _genericLabels.contains(_name.text.trim());
      _template = t;
      if (t.customizable) {
        _customColor = t.colorA;
        if (previousWasGeneric || _name.text.trim().isEmpty) {
          _name.clear();
        }
      } else if (previousWasGeneric || _name.text.trim().isEmpty) {
        _name.text = t.label;
      }
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim().isEmpty
        ? (_template.customizable
            ? (_template.type == 'wallet' ? 'Mi billetera' : 'Mi banco')
            : _template.label)
        : _name.text.trim();

    if (_template.customizable && _name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _template.type == 'wallet'
                ? 'Escribe el nombre de tu billetera'
                : 'Escribe el nombre de tu banco',
          ),
        ),
      );
      return;
    }

    int initial = 0;
    try {
      if (_balance.text.trim().isNotEmpty) {
        initial = Money.parse(_balance.text);
      }
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Monto inicial inválido')),
      );
      return;
    }

    final last = _lastFour.text.trim();
    if (_template.type == 'bank' && last.isNotEmpty && last.length != 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Los últimos dígitos deben ser 4')),
      );
      return;
    }

    setState(() => _saving = true);
    final hadUsd = (ref.read(accountsProvider).asData?.value ?? const [])
        .any((b) => b.account.currency == 'USD');
    try {
      await ref.read(financeRepositoryProvider).createAccount(
            name: name,
            type: _template.type,
            currency: _currency,
            bankCode: _template.code,
            lastFour: last.isEmpty ? null : last,
            cardColor: _template.customizable ? _customColor.toARGB32() : null,
            initialBalance: initial,
          );
      ref.invalidate(accountsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            initial == 0
                ? 'Cuenta “$name” guardada'
                : 'Cuenta “$name” con saldo ${Money.format(initial, _currency)}',
          ),
        ),
      );
      // Primera cuenta en dólares sin tipo de cambio: se ofrece guardarlo.
      if (_currency == 'USD' && !hadUsd) {
        final rates = await ref.read(fxServiceProvider).watchRates().first;
        if (!rates.hasAny && mounted) await showFxPrompt(context);
      }
      if (!mounted) return;
      context.pop();
    } on DuplicateAccountException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e, fallback: 'No se pudo guardar la cuenta.'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _previewTemplate;

    return Scaffold(
      appBar: AppBar(title: const Text('Nueva cuenta / tarjeta')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(0, 8, 0, safeBottom(context)),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Elige tu banco o billetera',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: context.tokens.text,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Toca una tarjeta. Si no está en la lista, usa “Mi banco” o “Mi billetera” y elige el color.',
              style: TextStyle(
                color: context.tokens.mutedText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                _FilterChip(
                  label: 'Todas',
                  selected: _filter == 'all',
                  onTap: () => setState(() => _filter = 'all'),
                ),
                _FilterChip(
                  label: 'Bancos',
                  selected: _filter == 'bank',
                  onTap: () => setState(() => _filter = 'bank'),
                ),
                _FilterChip(
                  label: 'Billeteras',
                  selected: _filter == 'wallet',
                  onTap: () => setState(() => _filter = 'wallet'),
                ),
                _FilterChip(
                  label: 'Efectivo',
                  selected: _filter == 'cash',
                  onTap: () => setState(() => _filter = 'cash'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 124,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _filtered.length,
              separatorBuilder: (context, index) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final t = _filtered[i];
                final selected = t.code == _template.code;
                final shown = t.customizable && selected
                    ? t.copyWith(
                        colorA: _customColor,
                        colorB: darkenColor(_customColor),
                        label: _name.text.trim().isEmpty
                            ? t.label
                            : _name.text.trim(),
                      )
                    : t;
                return BankCardVisual(
                  template: shown,
                  compact: true,
                  selected: selected,
                  currency: _currency,
                  onTap: () => _selectTemplate(t),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Vista previa',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: context.tokens.text,
                  ),
                ),
                const SizedBox(height: 10),
                BankCardVisual(
                  template: preview,
                  name: _name.text,
                  lastFour: _lastFour.text,
                  currency: _currency,
                  balanceLabel: _balance.text.trim().isEmpty
                      ? null
                      : '${_currency == 'USD' ? 'USD' : 'Bs'} ${_balance.text.trim()}',
                ),
                if (_template.customizable) ...[
                  const SizedBox(height: 18),
                  Text(
                    _template.type == 'wallet'
                        ? 'Color de tu billetera'
                        : 'Color de tu banco',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: context.tokens.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Elige el color que más se parezca a tu tarjeta o app',
                    style: TextStyle(
                      color: context.tokens.mutedText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final c in customCardPalette)
                        _ColorDot(
                          color: c,
                          selected: _customColor.toARGB32() == c.toARGB32(),
                          onTap: () => setState(() => _customColor = c),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 22),
                Text(
                  'Datos de la cuenta',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: context.tokens.text,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _name,
                  decoration: InputDecoration(
                    labelText: _template.customizable
                        ? (_template.type == 'wallet'
                            ? 'Nombre de tu billetera'
                            : 'Nombre de tu banco')
                        : 'Nombre de la cuenta',
                    hintText: _template.customizable
                        ? (_template.type == 'wallet'
                            ? 'Ej. Billetera del trabajo'
                            : 'Ej. Banco XYZ sueldo')
                        : 'Ej. BNB sueldo',
                    prefixIcon: const Icon(Icons.badge_outlined),
                    helperText: _template.customizable
                        ? 'Este nombre se verá en la tarjeta'
                        : null,
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 14),
                Text(
                  'Moneda',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: context.tokens.text,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'BOB',
                      label: Text('Bolivianos (Bs)'),
                      icon: Icon(Icons.payments_outlined),
                    ),
                    ButtonSegment(
                      value: 'USD',
                      label: Text('Dólares'),
                      icon: Icon(Icons.attach_money_rounded),
                    ),
                  ],
                  selected: {_currency},
                  onSelectionChanged: (s) =>
                      setState(() => _currency = s.first),
                ),
                if (_template.type == 'bank') ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: _lastFour,
                    decoration: const InputDecoration(
                      labelText: 'Últimos 4 dígitos de la tarjeta',
                      hintText: '1234',
                      prefixIcon: Icon(Icons.credit_card_rounded),
                      helperText: 'Opcional · solo para reconocerlo tú',
                    ),
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                AmountField(
                  controller: _balance,
                  label: '¿Cuánto tienes ahora en esta cuenta?',
                  currencyHint: _currency == 'USD' ? 'USD' : 'Bs',
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_rounded),
                  label: Text(
                    _saving ? 'Guardando…' : 'Guardar cuenta',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final onSwatch =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
            ? (context.isDark ? tokens.text : tokens.cardSurface)
            : (context.isDark ? tokens.pageBackground : tokens.text);
    return Material(
      color: color,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? tokens.text : tokens.cardSurface,
              width: selected ? 3 : 2,
            ),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: selected
              ? Icon(Icons.check_rounded, color: onSwatch, size: 20)
              : null,
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: selected ? tokens.onAccent : tokens.text,
          ),
        ),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: tokens.accent,
        backgroundColor: tokens.chipFill,
        showCheckmark: false,
      ),
    );
  }
}
