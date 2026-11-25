import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'hoy_repository.dart';

/// Datos de «Hoy». Se recalculan solos cuando cambia algo que los alimenta.
final hoyProvider = StreamProvider.autoDispose<HoyData>((ref) {
  return HoyRepository(ref.watch(databaseProvider)).watch();
});
