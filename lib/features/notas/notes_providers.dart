import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../agenda/agenda_providers.dart';
import 'data/notes_repository.dart';
import 'voice_service.dart';

final notesRepositoryProvider = Provider<NotesRepository>((ref) {
  return NotesRepository(
    ref.watch(databaseProvider),
    ref.watch(agendaRepositoryProvider),
  );
});

final notesProvider = StreamProvider<List<NoteView>>((ref) {
  return ref.watch(notesRepositoryProvider).watchNotes();
});

final voiceServiceProvider = Provider<VoiceService>((ref) {
  final service = VoiceService();
  ref.onDispose(() {
    service.cancel();
  });
  return service;
});
