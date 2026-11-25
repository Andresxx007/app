import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import 'agenda_providers.dart';

class EventoFormScreen extends ConsumerStatefulWidget {
  const EventoFormScreen({
    super.key,
    this.eventId,
    this.initialDay,
  });

  final int? eventId;
  final DateTime? initialDay;

  @override
  ConsumerState<EventoFormScreen> createState() => _EventoFormScreenState();
}

class _EventoFormScreenState extends ConsumerState<EventoFormScreen> {
  final _title = TextEditingController();
  final _notes = TextEditingController();
  String _type = 'event';
  bool _allDay = false;
  bool _important = false;
  String _repeat = 'none';
  int? _notifyMinutes = 30;
  late DateTime _start;
  bool _saving = false;
  bool _loaded = false;

  static const _notifyOptions = <int?, String>{
    null: 'Sin aviso',
    15: '15 minutos antes',
    30: '30 minutos antes',
    60: '1 hora antes',
    1440: '1 día antes',
    4320: '3 días antes',
  };

  @override
  void initState() {
    super.initState();
    final base = widget.initialDay ?? DateTime.now();
    final now = DateTime.now();
    _start = DateTime(
      base.year,
      base.month,
      base.day,
      now.hour + 1,
      0,
    );
    if (widget.eventId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadIfNeeded());
    } else {
      _loaded = true;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadIfNeeded() async {
    if (_loaded || widget.eventId == null) {
      _loaded = true;
      return;
    }
    final e =
        await ref.read(agendaRepositoryProvider).getEvent(widget.eventId!);
    if (e == null || !mounted) return;
    setState(() {
      _title.text = e.title;
      _notes.text = e.notes ?? '';
      _type = e.type;
      _allDay = e.allDay;
      _important = e.isImportant;
      _repeat = e.repeat;
      _notifyMinutes = e.notifyMinutesBefore;
      _start = e.start.toLocal();
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe un título')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(agendaRepositoryProvider);
      final wantsReminders = _notifyMinutes != null || _important;
      if (widget.eventId == null) {
        await repo.createEvent(
          title: title,
          type: _type,
          start: _start,
          allDay: _allDay,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          notifyMinutesBefore: _notifyMinutes,
          isImportant: _important,
          repeat: _repeat,
        );
      } else {
        await repo.updateEvent(
          id: widget.eventId!,
          title: title,
          type: _type,
          start: _start,
          allDay: _allDay,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          notifyMinutesBefore: _notifyMinutes,
          clearNotify: _notifyMinutes == null,
          isImportant: _important,
          repeat: _repeat,
        );
      }
      ref.invalidate(allEventsProvider);
      if (!mounted) return;
      if (wantsReminders) {
        final ok =
            (await ref.read(reminderSchedulerProvider).permissionStatus()).ok;
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Evento guardado. Faltan permisos de avisos: ábrelos en Salud de alarmas.',
              ),
            ),
          );
        }
      }
      if (!mounted) return;
      context.pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo guardar el evento. Inténtalo de nuevo.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final editing = widget.eventId != null;
    final bottom = MediaQuery.paddingOf(context).bottom;

    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Editar' : 'Nuevo'),
        actions: [
          if (editing)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Eliminar'),
                    content: const Text('¿Borrar este elemento de la agenda?'),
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
                if (ok == true) {
                  await ref
                      .read(agendaRepositoryProvider)
                      .deleteEvent(widget.eventId!);
                  ref.invalidate(allEventsProvider);
                  if (context.mounted) context.pop();
                }
              },
            ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 24 + bottom),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'event',
                label: Text('Evento'),
                icon: Icon(Icons.event_rounded),
              ),
              ButtonSegment(
                value: 'task',
                label: Text('Tarea'),
                icon: Icon(Icons.check_circle_outline),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Título',
              hintText: 'Ej. Reunión, estudiar, pagar…',
            ),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _allDay,
            onChanged: (v) => setState(() {
              _allDay = v;
              if (v) {
                _start = DateTime(_start.year, _start.month, _start.day, 9);
              }
            }),
            title: Text(
              'Ocupa todo el día',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: tokens.text,
              ),
            ),
            subtitle: const Text(
              'Actívalo si no tiene hora exacta (cumpleaños, feriado…). '
              'No es el aviso: el aviso se elige aparte abajo.',
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: const Text('Fecha'),
            subtitle: Text(
              DateFormat('EEEE d MMMM y', 'es_BO').format(_start),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _start,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
                helpText: 'Elige el día',
              );
              if (d == null || !mounted) return;
              setState(() {
                _start = DateTime(
                  d.year,
                  d.month,
                  d.day,
                  _allDay ? 9 : _start.hour,
                  _allDay ? 0 : _start.minute,
                );
              });
            },
          ),
          if (!_allDay)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_rounded),
              title: const Text('Hora'),
              subtitle: Text(
                DateFormat('HH:mm', 'es_BO').format(_start),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              trailing: const Icon(Icons.access_time),
              onTap: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: TimeOfDay.fromDateTime(_start),
                  helpText: '¿A qué hora?',
                );
                if (t == null || !mounted) return;
                setState(() {
                  _start = DateTime(
                    _start.year,
                    _start.month,
                    _start.day,
                    t.hour,
                    t.minute,
                  );
                });
              },
            ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            // ignore: deprecated_member_use
            value: _notifyOptions.containsKey(_notifyMinutes)
                ? _notifyMinutes
                : 30,
            decoration: const InputDecoration(
              labelText: 'Aviso (notificación)',
              helperText: 'Te avisa antes de la fecha/hora del evento',
            ),
            items: [
              for (final e in _notifyOptions.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _notifyMinutes = v),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            // ignore: deprecated_member_use
            value: _repeat,
            decoration: const InputDecoration(labelText: 'Repetición'),
            items: const [
              DropdownMenuItem(value: 'none', child: Text('No se repite')),
              DropdownMenuItem(value: 'daily', child: Text('Todos los días')),
              DropdownMenuItem(
                value: 'weekdays',
                child: Text('Lunes a viernes'),
              ),
              DropdownMenuItem(value: 'weekly', child: Text('Cada semana')),
              DropdownMenuItem(value: 'monthly', child: Text('Cada mes')),
            ],
            onChanged: (v) => setState(() => _repeat = v ?? 'none'),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _important,
            onChanged: (v) => setState(() => _important = v),
            title: Text(
              'Alarma a pantalla completa',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: tokens.text,
              ),
            ),
            subtitle: Text(
              _allDay
                  ? 'Sonará a las 09:00 del día elegido (además del aviso).'
                  : 'Suena a la hora exacta (además del aviso anticipado).',
            ),
          ),
          TextField(
            controller: _notes,
            decoration: const InputDecoration(labelText: 'Notas (opcional)'),
            maxLines: 3,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
        ],
      ),
    );
  }
}
