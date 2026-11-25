import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Lado más largo de la foto guardada, en píxeles.
const receiptMaxSide = 1280;
const receiptJpegQuality = 70;
const receiptThumbSide = 200;

class ProcessedReceipt {
  const ProcessedReceipt({required this.jpeg, required this.thumb});
  final Uint8List jpeg;
  final Uint8List thumb;
}

/// La imagen no se pudo leer (no es una foto válida).
class ReceiptImageException implements Exception {
  const ReceiptImageException();
  @override
  String toString() => 'No se pudo leer la imagen';
}

/// Reduce una foto a 1280 px, JPEG calidad 70, y saca una miniatura. Corre en
/// un hilo aparte para no trabar la pantalla. Sin OCR, sin red.
Future<ProcessedReceipt> processReceiptImage(Uint8List original) async {
  final result = await Isolate.run(() => _process(original));
  if (result == null) throw const ReceiptImageException();
  return result;
}

ProcessedReceipt? _process(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  var image = img.bakeOrientation(decoded);
  final longest = image.width > image.height ? image.width : image.height;
  if (longest > receiptMaxSide) {
    image = image.width >= image.height
        ? img.copyResize(
            image,
            width: receiptMaxSide,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            image,
            height: receiptMaxSide,
            interpolation: img.Interpolation.average,
          );
  }
  final jpeg = Uint8List.fromList(
    img.encodeJpg(image, quality: receiptJpegQuality),
  );
  final thumb = image.width >= image.height
      ? img.copyResize(
          image,
          width: receiptThumbSide,
          interpolation: img.Interpolation.average,
        )
      : img.copyResize(
          image,
          height: receiptThumbSide,
          interpolation: img.Interpolation.average,
        );
  return ProcessedReceipt(
    jpeg: jpeg,
    thumb: Uint8List.fromList(img.encodeJpg(thumb, quality: 60)),
  );
}
