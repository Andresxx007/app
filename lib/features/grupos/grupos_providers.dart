import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'group_invite_store.dart';
import 'share_group_repository.dart';

final groupInviteStoreProvider = Provider<GroupInviteStore>(
  (ref) => GroupInviteStore(),
);

final shareGroupRepositoryProvider = Provider<ShareGroupRepository>((ref) {
  return ShareGroupRepository(ref.watch(databaseProvider));
});

final shareGroupsProvider = StreamProvider.autoDispose((ref) {
  return ref.watch(shareGroupRepositoryProvider).watchGroups();
});
