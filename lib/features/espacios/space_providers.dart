import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import 'space_repository.dart';

final spaceRepositoryProvider = Provider<SpaceRepository>((ref) {
  return SpaceRepository(ref.watch(databaseProvider));
});

/// Espacios activos (sin archivados), «Personal» primero.
final spacesProvider = StreamProvider<List<Space>>((ref) {
  return ref.watch(spaceRepositoryProvider).watchSpaces();
});

/// Todos los espacios, también los archivados.
final allSpacesProvider = StreamProvider<List<Space>>((ref) {
  return ref.watch(spaceRepositoryProvider).watchSpaces(includeArchived: true);
});

final spaceUsageProvider = StreamProvider<List<SpaceUsage>>((ref) {
  return ref.watch(spaceRepositoryProvider).watchUsage();
});

const _kActiveSpace = 'active_space_id';
const _kLastSpace = 'last_space_id';

/// Filtro de Resumen, listas, reportes y «Hoy»: nulo = «Todo», o el id de un
/// espacio. Se recuerda entre aperturas.
class ActiveSpaceNotifier extends Notifier<int?> {
  @override
  int? build() {
    Future.microtask(_hydrate);
    return null;
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getInt(_kActiveSpace);
      if (v == null || v <= 0) return;
      // Si el espacio se archivó o ya no existe, se vuelve a «Todo».
      final active = await ref.read(spaceRepositoryProvider).watchSpaces().first;
      if (active.any((s) => s.id == v)) state = v;
    } catch (_) {
      // Sin preferencias disponibles (por ejemplo en pruebas): queda en «Todo».
    }
  }

  Future<void> set(int? spaceId) async {
    state = spaceId;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (spaceId == null) {
        await prefs.remove(_kActiveSpace);
      } else {
        await prefs.setInt(_kActiveSpace, spaceId);
      }
    } catch (_) {
      // El filtro sigue activo aunque no se pueda recordar.
    }
  }
}

final activeSpaceProvider =
    NotifierProvider<ActiveSpaceNotifier, int?>(ActiveSpaceNotifier.new);

/// Último espacio usado al guardar un movimiento: es el valor por defecto del
/// siguiente. Si ese espacio ya no existe o está archivado, vuelve a Personal.
Future<int> lastUsedSpaceId(Iterable<Space> activeSpaces) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getInt(_kLastSpace) ?? AppDatabase.personalSpaceId;
    return activeSpaces.any((s) => s.id == id)
        ? id
        : AppDatabase.personalSpaceId;
  } catch (_) {
    return AppDatabase.personalSpaceId;
  }
}

Future<void> rememberLastSpace(int spaceId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kLastSpace, spaceId);
  } catch (_) {}
}
