import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/icons/category_icons.dart';
import '../../core/money/bank_templates.dart';
import '../../core/money/money.dart';
import '../../shared/widgets/amount_field.dart';
import '../../shared/widgets/bank_card.dart';
import '../../shared/widgets/safe_bottom.dart';
import 'data/finance_repository.dart';
import 'providers.dart';

class MovimientoFormScreen extends ConsumerStatefulWidget {
  const MovimientoFormScreen({
    super.key,
    this.initialKind = 'expense',
    this.initialAccountId,
  });

  final String initialKind;
  final int? initialAccountId;

  @override
  ConsumerState<MovimientoFormScreen> createState() =>
      _MovimientoFormScreenState();
}

class _MovimientoFormScreenState extends ConsumerState<MovimientoFormScreen> {
  late String _kind;
  int? _accountId;
  int? _categoryId;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;
  bool _syncedAccount = false;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind == 'income' ? 'income' : 'expense';
    _accountId = widget.initialAccountId;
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
      if (picked != null && cents > picked.balance) {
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

    setState(() => _saving = true);
    try {
      await ref.read(financeRepositoryProvider).addTransaction(
            accountId: _accountId!,
            kind: _kind,
            amount: cents,
            date: _date,
            categoryId: _categoryId,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      ref.invalidate(monthSummaryProvider);
      ref.invalidate(accountsProvider);
      ref.invalidate(recentTransactionsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _kind == 'expense' ? 'Gasto guardado' : 'Ingreso guardado',
          ),
        ),
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final categories = ref.watch(categoriesProvider(_kind));
    final isExpense = _kind == 'expense';

    return Scaffold(
      appBar: AppBar(
        title: Text(isExpense ? 'Registrar gasto' : 'Registrar ingreso'),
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
                  color: AppColors.expense,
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
                  color: AppColors.income,
                  onTap: () => setState(() {
                    _kind = 'income';
                    _categoryId = null;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            isExpense ? 'Sale de esta cuenta' : 'Entra a esta cuenta',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Elige la tarjeta o billetera donde se mueve el dinero',
            style: TextStyle(
              color: AppColors.inkMutedLight,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          accounts.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('$e'),
            data: (list) {
              _ensureAccount(list);
              if (list.isEmpty) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.softBlue,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Aún no tienes cuentas',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Registra cuánto tienes en cada banco o billetera para poder anotar ingresos y gastos.',
                        style: TextStyle(color: AppColors.inkMutedLight),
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
                        color: isExpense ? AppColors.expense : AppColors.tealDark,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          const Text(
            'Monto',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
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
          ),
          const SizedBox(height: 18),
          const Text(
            'Categoría',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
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
          TextField(
            controller: _note,
            decoration: const InputDecoration(
              labelText: 'Nota (opcional)',
              hintText: 'Ej. Supermercado',
              prefixIcon: Icon(Icons.notes_rounded),
            ),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.calendar_month_outlined,
              color: AppColors.teal,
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
                  isExpense ? AppColors.expense : AppColors.income,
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
    return Material(
      color: selected ? color.withValues(alpha: 0.12) : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? color : AppColors.line,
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
    return ChoiceChip(
      avatar: icon == null
          ? null
          : Icon(
              icon,
              size: 18,
              color: selected ? Colors.white : AppColors.navy,
            ),
      label: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : AppColors.navy,
        ),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.navy,
      backgroundColor: AppColors.softBlue,
      showCheckmark: false,
    );
  }
}
