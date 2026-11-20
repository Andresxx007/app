import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../agenda/data/agenda_repository.dart';

class NoteView {
  const NoteView({required this.note, this.reminder});

  final Note note;
  final Event? reminder;

  bool get hasReminder => reminder != null && !(reminder!.done);
}

class NotesRepository {
  NotesRepository(this._db, this._agenda);

  final AppDatabase _db;
  final AgendaRepository _agenda;

  Stream<List<NoteView>> watchNotes() {
    // asyncMap (no asyncExpand): al guardar una nota se emite al instante.
    return (_db.select(_db.notes)
          ..orderBy([(n) => OrderingTerm.desc(n.createdAt)]))
        .watch()
        .asyncMap((notes) async {
      final events = await _db.select(_db.events).get();
      final byId = {for (final e in events) e.id: e};
      return [
        for (final n in notes)
          NoteView(
            note: n,
            reminder: n.eventId == null ? null : byId[n.eventId],
          ),
      ];
    });
  }

  Future<int> createNote({
    required String body,
    DateTime? reminderAt,
    bool importantReminder = false,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) throw ArgumentError('empty');

    int? eventId;
    if (reminderAt != null) {
      final title = _titleFrom(trimmed);
      eventId = await _agenda.createEvent(
        title: title,
        type: 'task',
        start: reminderAt,
        notes: trimmed,
        notifyMinutesBefore: 0,
        isImportant: importantReminder,
        sourceType: 'note',
      );
    }

    final id = await _db.into(_db.notes).insert(
          NotesCompanion.insert(
            body: trimmed,
            createdAt: DateTime.now().toUtc(),
            eventId: Value(eventId),
          ),
        );

    if (eventId != null) {
      await (_db.update(_db.events)..where((e) => e.id.equals(eventId!)))
          .write(EventsCompanion(sourceId: Value(id)));
    }
    return id;
  }

  Future<void> updateNote({
    required int id,
    required String body,
  }) {
    return (_db.update(_db.notes)..where((n) => n.id.equals(id))).write(
      NotesCompanion(body: Value(body.trim())),
    );
  }

  Future<void> attachReminder({
    required int noteId,
    required DateTime reminderAt,
    bool important = false,
  }) async {
    final note = await (_db.select(_db.notes)
          ..where((n) => n.id.equals(noteId)))
        .getSingle();
    if (note.eventId != null) {
      await _agenda.deleteEvent(note.eventId!);
    }
    final eventId = await _agenda.createEvent(
      title: _titleFrom(note.body),
      type: 'task',
      start: reminderAt,
      notes: note.body,
      notifyMinutesBefore: 0,
      isImportant: important,
      sourceType: 'note',
      sourceId: noteId,
    );
    await (_db.update(_db.notes)..where((n) => n.id.equals(noteId))).write(
      NotesCompanion(eventId: Value(eventId)),
    );
  }

  Future<void> removeReminder(int noteId) async {
    final note = await (_db.select(_db.notes)
          ..where((n) => n.id.equals(noteId)))
        .getSingle();
    if (note.eventId != null) {
      await _agenda.deleteEvent(note.eventId!);
    }
    await (_db.update(_db.notes)..where((n) => n.id.equals(noteId))).write(
      const NotesCompanion(eventId: Value(null)),
    );
  }

  Future<void> deleteNote(int id) async {
    final note = await (_db.select(_db.notes)..where((n) => n.id.equals(id)))
        .getSingleOrNull();
    if (note?.eventId != null) {
      await _agenda.deleteEvent(note!.eventId!);
    }
    await (_db.delete(_db.notes)..where((n) => n.id.equals(id))).go();
  }

  static String _titleFrom(String body) {
    final oneLine = body.split('\n').first.trim();
    if (oneLine.length <= 48) return oneLine;
    return '${oneLine.substring(0, 48)}…';
  }
}
