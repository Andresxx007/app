import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Acciones del bloque «Acciones rápidas» en Resumen.
enum QuickActionId {
  expense('Gasto', Icons.south_west_rounded),
  income('Ingreso', Icons.north_east_rounded),
  transfer('Transferir', Icons.swap_horiz_rounded),
  accounts('Cuentas', Icons.credit_card_rounded),
  miPlata('Mi plata', Icons.account_balance_wallet_rounded),
  invest('Invertir', Icons.show_chart_rounded),
  pasanaku('Pasanaku', Icons.groups_outlined),
  libreta('Libreta', Icons.menu_book_rounded),
  garaje('Garaje', Icons.local_gas_station_rounded);

  const QuickActionId(this.label, this.icon);
  final String label;
  final IconData icon;

  /// Gasto e ingreso siempre quedan a la vista.
  bool get lockedOn => this == expense || this == income;
}

/// Conjunto de acciones visibles. Por defecto: todas.
class QuickActionsNotifier extends Notifier<Set<QuickActionId>> {
  static const _k = 'app_quick_actions_v1';

  static final Set<QuickActionId> defaults =
      Set<QuickActionId>.unmodifiable(QuickActionId.values.toSet());

  @override
  Set<QuickActionId> build() {
    Future.microtask(_hydrate);
    return {...defaults};
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(_k);
      if (raw == null || raw.isEmpty) return;
      final parsed = <QuickActionId>{
        for (final name in raw)
          ...QuickActionId.values.where((e) => e.name == name),
      };
      // Siempre incluir las bloqueadas.
      parsed.add(QuickActionId.expense);
      parsed.add(QuickActionId.income);
      if (parsed.isNotEmpty) state = parsed;
    } catch (_) {
      // Sin prefs (pruebas): quedan todas.
    }
  }

  Future<void> _persist(Set<QuickActionId> next) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _k,
        [for (final id in QuickActionId.values) if (next.contains(id)) id.name],
      );
    } catch (_) {}
  }

  Future<void> setEnabled(QuickActionId id, bool enabled) async {
    if (id.lockedOn && !enabled) return;
    final next = {...state};
    if (enabled) {
      next.add(id);
    } else {
      next.remove(id);
    }
    state = next;
    await _persist(next);
  }

  Future<void> reset() async {
    state = {...defaults};
    await _persist(state);
  }

  bool isEnabled(QuickActionId id) => state.contains(id);
}

final quickActionsProvider =
    NotifierProvider<QuickActionsNotifier, Set<QuickActionId>>(
  QuickActionsNotifier.new,
);
