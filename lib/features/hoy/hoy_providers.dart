import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../agenda/agenda_providers.dart';
import '../dolares/dolares_providers.dart';
import '../espacios/space_providers.dart';
import 'hoy_repository.dart';
import 'money_reminder_service.dart';

/// Datos de «Hoy». Se recalculan solos cuando cambia algo que los alimenta.
final hoyProvider = StreamProvider.autoDispose<HoyData>((ref) {
  return HoyRepository(
    ref.watch(databaseProvider),
    spaceId: ref.watch(activeSpaceProvider),
    fxRateE4: ref.watch(fxLedgerRateProvider),
  ).watch();
});

final closeDayProvider = StreamProvider.autoDispose<CloseDayData>((ref) {
  return HoyRepository(
    ref.watch(databaseProvider),
    spaceId: ref.watch(activeSpaceProvider),
  ).watchCloseDay();
});

final moneyReminderServiceProvider = Provider<MoneyReminderService>((ref) {
  return MoneyReminderService(
    ref.watch(databaseProvider),
    ref.watch(notificationServiceProvider),
  );
});

/// Se reinicia sola si cambia la base (p. ej. tras restaurar un respaldo).
final moneyReminderSyncProvider = Provider<MoneyReminderSync>((ref) {
  final sync = MoneyReminderSync(
    ref.watch(databaseProvider),
    ref.watch(moneyReminderServiceProvider),
  );
  ref.onDispose(sync.stop);
  return sync;
});
