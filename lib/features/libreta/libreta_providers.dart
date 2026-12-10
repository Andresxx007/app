import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'libreta_repository.dart';

final libretaRepositoryProvider = Provider<LibretaRepository>((ref) {
  return LibretaRepository(ref.watch(databaseProvider));
});

final shoppingListsProvider = StreamProvider.autoDispose((ref) {
  return ref.watch(libretaRepositoryProvider).watchLists();
});

final openTabsProvider = StreamProvider.autoDispose((ref) {
  return ref.watch(libretaRepositoryProvider).watchTabs();
});

final listItemsProvider =
    StreamProvider.autoDispose.family((ref, int listId) {
  return ref.watch(libretaRepositoryProvider).watchItems(listId);
});

final tabEntriesProvider =
    StreamProvider.autoDispose.family((ref, int tabId) {
  return ref.watch(libretaRepositoryProvider).watchEntries(tabId);
});

final tabBalanceProvider =
    FutureProvider.autoDispose.family<int, int>((ref, tabId) {
  return ref.watch(libretaRepositoryProvider).tabBalanceCents(tabId);
});

final fiadoPendingProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) {
  return ref.watch(libretaRepositoryProvider).pendingByCurrency();
});

final tabsClosingSoonProvider =
    FutureProvider.autoDispose<List<TabClosingInfo>>((ref) {
  return ref.watch(libretaRepositoryProvider).tabsClosingSoon();
});
