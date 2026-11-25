import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/capture/capture_models.dart';
import '../../core/capture/capture_providers.dart';
import '../../core/capture/diagnostic_format.dart';
import 'diagnostic_strip.dart';

/// Modo diagnóstico: muestra, solo en memoria, cómo llegan los avisos de las
/// apps marcadas, para poder ajustar la lectura de cada banco.
class CapturaDiagnosticoScreen extends ConsumerStatefulWidget {
  const CapturaDiagnosticoScreen({super.key});

  @override
  ConsumerState<CapturaDiagnosticoScreen> createState() =>
      _CapturaDiagnosticoScreenState();
}

class _CapturaDiagnosticoScreenState
    extends ConsumerState<CapturaDiagnosticoScreen> {
  CaptureStatus? _status;
  List<DiagnosticEntry> _entries = const [];
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final ch = ref.read(captureChannelProvider);
    final s = await ch.status();
    final entries =
        s.diagnosticOn ? await ch.diagnosticEntries() : <DiagnosticEntry>[];
    if (!mounted) return;
    ref
        .read(diagnosticProvider.notifier)
        .syncWith(on: s.diagnosticOn, secondsLeft: s.diagnosticSecondsLeft);
    setState(() {
      _status = s;
      _entries = entries;
    });
  }

  Future<void> _start() async {
    await ref.read(diagnosticProvider.notifier).start();
    await _refresh();
  }

  Future<void> _stop() async {
    await ref.read(diagnosticProvider.notifier).stop();
    await _refresh();
  }

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: formatDiagnosticForCopy(_entries)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Copiado. Los números de 6 o más cifras quedaron en ceros. '
          'Cambia a mano los nombres de personas antes de enviarlo.',
        ),
        duration: Duration(seconds: 6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final s = _status;
    final on = ref.watch(diagnosticProvider) != null;
    final canStart = (s?.enabled ?? false) &&
        (s?.permission ?? false) &&
        (s?.selected ?? 0) > 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Modo diagnóstico')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                const DiagnosticStrip(margin: EdgeInsets.only(bottom: 12)),
                Text(
                  'Sirve para ver cómo llegan los avisos de tus bancos y poder '
                  'leerlos bien. Mientras está encendido, Bitácora guarda en '
                  'la memoria del teléfono el texto de las apps que marcaste.\n\n'
                  '• No se escribe en disco ni entra en los respaldos.\n'
                  '• Se apaga solo a los 30 minutos y al cerrar la app.\n'
                  '• Al copiar, los números de 6 o más cifras se cambian por '
                  'ceros. Los nombres de personas los cambias tú a mano.',
                  style: TextStyle(color: t.mutedText, height: 1.4),
                ),
                const SizedBox(height: 16),
                if (!on)
                  FilledButton(
                    onPressed: canStart ? _start : null,
                    child: const Text('Encender modo diagnóstico'),
                  )
                else
                  OutlinedButton(
                    onPressed: _stop,
                    child: const Text('Apagar y borrar lo guardado'),
                  ),
                if (!on && !canStart) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Primero activa la captura, da el acceso y marca al menos '
                    'una app.',
                    style: TextStyle(color: t.mutedText),
                  ),
                ],
                if (on) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _entries.isEmpty
                              ? 'Esperando notificaciones…'
                              : '${_entries.length} notificaciones',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: t.text,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _entries.isEmpty ? null : _copy,
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        label: const Text('Copiar'),
                      ),
                    ],
                  ),
                  for (final e in _entries) _EntryCard(entry: e),
                ],
              ],
            ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry});

  final DiagnosticEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget row(String name, String? value) {
      final v = value?.trim();
      final shown = (v == null || v.isEmpty) ? '(vacío)' : zeroLongNumbers(v);
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$name: ',
                style: TextStyle(
                  color: t.mutedText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(text: shown, style: TextStyle(color: t.text)),
            ],
          ),
          style: const TextStyle(fontSize: 13),
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.package,
            style: TextStyle(fontWeight: FontWeight.w800, color: t.text),
          ),
          row('categoría', entry.category),
          row('título', entry.title),
          row('título grande', entry.titleBig),
          row('texto', entry.text),
          row('texto expandido', entry.bigText),
        ],
      ),
    );
  }
}
