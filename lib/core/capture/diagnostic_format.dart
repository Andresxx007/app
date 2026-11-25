import 'capture_models.dart';

/// Grupos de cifras separados por espacio o guion (teléfonos: 7012 3456).
final RegExp _groupedDigits = RegExp(r'\d{3,}(?:[ -]\d{3,})+');

/// Cualquier número de 6 o más cifras seguidas (cuentas, teléfonos, códigos).
final RegExp _longDigits = RegExp(r'\d{6,}');

String _zeros(Match m) => m[0]!.replaceAll(RegExp(r'\d'), '0');

/// Reemplaza por ceros todo número largo, conservando el largo y los
/// separadores. Los montos (`35.00`, `1.000,50`) no se tocan.
///
/// Los nombres de personas NO se anonimizan aquí: los anonimiza el dueño a mano
/// antes de compartir el texto.
String zeroLongNumbers(String input) {
  return input.replaceAllMapped(_groupedDigits, _zeros).replaceAllMapped(
        _longDigits,
        _zeros,
      );
}

/// Texto que el botón «Copiar» deja en el portapapeles.
String formatDiagnosticForCopy(List<DiagnosticEntry> entries) {
  final b = StringBuffer()
    ..writeln('Diagnóstico de captura de Bitácora')
    ..writeln('Notificaciones: ${entries.length}')
    ..writeln('Los números de 6 o más cifras están reemplazados por ceros.')
    ..writeln('Revisa y cambia a mano los nombres de personas antes de enviar.');
  var i = 0;
  for (final e in entries) {
    i++;
    String field(String? v) {
      final s = v?.trim();
      return (s == null || s.isEmpty) ? '(vacío)' : zeroLongNumbers(s);
    }

    b
      ..writeln()
      ..writeln('--- $i ---')
      ..writeln('paquete: ${e.package}')
      ..writeln('categoría: ${field(e.category)}')
      ..writeln('título: ${field(e.title)}')
      ..writeln('título grande: ${field(e.titleBig)}')
      ..writeln('texto: ${field(e.text)}')
      ..writeln('texto expandido: ${field(e.bigText)}');
  }
  return b.toString().trimRight();
}
