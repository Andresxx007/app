import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/share/group_package.dart';
import '../../shared/friendly_error.dart';
import 'grupos_providers.dart';

/// Une este teléfono a un grupo leyendo un paquete + el código.
class GrupoJoinScreen extends ConsumerStatefulWidget {
  const GrupoJoinScreen({super.key});

  @override
  ConsumerState<GrupoJoinScreen> createState() => _GrupoJoinScreenState();
}

class _GrupoJoinScreenState extends ConsumerState<GrupoJoinScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  Uint8List? _bytes;
  String? _fileLabel;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authControllerProvider);
    _name.text = auth.displayName ?? '';
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.any,
    );
    final f = picked?.files.single;
    if (f?.bytes == null) return;
    setState(() {
      _bytes = Uint8List.fromList(f!.bytes!);
      _fileLabel = f.name;
    });
  }

  Future<void> _join() async {
    final bytes = _bytes;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Elige primero el paquete del grupo.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final invite = _code.text;
      final pkg = await GroupPackage.decodeFile(bytes, invite);
      final result = await ref.read(shareGroupRepositoryProvider).joinFromPackage(
            package: pkg,
            inviteCode: invite,
            myDisplayName: _name.text,
          );
      final group =
          await ref.read(shareGroupRepositoryProvider).getById(result.groupId);
      if (group != null) {
        await ref.read(groupInviteStoreProvider).save(group.uuid, invite);
        // Si el nombre quedó genérico, déjalo editable luego; si venía vacío ok.
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.added == 0
                ? 'Ya estabas en este grupo.'
                : 'Listo. Entraron ${result.added} evento${result.added == 1 ? '' : 's'}.',
          ),
        ),
      );
      context.go('/cuenta/grupos/${result.groupId}');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      backgroundColor: tokens.pageBackground,
      appBar: AppBar(title: const Text('Unirse a un grupo')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text(
            'Pide el paquete a quien creó el grupo y el código que anotaron '
            'en persona.',
            style: TextStyle(color: tokens.mutedText, height: 1.4),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.attach_file_rounded),
            label: Text(_fileLabel ?? 'Elegir paquete (.btg)'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Código del grupo',
              hintText: '16 caracteres',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Tu nombre en el grupo',
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _join,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Unirme'),
          ),
        ],
      ),
    );
  }
}
