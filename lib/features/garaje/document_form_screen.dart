import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../shared/friendly_error.dart';
import '../finanzas/providers.dart';
import 'garaje_providers.dart';

class DocumentFormScreen extends ConsumerStatefulWidget {
  const DocumentFormScreen({
    super.key,
    required this.vehicleId,
    this.documentId,
  });

  final int vehicleId;
  final int? documentId;

  @override
  ConsumerState<DocumentFormScreen> createState() => _DocumentFormScreenState();
}

class _DocumentFormScreenState extends ConsumerState<DocumentFormScreen> {
  var _kind = 'soat';
  final _title = TextEditingController();
  final _cost = TextEditingController();
  DateTime _due = DateTime.now().add(const Duration(days: 30));
  var _saving = false;
  var _renew = false;
  int? _accountId;

  @override
  void initState() {
    super.initState();
    _renew = widget.documentId != null;
    _load();
  }

  Future<void> _load() async {
    final accounts = await ref.read(accountsProvider.future);
    if (mounted && accounts.isNotEmpty) {
      setState(() => _accountId = accounts.first.account.id);
    }
    final id = widget.documentId;
    if (id == null) return;
    final docs =
        await ref.read(garajeRepositoryProvider).watchDocuments(widget.vehicleId).first;
    VehicleDocument? doc;
    for (final d in docs) {
      if (d.id == id) {
        doc = d;
        break;
      }
    }
    if (!mounted || doc == null) return;
    setState(() {
      _kind = doc!.kind;
      _title.text = doc.title ?? '';
      _due = doc.dueDate.toLocal();
      if (doc.costCents != null) {
        final c = doc.costCents!;
        _cost.text = c % 100 == 0
            ? '${c ~/ 100}'
            : '${c ~/ 100},${(c % 100).toString().padLeft(2, '0')}';
      }
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _cost.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _due,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
      helpText: 'Fecha de vencimiento',
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _save() async {
    int? cents;
    try {
      final raw = _cost.text.trim();
      if (raw.isNotEmpty) cents = Money.parse(raw);
    } on FormatException {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Costo inválido')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(garajeRepositoryProvider);
      if (_renew && widget.documentId != null) {
        await repo.renewDocument(
          documentId: widget.documentId!,
          newDueDate: _due,
          accountId: _accountId,
          costCents: cents,
        );
      } else {
        await repo.addDocument(
          vehicleId: widget.vehicleId,
          kind: _kind,
          dueDate: _due,
          title: _title.text,
          costCents: cents,
        );
      }
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final accounts = ref.watch(accountsProvider);
    final fmt = DateFormat('d MMM y', 'es');

    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(
        title: Text(_renew ? 'Renovar documento' : 'Nuevo documento'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (!_renew)
            DropdownButtonFormField<String>(
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: const [
                DropdownMenuItem(value: 'soat', child: Text('SOAT')),
                DropdownMenuItem(
                  value: 'inspeccion',
                  child: Text('Inspección técnica'),
                ),
                DropdownMenuItem(
                  value: 'impuesto',
                  child: Text('Impuesto del vehículo'),
                ),
                DropdownMenuItem(
                  value: 'licencia',
                  child: Text('Licencia de conducir'),
                ),
                DropdownMenuItem(value: 'seguro', child: Text('Seguro')),
                DropdownMenuItem(value: 'otro', child: Text('Otro')),
              ],
              onChanged: (v) => setState(() => _kind = v ?? 'soat'),
            ),
          if (!_renew || _kind == 'otro') ...[
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nombre (opcional)',
              ),
            ),
          ],
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Vence'),
            subtitle: Text(fmt.format(_due)),
            trailing: const Icon(Icons.calendar_today_outlined),
            onTap: _pickDue,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _cost,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: _renew ? 'Costo del trámite (Bs)' : 'Costo (opcional)',
            ),
          ),
          if (_renew) ...[
            const SizedBox(height: 12),
            accounts.when(
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (list) => DropdownButtonFormField<int>(
                key: ValueKey('acc-$_accountId'),
                initialValue: _accountId,
                decoration: const InputDecoration(labelText: 'Cuenta'),
                items: [
                  for (final a in list)
                    DropdownMenuItem(
                      value: a.account.id,
                      child: Text(a.account.name),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : (_renew ? 'Renovar' : 'Guardar')),
          ),
        ],
      ),
    );
  }
}
