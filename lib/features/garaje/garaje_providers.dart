import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../cuenta/module_settings.dart';
import 'garaje_repository.dart';

final garajeRepositoryProvider = Provider<GarajeRepository>((ref) {
  return GarajeRepository(ref.watch(databaseProvider));
});

final vehiclesProvider = StreamProvider.autoDispose((ref) {
  return ref.watch(garajeRepositoryProvider).watchVehicles();
});

final vehicleProvider =
    FutureProvider.autoDispose.family<VehicleView?, int>((ref, id) async {
  final repo = ref.watch(garajeRepositoryProvider);
  final v = await repo.getVehicle(id);
  if (v == null) return null;
  final odo = await repo.currentOdometerKm(id);
  final stats = await repo.monthStats(id, DateTime.now());
  return VehicleView(vehicle: v, odometerKm: odo, month: stats);
});

final vehicleFillsProvider =
    StreamProvider.autoDispose.family((ref, int vehicleId) {
  return ref.watch(garajeRepositoryProvider).watchFills(vehicleId);
});

final vehicleTasksProvider =
    StreamProvider.autoDispose.family((ref, int vehicleId) {
  return ref.watch(garajeRepositoryProvider).watchTasks(vehicleId);
});

final vehicleDocumentsProvider =
    StreamProvider.autoDispose.family((ref, int vehicleId) {
  return ref.watch(garajeRepositoryProvider).watchDocuments(vehicleId);
});

/// Documentos que vencen en los próximos 7 días (Hoy).
final docsDueThisWeekProvider =
    FutureProvider.autoDispose<List<({VehicleDocument doc, Vehicle vehicle})>>(
        (ref) async {
  if ((ref.watch(garajeModuleEnabledProvider).value ?? true) == false) {
    return const [];
  }
  final repo = ref.watch(garajeRepositoryProvider);
  final docs = await repo.documentsDueWithin(7);
  final out = <({VehicleDocument doc, Vehicle vehicle})>[];
  for (final d in docs) {
    final v = await repo.getVehicle(d.vehicleId);
    if (v == null || v.archived) continue;
    out.add((doc: d, vehicle: v));
  }
  return out;
});

class VehicleView {
  const VehicleView({
    required this.vehicle,
    required this.odometerKm,
    required this.month,
  });
  final Vehicle vehicle;
  final int odometerKm;
  final VehicleMonthStats month;
}
