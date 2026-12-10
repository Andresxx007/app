import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/money/money.dart';
import '../movement_filters.dart';

/// Lo que el usuario eligió en «Movimientos»: se traduce a SQL para que el
/// teléfono nunca cargue el historial completo (1.10 B2).
class MovementQuery {
  const MovementQuery({
    this.spaceId,
    this.categoryId,
    this.text = '',
    this.kindFilter,
    this.accountId,
    this.from,
    this.to,
  });

  final int? spaceId;
  final int? categoryId;
  final String text;

  /// null = todos; `transfer` y `loan` agrupan entrada y salida.
  final String? kindFilter;
  final int? accountId;
  final DateTime? from;
  final DateTime? to;

  @override
  bool operator ==(Object other) =>
      other is MovementQuery &&
      other.spaceId == spaceId &&
      other.categoryId == categoryId &&
      other.text == text &&
      other.kindFilter == kindFilter &&
      other.accountId == accountId &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(
        spaceId,
        categoryId,
        text,
        kindFilter,
        accountId,
        from,
        to,
      );
}

class MovementPage {
  const MovementPage({required this.rows, required this.hasMore});

  final List<Transaction> rows;
  final bool hasMore;
}

/// Totales del filtro actual, por moneda, calculados con una sola consulta
/// agregada (no se suman filas en Dart).
class MovementTotals {
  const MovementTotals({required this.count, required this.byCurrency});

  final int count;
  final Map<String, ({int income, int expense})> byCurrency;
}

const _allKinds = [
  'income',
  'expense',
  'transfer_in',
  'transfer_out',
  'loan_in',
  'loan_out',
  'invest_in',
  'invest_out',
];

/// Parte entera del monto (en unidades), sin signo.
const _whole = '(abs(t.amount) / 100)';

/// «1.234,56» armado en SQL (punto de miles, coma decimal), igual que
/// `Money.format` sin el símbolo de moneda.
const _formattedSql = '''
(CASE
   WHEN $_whole < 1000 THEN CAST($_whole AS TEXT)
   WHEN $_whole < 1000000 THEN CAST($_whole / 1000 AS TEXT) || '.' || printf('%03d', $_whole % 1000)
   WHEN $_whole < 1000000000 THEN CAST($_whole / 1000000 AS TEXT) || '.' || printf('%03d', ($_whole / 1000) % 1000) || '.' || printf('%03d', $_whole % 1000)
   ELSE CAST($_whole AS TEXT)
 END) || ',' || printf('%02d', abs(t.amount) % 100)''';

/// lower() de SQLite más las letras acentuadas del español.
const _lowerNote = '''
replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(lower(t.note), 'Á', 'á'), 'É', 'é'), 'Í', 'í'), 'Ó', 'ó'), 'Ú', 'ú'), 'Ü', 'ü'), 'Ñ', 'ñ'), 'À', 'à'), 'Â', 'â'), 'Ã', 'ã'), 'Ç', 'ç'), 'Õ', 'õ')''';

class _Where {
  final sql = StringBuffer();
  final vars = <Variable>[];

  void and(String clause, [List<Variable> v = const []]) {
    if (sql.isNotEmpty) sql.write(' AND ');
    sql.write(clause);
    vars.addAll(v);
  }

  String get text => sql.isEmpty ? '1' : sql.toString();
}

/// Búsqueda de movimientos en la base: filtros, texto, páginas y totales.
/// Las reglas de texto son las mismas de `movementMatches` (nombre, tipo,
/// monto); una prueba compara ambas.
class MovementSearch {
  MovementSearch(this._db);

  final AppDatabase _db;

  _Where _where(MovementQuery q) {
    final w = _Where();
    if (q.spaceId != null) {
      w.and('t.space_id = ?', [Variable<int>(q.spaceId!)]);
    }
    if (q.categoryId != null) {
      w.and('t.category_id = ?', [Variable<int>(q.categoryId!)]);
    }
    if (q.accountId != null) {
      w.and('t.account_id = ?', [Variable<int>(q.accountId!)]);
    }
    final kind = q.kindFilter;
    if (kind != null) {
      if (kind == 'transfer') {
        w.and("t.kind IN ('transfer_in', 'transfer_out')");
      } else if (kind == 'loan') {
        w.and("t.kind IN ('loan_in', 'loan_out')");
      } else {
        w.and('t.kind = ?', [Variable<String>(kind)]);
      }
    }
    if (q.from != null) {
      final f = q.from!;
      w.and('t.date >= ?', [
        Variable<DateTime>(DateTime(f.year, f.month, f.day)),
      ]);
    }
    if (q.to != null) {
      final d = q.to!;
      // Hasta el final del día elegido: antes del día siguiente.
      w.and('t.date < ?', [
        Variable<DateTime>(DateTime(d.year, d.month, d.day + 1)),
      ]);
    }
    _addText(w, q.text);
    return w;
  }

