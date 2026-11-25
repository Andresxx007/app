import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import '../../core/security/lock_timeout.dart';
import 'receipt_providers.dart';

/// Ver un recibo en grande. Compartir lo saca del teléfono solo cuando el
/// usuario lo pide; el archivo temporal se borra al terminar.
class ReceiptViewerScreen extends ConsumerStatefulWidget {
  const ReceiptViewerScreen({super.key, required this.attachment});

  final Attachment attachment;

  @override
  ConsumerState<ReceiptViewerScreen> createState() =>
      _ReceiptViewerScreenState();
}

class _ReceiptViewerScreenState extends ConsumerState<ReceiptViewerScreen> {
  late final Future<Uint8List> _image = ref
      .read(receiptRepositoryProvider)
      .readImage(widget.attachment);

  Future<void> _share(Uint8List bytes) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final tmp = await getTemporaryDirectory();
      final file = File(
        p.join(tmp.path, 'recibo_${widget.attachment.id}.jpg'),
      );
      await file.writeAsBytes(bytes, flush: true);
      try {
        await ExternalActivity.run(
          () => SharePlus.instance.share(
            ShareParams(files: [XFile(file.path, mimeType: 'image/jpeg')]),
          ),
        );
      } finally {
        try {
          await file.delete();
        } catch (_) {}
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo compartir el recibo.')),
      );
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar este recibo?'),
        content: const Text(
          'La foto se borra de este teléfono. El movimiento no cambia.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(receiptRepositoryProvider).delete(widget.attachment);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      appBar: AppBar(title: const Text('Recibo')),
      body: FutureBuilder<Uint8List>(
        future: _image,
        builder: (context, snap) {
          if (snap.hasError) {
            return _Problem(
              message: '${snap.error}',
              onDelete: _delete,
            );
          }
          final bytes = snap.data;
          if (bytes == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return Column(
            children: [
              Expanded(
                child: ColoredBox(
                  color: tokens.pageBackground,
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Center(
                      child: Image.memory(
                        bytes,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Text(
                          'No se pudo mostrar la imagen.',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          key: const ValueKey('recibo-compartir'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(44, 48),
                          ),
                          onPressed: () => _share(bytes),
                          icon: const Icon(Icons.ios_share_rounded),
                          label: const Text('Compartir'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const ValueKey('recibo-eliminar'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 48),
                          ),
                          onPressed: _delete,
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: const Text('Eliminar'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.message, required this.onDelete});

  final String message;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              size: 48,
              color: tokens.mutedText,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              key: const ValueKey('recibo-error'),
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.text, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Eliminar recibo'),
            ),
          ],
        ),
      ),
    );
  }
}
