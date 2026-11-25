import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../finanzas/providers.dart';
import 'pasanaku_repository.dart';

final pasanakuRepositoryProvider = Provider<PasanakuRepository>((ref) {
  return PasanakuRepository(
    ref.watch(databaseProvider),
    ref.watch(financeRepositoryProvider),
  );
});

final pasanakuGroupsProvider =
    StreamProvider.autoDispose<List<PasanakuGroup>>((ref) {
  return ref.watch(pasanakuRepositoryProvider).watchGroups();
});

final pasanakuArchivedProvider =
    StreamProvider.autoDispose<List<PasanakuGroup>>((ref) {
  return ref.watch(pasanakuRepositoryProvider).watchGroups(archived: true);
});

final pasanakuGroupProvider =
    StreamProvider.autoDispose.family<PasanakuGroup?, int>((ref, id) {
  return ref.watch(pasanakuRepositoryProvider).watchGroup(id);
});

final pasanakuRoundsProvider =
    StreamProvider.autoDispose.family<List<PasanakuRound>, int>((ref, id) {
  return ref.watch(pasanakuRepositoryProvider).watchRounds(id);
});