  void _addText(_Where w, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return;
    final parts = <String>[];
    final vars = <Variable>[];

    // Nombre. `lower()` de SQLite solo conoce ASCII: las mayúsculas con tilde
    // y la «Ñ» se bajan a mano para que «ñandú» encuentre «Ñandú».
    parts.add('instr($_lowerNote, ?) > 0');
    vars.add(Variable<String>(q));

    // Tipo («gasto», «transferencia»…).
    final kinds = [
      for (final k in _allKinds)
        if (movementKindLabel(k).toLowerCase().contains(q)) k,
    ];
    if (kinds.isNotEmpty) {
      parts.add('t.kind IN (${List.filled(kinds.length, '?').join(', ')})');
      vars.addAll(kinds.map(Variable<String>.new));
    }

    // Monto.
    final a = query
        .trim()
        .toLowerCase()
        .replaceAll('bs', '')
        .replaceAll('usd', '')
        .replaceAll('\$', '')
        .replaceAll(' ', '');
    if (a.isNotEmpty) {
      try {
        final cents = Money.parse(query);
        parts.add('t.amount = ?');
        vars.add(Variable<int>(cents));
      } catch (_) {}
      parts.add('substr($_formattedSql, 1, ?) = ?');
      vars.addAll([Variable<int>(a.length), Variable<String>(a)]);
      if (!a.contains(',') && !a.contains('.')) {
        final digits = a.replaceAll(RegExp(r'[^0-9]'), '');
        if (digits.isNotEmpty) {
          parts.add('substr(CAST($_whole AS TEXT), 1, ?) = ?');
          vars.addAll([Variable<int>(digits.length), Variable<String>(digits)]);
        }
      }
    }
    w.and('(${parts.join(' OR ')})', vars);
  }

  /// Las [limit] más recientes que cumplen el filtro (y si hay más).
  Future<MovementPage> page(MovementQuery q, {required int limit}) async {
    final rows = await _rows(q, limit: limit + 1);
    return MovementPage(
      rows: rows.length > limit ? rows.sublist(0, limit) : rows,
      hasMore: rows.length > limit,
    );
  }

  /// Todo lo que cumple el filtro (para exportar a CSV).
  Future<List<Transaction>> all(MovementQuery q) => _rows(q);

  Future<List<Transaction>> _rows(MovementQuery q, {int? limit}) async {
    final w = _where(q);
    final rows = await _db
        .customSelect(
          'SELECT t.* FROM transactions t WHERE ${w.text} '
          'ORDER BY t.date DESC, t.id DESC'
          '${limit == null ? '' : ' LIMIT $limit'}',
          variables: w.vars,
          readsFrom: {_db.transactions},
        )
        .get();
    return [for (final r in rows) _db.transactions.map(r.data)];
  }

  Future<MovementTotals> totals(MovementQuery q) async {
    final w = _where(q);
    final rows = await _db
        .customSelect(
          'SELECT a.currency AS cur, COUNT(*) AS n, '
          "COALESCE(SUM(CASE WHEN t.kind = 'income' THEN t.amount END), 0) AS inc, "
          "COALESCE(SUM(CASE WHEN t.kind IN ('expense','tab_charge') THEN t.amount END), 0) AS exp "
          'FROM transactions t JOIN accounts a ON a.id = t.account_id '
          'WHERE ${w.text} GROUP BY a.currency',
          variables: w.vars,
          readsFrom: {_db.transactions, _db.accounts},
        )
        .get();
    var count = 0;
    final byCur = <String, ({int income, int expense})>{};
    for (final r in rows) {
      count += r.read<int>('n');
      byCur[r.read<String>('cur')] = (
        income: r.read<int>('inc'),
        expense: r.read<int>('exp'),
      );
    }
    return MovementTotals(count: count, byCurrency: byCur);
  }
}
