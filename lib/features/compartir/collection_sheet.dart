import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/share/collection_message.dart';
import '../../core/share/text_share.dart';
import '../finanzas/data/loan_repository.dart';
import '../finanzas/loan_providers.dart';

/// ¿Corresponde ofrecer «Recordar por WhatsApp»? Solo en lo que te deben,
/// sigue abierto y está vencido o por vencer.
bool canRemindLoan(LoanView v) =>
    v.isLent &&
    v.loan.status == 'open' &&
    v.remaining > 0 &&
    (v.health == LoanHealth.overdue || v.health == LoanHealth.soon);

/// Abre el texto de cobro para editarlo y compartirlo.
Future<void> showCollectionSheet(
  BuildContext context, {
  required String person,
  required int cents,
  required String currency,
  required DateTime startDate,
}) {
  return showShareTextSheet(
    context,
    title: 'Recordar por WhatsApp',
    initialText: collectionMessage(
      person: person,
      cents: cents,
      currency: currency,
      date: startDate,
    ),
  );
}

/// Muestra un texto editable y lo comparte solo al tocar «Compartir».
Future<void> showShareTextSheet(
  BuildContext context, {
  required String title,
  required String initialText,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CollectionSheet(title: title, initialText: initialText),
  );
}

/// Desde «Hoy»: busca el préstamo y abre el texto de cobro.
Future<void> remindLoanById(
  BuildContext context,
  WidgetRef ref,
  int loanId,
) async {
  final messenger = ScaffoldMessenger.of(context);
  // Riverpod 3 pausa los proveedores sin oyentes: hay que escuchar para leer.
  final sub = ref.listenManual(loanDetailProvider(loanId), (_, _) {});
  final LoanView? view;
  try {
    view = await ref.read(loanDetailProvider(loanId).future);
  } finally {
    sub.close();
  }
  if (view == null) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No se encontró el préstamo.')),
    );
    return;
  }
  if (!context.mounted) return;
  await showCollectionSheet(
    context,
    person: view.loan.person,
    cents: view.remaining,
    currency: view.loan.currency,
    startDate: view.loan.startDate,
  );
}

/// Botón «Recordar por WhatsApp» (a pantalla completa).
class RemindLoanButton extends StatelessWidget {
  const RemindLoanButton({super.key, required this.view});

  final LoanView view;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      key: const ValueKey('recordar-whatsapp'),
      style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
      onPressed: () => showCollectionSheet(
        context,
        person: view.loan.person,
        cents: view.remaining,
        currency: view.loan.currency,
        startDate: view.loan.startDate,
      ),
      icon: const Icon(Icons.chat_outlined),
      label: const Text('Recordar por WhatsApp'),
    );
  }
}

class _CollectionSheet extends ConsumerStatefulWidget {
  const _CollectionSheet({required this.title, required this.initialText});

  final String title;
  final String initialText;

  @override
  ConsumerState<_CollectionSheet> createState() => _CollectionSheetState();
}

class _CollectionSheetState extends ConsumerState<_CollectionSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initialText,
  );
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref.read(textSharerProvider).share(body);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el menú de compartir.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Revisa el mensaje y cámbialo si quieres. Al tocar «Compartir» se '
              'abre el menú de tu teléfono: tú eliges la aplicación y envías. '
              'Bitácora no envía nada sola.',
              style: TextStyle(color: tokens.mutedText),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('cobro-texto'),
              controller: _text,
              minLines: 4,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Mensaje'),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const ValueKey('cobro-compartir'),
              style: FilledButton.styleFrom(minimumSize: const Size(44, 52)),
              onPressed: _busy ? null : _share,
              icon: const Icon(Icons.ios_share_rounded),
              label: const Text('Compartir'),
            ),
          ],
        ),
      ),
    );
  }
}
