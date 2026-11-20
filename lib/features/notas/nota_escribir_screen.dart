import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import 'notes_providers.dart';

class NotaEscribirScreen extends ConsumerStatefulWidget {
  const NotaEscribirScreen({super.key});

  @override
  ConsumerState<NotaEscribirScreen> createState() => _NotaEscribirScreenState();
}

class _NotaEscribirScreenState extends ConsumerState<NotaEscribirScreen> {
  final _body = TextEditingController();
  DateTime? _reminderAt;
  var _important = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickReminder() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _reminderAt ?? now.add(const Duration(hours: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 2)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _reminderAt ?? now.add(const Duration(hours: 1)),
      ),
    );
    if (time == null || !mounted) return;
    setState(() {
      _reminderAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _save() async {
    final text = _body.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Escribe algo antes de guardar');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(notesRepositoryProvider).createNote(
            body: text,
            reminderAt: _reminderAt,
            importantReminder: _important,
          );
      ref.invalidate(notesProvider);
      if (mounted) context.pop();
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo guardar');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Escribir nota')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          TextField(
            controller: _body,
            minLines: 8,
            maxLines: 16,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 18, height: 1.45),
            decoration: InputDecoration(
              hintText: 'Escribe tu nota…',
              filled: true,
              fillColor: dark ? const Color(0xFF0A2748) : Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.alarm_rounded,
              color: dark ? AppColors.teal : AppColors.royal,
            ),
            title: Text(
              _reminderAt == null
                  ? 'Sin recordatorio'
                  : DateFormat("d MMM y · HH:mm", 'es_BO').format(_reminderAt!),
            ),
            trailing: _reminderAt == null
                ? IconButton(
                    onPressed: _pickReminder,
                    icon: const Icon(Icons.add_alert_outlined),
                  )
                : IconButton(
                    onPressed: () => setState(() => _reminderAt = null),
                    icon: const Icon(Icons.close_rounded),
                  ),
            onTap: _pickReminder,
          ),
          if (_reminderAt != null)
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Importante'),
              value: _important,
              onChanged: (v) => setState(() => _important = v),
            ),
          if (_error != null)
            Text(
              _error!,
              style: const TextStyle(
                color: AppColors.expense,
                fontWeight: FontWeight.w700,
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Guardar nota'),
          ),
        ],
      ),
    );
  }
}
