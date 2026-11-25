import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/theme.dart';
import '../../core/db/database.dart';
import 'lost_photo.dart';
import 'receipt_cipher.dart';
import 'receipt_providers.dart';
import 'receipt_repository.dart';
import 'receipt_viewer.dart';

/// De dónde sale la foto. Se puede cambiar en pruebas.
typedef ReceiptPicker = Future<Uint8List?> Function(ImageSource source);

Future<Uint8List?> pickReceiptBytes(ImageSource source) async {
  final file = await ImagePicker().pickImage(source: source);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  // La foto original que dejó el selector en la caché ya no hace falta.
  try {
    await File(file.path).delete();
  } catch (_) {}
  return bytes;
}

final receiptPickerProvider = Provider<ReceiptPicker>(
  (ref) => pickReceiptBytes,
);

/// Sección «Recibos» del formulario de movimiento: hasta 3 fotos por
/// movimiento, tomadas con la cámara del sistema o elegidas de la galería.
///
/// Con un movimiento nuevo las fotos esperan en [pending] y se guardan junto
/// con el movimiento. Al editar, cada foto se guarda en cuanto se agrega.
class ReceiptsField extends ConsumerStatefulWidget {
  const ReceiptsField({
    super.key,
    required this.pending,
    required this.onPendingChanged,
    this.transactionId,
  });

  final int? transactionId;
  final List<Uint8List> pending;
  final ValueChanged<List<Uint8List>> onPendingChanged;

  @override
  ConsumerState<ReceiptsField> createState() => _ReceiptsFieldState();
}

class _ReceiptsFieldState extends ConsumerState<ReceiptsField> {
  bool _busy = false;

  Future<void> _add(ImageSource source, int savedCount) async {
    final messenger = ScaffoldMessenger.of(context);
    final picker = ref.read(receiptPickerProvider);
    final repo = ref.read(receiptRepositoryProvider);
    setState(() => _busy = true);
    try {
      // Si Android cierra la app con la cámara abierta, esto permite ofrecer la
      // foto al volver a abrirla (ver lost_photo.dart).
      await markCameraPending(widget.transactionId);
      final bytes = await picker(source);
      await clearCameraPending();
      if (bytes == null || !mounted) return;
      final id = widget.transactionId;
      if (id == null) {
        widget.onPendingChanged([...widget.pending, bytes]);
      } else {
        await repo.attach(id, bytes);
      }
    } on ReceiptException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            source == ImageSource.camera
                ? 'No se pudo abrir la cámara.'
                : 'No se pudo abrir la galería.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(int savedCount) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('recibo-camara'),
              minTileHeight: 56,
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tomar foto'),
              subtitle: const Text('Usa la cámara de tu teléfono'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              key: const ValueKey('recibo-galeria'),
              minTileHeight: 56,
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Elegir de la galería'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _add(source, savedCount);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final id = widget.transactionId;
    final saved = id == null
        ? const <Attachment>[]
        : (ref.watch(receiptsOfProvider(id)).value ?? const <Attachment>[]);
    final total = saved.length + widget.pending.length;
    final full = total >= maxReceiptsPerTransaction;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recibos',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: tokens.text,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Opcional. Hasta $maxReceiptsPerTransaction fotos, guardadas cifradas '
          'en este teléfono.',
          style: TextStyle(
            color: tokens.mutedText,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        if (total > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final a in saved)
                  _SavedTile(attachment: a, onOpen: () => _open(a)),
                for (var i = 0; i < widget.pending.length; i++)
                  _PendingTile(
                    bytes: widget.pending[i],
                    onRemove: () => widget.onPendingChanged([
                      for (var j = 0; j < widget.pending.length; j++)
                        if (j != i) widget.pending[j],
                    ]),
                  ),
              ],
            ),
          ),
        OutlinedButton.icon(
          key: const ValueKey('recibo-agregar'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
          onPressed: _busy || full ? null : () => _choose(saved.length),
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_a_photo_outlined),
          label: Text(full ? 'Ya tiene 3 recibos' : 'Agregar recibo'),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Future<void> _open(Attachment a) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ReceiptViewerScreen(attachment: a)),
    );
  }
}

class _TileFrame extends StatelessWidget {
  const _TileFrame({required this.child, this.onTap, this.semanticLabel});

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      child: Material(
        color: tokens.chipFill,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tokens.cardBorder),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SavedTile extends ConsumerWidget {
  const _SavedTile({required this.attachment, required this.onOpen});

  final Attachment attachment;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    return _TileFrame(
      onTap: onOpen,
      semanticLabel: 'Ver recibo',
      child: FutureBuilder<Uint8List>(
        future: ref.read(receiptRepositoryProvider).readThumb(attachment),
        builder: (context, snap) {
          if (snap.hasError) {
            return Icon(Icons.broken_image_outlined, color: tokens.mutedText);
          }
          final data = snap.data;
          if (data == null) {
            return const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          return Image.memory(
            data,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) =>
                Icon(Icons.broken_image_outlined, color: tokens.mutedText),
          );
        },
      ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({required this.bytes, required this.onRemove});

  final Uint8List bytes;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TileFrame(
          child: Image.memory(
            bytes,
            fit: BoxFit.cover,
            cacheWidth: 200,
            errorBuilder: (_, _, _) =>
                Icon(Icons.broken_image_outlined, color: tokens.mutedText),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          onPressed: onRemove,
          child: const Text('Quitar'),
        ),
      ],
    );
  }
}

/// Fotos de un movimiento, en solo lectura (para el detalle). No muestra nada
/// si no hay recibos.
class ReceiptsStrip extends ConsumerWidget {
  const ReceiptsStrip({super.key, required this.transactionId});

  final int transactionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list =
        ref.watch(receiptsOfProvider(transactionId)).value ??
        const <Attachment>[];
    if (list.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recibos',
            style: TextStyle(
              color: tokens.mutedText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final a in list)
                _SavedTile(
                  attachment: a,
                  onOpen: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ReceiptViewerScreen(attachment: a),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}