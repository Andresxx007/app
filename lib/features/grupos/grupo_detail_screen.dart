import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/money/money.dart';
import '../../core/security/lock_timeout.dart';
import '../../core/share/group_events.dart';
import '../../core/share/group_package.dart';
import '../../shared/friendly_error.dart';
import 'grupos_providers.dart';

class GrupoDetailScreen extends ConsumerStatefulWidget {
  const GrupoDetailScreen({super.key, required this.groupId});

  final int groupId;

  @override
  ConsumerState<GrupoDetailScreen> createState() => _GrupoDetailScreenState();
}

class _GrupoDetailScreenState extends ConsumerState<GrupoDetailScreen> {
  var _loading = true;
  String? _error;
  String _title = 'Grupo';
  List<({String name, String uuid})> _members = [];
  List<({String text, bool positive})> _balances = [];
  List<String> _debts = [];
  String? _selfUuid;
  String? _groupUuid;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(shareGroupRepositoryProvider);
      final g = await repo.getById(widget.groupId);
      if (g == null) {
        setState(() {
          _loading = false;
          _error = 'Ese grupo ya no está.';
        });
        return;
      }
      final members = await repo.membersOf(widget.groupId);
      final self = await repo.selfMember(widget.groupId);
      final ledger = await repo.ledger(widget.groupId);
      final names = {for (final m in members) m.memberUuid: m.displayName};
      final bals = ledger.balances().map((b) {
        final name = names[b.memberUuid] ?? 'Integrante';
        final positive = b.netCents >= 0;
        final label = positive ? 'le deben' : 'debe';
        return (
          text:
              '$name $label ${Money.format(b.netCents.abs(), b.currency)}',
          positive: positive,
        );
      }).toList();
      final debts = ledger.simplifiedDebts().map((d) {
        final from = names[d.fromUuid] ?? 'Alguien';
        final to = names[d.toUuid] ?? 'alguien';
        return '$from le debe a $to ${Money.format(d.amountCents, d.currency)}';
      }).toList();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _title = g.name;
        _groupUuid = g.uuid;
        _selfUuid = self?.memberUuid;
        _members = [
          for (final m in members) (name: m.displayName, uuid: m.memberUuid),
        ];
        _balances = bals;
        _debts = debts;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<String?> _inviteCode() async {
    final uuid = _groupUuid;
    if (uuid == null) return null;
    return ref.read(groupInviteStoreProvider).read(uuid);
  }

  Future<void> _export() async {
    final self = _selfUuid;
    final invite = await _inviteCode();
    if (self == null || invite == null || invite.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No está el código de este grupo en el teléfono. '
            'No se puede armar el paquete.',
          ),
        ),
      );
      return;
    }
    try {
      final pkg = await ref.read(shareGroupRepositoryProvider).exportPackage(
            groupId: widget.groupId,
            fromMemberUuid: self,
          );
      final bytes = await pkg.encodeFile(invite);
      final dir = await getTemporaryDirectory();
      final file = File(
        p.join(dir.path, 'bitacora-grupo-${DateTime.now().millisecondsSinceEpoch}.btg'),
      );
      await file.writeAsBytes(bytes, flush: true);
      try {
        await ExternalActivity.run(
          () => SharePlus.instance.share(
            ShareParams(
              files: [
                XFile(file.path, mimeType: 'application/octet-stream'),
              ],
              text: 'Paquete del grupo «$_title» de Bitácora. '
                  'Ábrelo en Bitácora con el código del grupo.',
            ),
          ),
        );
      } finally {
        try {
          await file.delete();
        } catch (_) {}
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    }
  }

  Future<void> _import() async {
    final invite = await _inviteCode();
    if (invite == null || invite.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Falta el código del grupo en este teléfono.'),
        ),
      );
      return;
    }
    final picked = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.any,
    );
    final file = picked?.files.single;
    final data = file?.bytes;
    if (data == null || data.isEmpty) return;
    try {
      final pkg = await GroupPackage.decodeFile(Uint8List.fromList(data), invite);
      final group = await ref.read(shareGroupRepositoryProvider).getById(widget.groupId);
      if (group == null || pkg.groupUuid != group.uuid) {
        throw StateError('Ese paquete es de otro grupo.');
      }
      final added = await ref.read(shareGroupRepositoryProvider).importEvents(
            groupId: widget.groupId,
            incoming: pkg.events,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added == 0
                ? 'No había eventos nuevos.'
                : 'Se agregaron $added evento${added == 1 ? '' : 's'}.',
          ),
        ),
      );
      await _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    }
  }

  Future<void> _addExpense() async {
    final self = _selfUuid;
    if (self == null || _members.isEmpty) return;
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final selected = {for (final m in _members) m.uuid: true};
    var payer = self;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final t = ctx.tokens;
        return StatefulBuilder(
          builder: (context, setLocal) {
            return AlertDialog(
              title: Text(
                'Publicar gasto',
                style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'No mueve tus cuentas: solo queda en el cuaderno del grupo.',
                      style: TextStyle(color: t.mutedText, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Monto (Bs)',
                        hintText: 'Ej. 85,50',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Concepto',
                        hintText: 'Ej. Mercado',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text('Quién pagó', style: TextStyle(color: t.mutedText)),
                    DropdownButton<String>(
                      value: payer,
                      isExpanded: true,
                      items: [
                        for (final m in _members)
                          DropdownMenuItem(
                            value: m.uuid,
                            child: Text(m.name),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => payer = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    Text('Quiénes parten', style: TextStyle(color: t.mutedText)),
                    for (final m in _members)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(m.name),
                        value: selected[m.uuid] ?? false,
                        onChanged: (v) =>
                            setLocal(() => selected[m.uuid] = v ?? false),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Publicar'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true) {
      amountCtrl.dispose();
      noteCtrl.dispose();
      return;
    }
    try {
      final cents = Money.parse(amountCtrl.text);
      final parts = [
        for (final m in _members)
          if (selected[m.uuid] == true) m.uuid,
      ];
      if (parts.isEmpty) {
        throw StateError('Elige al menos un participante.');
      }
      await ref.read(shareGroupRepositoryProvider).addExpense(
            groupId: widget.groupId,
            authorUuid: self,
            expense: GroupExpensePayload(
              expenseUuid: newGroupUuid(),
              payerUuid: payer,
              amountCents: cents,
              currency: 'BOB',
              note: noteCtrl.text,
              participantUuids: parts,
            ),
          );
      await _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      amountCtrl.dispose();
      noteCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(title: Text(_title)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: tokens.expense)))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  children: [
                    Text(
                      'Integrantes',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: tokens.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in _members)
                          Chip(
                            label: Text(m.name),
                            backgroundColor: tokens.chipFill,
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Saldos',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: tokens.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_balances.isEmpty && _debts.isEmpty)
                      Text(
                        'Nadie se debe nada por ahora.',
                        style: TextStyle(color: tokens.mutedText),
                      )
                    else ...[
                      for (final b in _balances)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            b.text,
                            style: TextStyle(
                              color: b.positive ? tokens.income : tokens.expense,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      if (_debts.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Para saldar',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: tokens.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final d in _debts)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              d,
                              style: TextStyle(color: tokens.mutedText),
                            ),
                          ),
                      ],
                    ],
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _addExpense,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Publicar gasto'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _export,
                      icon: const Icon(Icons.ios_share_rounded),
                      label: const Text('Exportar paquete'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _import,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Importar paquete'),
                    ),
                  ],
                ),
    );
  }
}
