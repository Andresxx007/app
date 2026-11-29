import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import 'data/search_repository.dart';
import 'search_providers.dart';
import '../../shared/friendly_error.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.scope});

  /// agenda | notas | prestamos | finanzas | inversiones | null
  final String? scope;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(searchQueryProvider.notifier).setQuery('');
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      ref.read(searchQueryProvider.notifier).setQuery(value);
      setState(() {});
    });
  }

  String get _hint {
    return switch (widget.scope) {
      'agenda' => 'Buscar eventos y tareas…',
      'notas' => 'Buscar en notas…',
      'prestamos' => 'Buscar préstamos…',
      'finanzas' => 'Buscar cuentas y movimientos…',
      'inversiones' => 'Buscar inversiones…',
      _ => 'Buscar en Bitácora…',
    };
  }

  String get _scopeTitle {
    return switch (widget.scope) {
      'agenda' => 'Solo agenda',
      'notas' => 'Solo notas',
      'prestamos' => 'Solo préstamos',
      'finanzas' => 'Solo finanzas',
      'inversiones' => 'Solo inversiones',
      _ => 'Toda la app',
    };
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(scopedSearchProvider(widget.scope));
    final query = ref.watch(searchQueryProvider);
    final tokens = context.tokens;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: _hint,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
          onChanged: _onChanged,
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Limpiar',
              onPressed: () {
                _controller.clear();
                ref.read(searchQueryProvider.notifier).setQuery('');
                setState(() {});
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: query.trim().length < 2
          ? _Hint(scopeLabel: _scopeTitle)
          : results.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(loadErrorText)),
              data: (list) {
                if (list.isEmpty) {
                  return Center(
                    child: Text(
                      'Sin resultados para “$query”',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
                  itemCount: list.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final hit = list[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            _color(hit.kind, tokens).withValues(alpha: 0.15),
                        child: Icon(
                          _icon(hit.kind),
                          color: _color(hit.kind, tokens),
                          size: 20,
                        ),
                      ),
                      title: Text(
                        hit.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(hit.subtitle),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(hit.route),
                    ).animate().fadeIn(delay: (20 * i).ms);
                  },
                );
              },
            ),
    );
  }

  IconData _icon(SearchKind kind) => switch (kind) {
        SearchKind.note => Icons.sticky_note_2_outlined,
        SearchKind.transaction => Icons.receipt_long_outlined,
        SearchKind.event => Icons.event_outlined,
        SearchKind.loan => Icons.handshake_outlined,
        SearchKind.account => Icons.account_balance_wallet_outlined,
        SearchKind.investment => Icons.show_chart_rounded,
      };

  Color _color(SearchKind kind, AppTokens tokens) => switch (kind) {
        SearchKind.note => tokens.accent,
        SearchKind.transaction => tokens.accent,
        SearchKind.event => tokens.warning,
        SearchKind.loan => tokens.income,
        SearchKind.account => tokens.accent,
        SearchKind.investment => tokens.accent,
      };
}

class _Hint extends StatelessWidget {
  const _Hint({required this.scopeLabel});
  final String scopeLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          Icon(
            Icons.search_rounded,
            size: 56,
            color: context.tokens.accent,
          ),
          const SizedBox(height: 16),
          Text(
            scopeLabel,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Escribe al menos 2 letras. Solo se busca en esta sección.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
