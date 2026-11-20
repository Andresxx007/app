import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import 'data/search_repository.dart';

final searchRepositoryProvider = Provider<SearchRepository>((ref) {
  return SearchRepository(ref.watch(databaseProvider));
});

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) => state = value;
}

/// Resultados filtrados por sección (`agenda`, `notas`, `prestamos`, `finanzas`…).
final scopedSearchProvider =
    FutureProvider.family<List<SearchHit>, String?>((ref, scope) async {
  final q = ref.watch(searchQueryProvider);
  if (q.trim().length < 2) return [];
  return ref.watch(searchRepositoryProvider).search(q, scope: scope);
});
