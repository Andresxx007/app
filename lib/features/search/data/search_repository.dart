import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/money/money.dart';

enum SearchKind { note, transaction, event, loan, account, investment }

class SearchHit {
  const SearchHit({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.route,
  });

  final SearchKind kind;
  final String title;
  final String subtitle;
  final String route;
}

class SearchRepository {
  SearchRepository(this._db);

  final AppDatabase _db;

  /// [scope]: agenda | notas | prestamos | finanzas | inversiones | null=todo
  Future<List<SearchHit>> search(String raw, {String? scope}) async {
    final q = raw.trim().toLowerCase();
    if (q.length < 2) return [];

    final hits = <SearchHit>[];
    final s = scope?.toLowerCase();

    bool want(String key) => s == null || s.isEmpty || s == key ||
        (s == 'finanzas' &&
            (key == 'cuentas' || key == 'movimientos' || key == 'inversiones'));

    if (want('notas')) {
      final notes = await _db.select(_db.notes).get();
      for (final n in notes) {
        if (n.body.toLowerCase().contains(q)) {
          hits.add(
            SearchHit(
              kind: SearchKind.note,
              title: n.body.length > 60 ? '${n.body.substring(0, 60)}…' : n.body,
              subtitle: 'Nota',
              route: '/notas/dictar?id=${n.id}',
            ),
          );
        }
      }
    }

    final accounts = await (_db.select(_db.accounts)
          ..where((a) => a.archived.equals(false)))
        .get();
    final byAcc = {for (final a in accounts) a.id: a};

    if (want('cuentas') || want('finanzas')) {
      for (final a in accounts) {
        final hay =
            '${a.name} ${a.bankCode ?? ''} ${a.lastFour ?? ''}'.toLowerCase();
        if (hay.contains(q)) {
          hits.add(
            SearchHit(
              kind: SearchKind.account,
              title: a.name,
              subtitle: 'Cuenta · ${a.currency}',
              route: '/cuentas/${a.id}',
            ),
          );
        }
      }
    }

    if (want('movimientos') || want('finanzas')) {
      final txs = await (_db.select(_db.transactions)
            ..orderBy([(t) => OrderingTerm.desc(t.date)])
            ..limit(400))
          .get();
      var txCount = 0;
      for (final t in txs) {
        final note = t.note ?? '';
        final label = _txLabel(t.kind);
        final hay = '$note $label'.toLowerCase();
        if (!hay.contains(q) && !note.toLowerCase().contains(q)) continue;
        final acc = byAcc[t.accountId];
        hits.add(
          SearchHit(
            kind: SearchKind.transaction,
            title: note.isNotEmpty ? note : label,
            subtitle:
                '${acc?.name ?? 'Cuenta'} · ${Money.format(t.amount, acc?.currency ?? 'BOB')}',
            route: '/movimientos',
          ),
        );
        txCount++;
        if (txCount >= 25) break;
      }
    }

    if (want('agenda')) {
      final events = await _db.select(_db.events).get();
      for (final e in events) {
        final hay = '${e.title} ${e.notes ?? ''}'.toLowerCase();
        if (hay.contains(q)) {
          hits.add(
            SearchHit(
              kind: SearchKind.event,
              title: e.title,
              subtitle: e.type == 'task' ? 'Tarea' : 'Evento',
              route: '/agenda/${e.id}',
            ),
          );
        }
      }
    }

    if (want('prestamos')) {
      final loans = await _db.select(_db.loans).get();
      for (final l in loans) {
        final hay = '${l.person} ${l.note ?? ''}'.toLowerCase();
        if (hay.contains(q)) {
          hits.add(
            SearchHit(
              kind: SearchKind.loan,
              title: l.person,
              subtitle: l.direction == 'lent' ? 'Me deben' : 'Yo debo',
              route: '/prestamos/${l.id}',
            ),
          );
        }
      }
    }

    if (want('inversiones') || want('finanzas')) {
      final invs = await _db.select(_db.investments).get();
      for (final i in invs) {
        final hay = '${i.name} ${i.symbol ?? ''} ${i.kind}'.toLowerCase();
        if (hay.contains(q)) {
          hits.add(
            SearchHit(
              kind: SearchKind.investment,
              title: i.name,
              subtitle: switch (i.kind) {
                'crypto' => 'Cripto',
                'yield' => 'Con interés',
                _ => 'Manual',
              },
              route: '/inversiones/${i.id}',
            ),
          );
        }
      }
    }

    return hits;
  }

  String _txLabel(String kind) => switch (kind) {
        'income' => 'Ingreso',
        'expense' => 'Gasto',
        'transfer_in' => 'Transferencia entrante',
        'transfer_out' => 'Transferencia saliente',
        'loan_in' => 'Préstamo entrante',
        'loan_out' => 'Préstamo saliente',
        'invest_in' => 'Venta inversión',
        'invest_out' => 'Inversión',
        'tab_charge' => 'Fiado',
        'tab_pay' => 'Pago de fiado',
        _ => kind,
      };
}
