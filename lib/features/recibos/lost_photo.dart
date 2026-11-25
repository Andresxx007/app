import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../finanzas/providers.dart';
import 'receipt_cipher.dart';
import 'receipt_providers.dart';

/// Recuperar la foto del recibo cuando HyperOS (o Android) cierra la app
/// mientras la cámara está abierta (1.10 B5).
///
/// Antes de abrir la cámara se anota a qué movimiento iba la foto (solo un
/// número, 0 = movimiento nuevo). Si la app muere y la cámara alcanzó a
/// entregar la foto, `image_picker` la guarda y [fetchLostPhotoBytes] la
/// recupera al volver a abrir la app. Todo ocurre en el teléfono.
const lostPhotoPrefsKey = 'receipt_camera_pending';

/// Cómo se pide la foto perdida. Se cambia en pruebas.
typedef LostPhotoFetcher = Future<Uint8List?> Function();

Future<Uint8List?> fetchLostPhotoBytes() async {
  if (!Platform.isAndroid) return null;
  final response = await ImagePicker().retrieveLostData();
  if (response.isEmpty || response.exception != null) return null;
  final file =
      response.file ??
      ((response.files?.isNotEmpty ?? false) ? response.files!.first : null);
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  try {
    await File(file.path).delete();
  } catch (_) {}
  return bytes;
}

final lostPhotoFetcherProvider = Provider<LostPhotoFetcher>(
  (ref) => fetchLostPhotoBytes,
);

/// Anota el movimiento al que iba la foto antes de abrir la cámara.
Future<void> markCameraPending(int? transactionId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(lostPhotoPrefsKey, transactionId ?? 0);
  } catch (_) {}
}

Future<void> clearCameraPending() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(lostPhotoPrefsKey);
  } catch (_) {}
}

/// Foto recuperada que espera un formulario de movimiento nuevo.
class RecoveredPhoto extends Notifier<Uint8List?> {
  @override
  Uint8List? build() => null;

  void put(Uint8List bytes) => state = bytes;

  /// La entrega una sola vez.
  Uint8List? take() {
    final v = state;
    state = null;
    return v;
  }
}

final recoveredPhotoProvider = NotifierProvider<RecoveredPhoto, Uint8List?>(
  RecoveredPhoto.new,
);

const lostPhotoQuestion =
    'Recuperamos la foto que tomaste. ¿Agregarla al movimiento?';

/// Se llama una vez al entrar a la app ya desbloqueada. Si hay una foto
/// perdida, pregunta; si el usuario acepta, la agrega al movimiento que se
/// estaba editando o, si era uno nuevo, abre el formulario con la foto.
Future<void> recoverLostPhoto(BuildContext context, WidgetRef ref) async {
  final fetch = ref.read(lostPhotoFetcherProvider);
  int? target;
  Uint8List? bytes;
  try {
    final prefs = await SharedPreferences.getInstance();
    target = prefs.getInt(lostPhotoPrefsKey);
    bytes = await fetch();
  } catch (_) {
    bytes = null;
  }
  // Lo anotado ya cumplió su función, haya o no foto.
  await clearCameraPending();
  if (bytes == null || !context.mounted) return;

  final accept = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Foto recuperada'),
      content: const Text(lostPhotoQuestion),
      actions: [
        TextButton(
          key: const ValueKey('foto-descartar'),
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Descartar'),
        ),
        FilledButton(
          key: const ValueKey('foto-agregar'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Agregar'),
        ),
      ],
    ),
  );
  if (accept != true || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  if (target != null && target > 0) {
    final tx = await ref.read(financeRepositoryProvider).transactionById(target);
    if (tx != null) {
      try {
        await ref.read(receiptRepositoryProvider).attach(tx.id, bytes);
        messenger.showSnackBar(
          const SnackBar(content: Text('Foto agregada al movimiento.')),
        );
      } on ReceiptException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
      return;
    }
  }
  // Movimiento nuevo (o el original ya no existe): se abre el formulario con
  // la foto lista para guardarse junto con el gasto.
  ref.read(recoveredPhotoProvider.notifier).put(bytes);
  router.push('/movimientos/nuevo?kind=expense');
}
