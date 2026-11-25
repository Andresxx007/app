import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/money/recurrence.dart';
import 'finance_repository.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

RecurrenceFrequency recurringFrequency(RecurringRule r) =>
    RecurrenceFrequency.values.firstWhere(
      (f) => f.name == r.frequency,
      orElse: () => RecurrenceFrequency.monthly,
    );

/// Fecha con la que se guarda el movimiento al responder. Si el día elegido es
/// hoy, se usa la hora actual; si es otro día, el mediodía local de ese día
/// (así no cambia de día por zona horaria).
DateTime recurringMovementDate(DateTime day, DateTime now) {
  final d = _day(day);
  if (d == _day(now)) return now;
  return DateTime(d.year, d.month, d.day, 12);
}

/// ¿Hay que responder por esta regla? Vence hoy o ya venció y sigue activa.
bool recurringIsPending(RecurringRule r, DateTime today) =>
    r.active && !_day(r.nextDue.toLocal()).isAfter(_day(today));

/// ¿Vence mañana? (para «Hoy» y los avisos).
bool recurringDueTomorrow(RecurringRule r, DateTime today) {
  if (!r.active) return false;
  final tomorrow = DateTime(today.year, today.month, today.day + 1);
  return _day(r.nextDue.toLocal()) == tomorrow;
}

/// Siguiente vencimiento tras responder (registrar u omitir). Si pasa de la
/// fecha final, la regla se desactiva.
({DateTime nextDue, bool active}) recurringAdvance(RecurringRule r) {
  final next = Recurrence.next(
    recurringFrequency(r),
    r.nextDue.toLocal(),
    dayOfMonth: r.dayOfMonth,
  );
  final end = r.endDate;
  final still = end == null || !next.isAfter(_day(end.toLocal()));
  return (nextDue: next, active: still);
}

/// Vencimientos que faltan en el mes de [today] (para «Hoy puedes gastar»).
/// Los atrasados de meses anteriores cuentan como uno solo: la deuda existe,
/// pero una regla abandonada no debe dejar el cupo en cero para siempre.
List<DateTime> recurringDatesLeftInMonth(RecurringRule r, DateTime today) {
  if (!r.active) return const [];
  final monthStart = DateTime(today.year, today.month);
  final monthEnd = DateTime(today.year, today.month + 1);
  final freq = recurringFrequency(r);
  final end = r.endDate == null ? null : _day(r.endDate!.toLocal());
  final out = <DateTime>[];
  var overdueCounted = false;
  var d = _day(r.nextDue.toLocal());
  for (var i = 0; i < 400 && d.isBefore(monthEnd); i++) {
    if (end != null && d.isAfter(end)) break;
    if (d.isBefore(monthStart)) {
      if (!overdueCounted) {
        out.add(d);
        overdueCounted = true;
      }
    } else {
      out.add(d);
    }
    d = Recurrence.next(freq, d, dayOfMonth: r.dayOfMonth);
  }
  return out;
}

class RecurringRepository {
  RecurringRepository(this._db, this._finance);

  final AppDatabase _db;
  final FinanceRepository _finance;

  Stream<List<RecurringRule>> watchAll() {
    return (_db.select(_db.recurringRules)
          ..orderBy([
            (r) => OrderingTerm.desc(r.active),
            (r) => OrderingTerm.asc(r.nextDue),
          ]))
        .watch();
  }

  Future<List<RecurringRule>> all() => (_db.select(_db.recurringRules)
        ..orderBy([(r) => OrderingTerm.asc(r.nextDue)]))
      .get();

  Future<RecurringRule?> get(int id) => (_db.select(_db.recurringRules)
        ..where((r) => r.id.equals(id)))
      .getSingleOrNull();

  /// Primer vencimiento: hoy o el próximo día que corresponda.
  static DateTime firstDue({
    required RecurrenceFrequency frequency,
    required DateTime today,
    int? dayOfMonth,
    int? weekday,
  }) =>
      Recurrence.firstOnOrAfter(
        frequency,
        today,
        dayOfMonth: dayOfMonth,
        weekday: weekday,
      );

  void _validate(String title, int amount, String kind) {
    if (title.trim().isEmpty) throw ArgumentError('Falta el nombre');
    if (amount <= 0) throw ArgumentError('El monto debe ser mayor a cero');
    if (kind != 'expense' && kind != 'income') {
      throw ArgumentError('Tipo inválido');
    }
  }

  Future<int> create({
    required String title,
    required String kind,
    required int accountId,
    int? categoryId,
    required int amount,
    required RecurrenceFrequency frequency,
    int? dayOfMonth,
    int? weekday,
    required DateTime today,
    DateTime? endDate,
    bool remind = true,
    int? spaceId,
  }) {
    _validate(title, amount, kind);
    final due = firstDue(
      frequency: frequency,
      today: today,
      dayOfMonth: dayOfMonth,
      weekday: weekday,
    );
    return _db.into(_db.recurringRules).insert(
          RecurringRulesCompanion.insert(
            title: title.trim(),
            kind: kind,
            accountId: accountId,
            categoryId: Value(categoryId),
            amount: amount,
            frequency: frequency.name,
            dayOfMonth: Value(dayOfMonth),
            weekday: Value(weekday),
            nextDue: due,
            endDate: Value(endDate == null ? null : _day(endDate)),
            remind: Value(remind),
            spaceId: Value(spaceId ?? AppDatabase.personalSpaceId),
          ),
        );
  }

  /// Edita una regla. Si cambia la frecuencia o el día, el próximo vencimiento
  /// se recalcula desde [today]; si solo cambia el monto o el nombre, se queda.
  Future<void> update(
    int id, {
    required String title,
    required String kind,
    required int accountId,
    int? categoryId,
    required int amount,
    required RecurrenceFrequency frequency,
    int? dayOfMonth,
    int? weekday,
    required DateTime today,
    DateTime? endDate,
    required bool remind,
    int? spaceId,
  }) async {
    _validate(title, amount, kind);
    final current = await get(id);
    if (current == null) return;
    final scheduleChanged = current.frequency != frequency.name ||
        current.dayOfMonth != dayOfMonth ||
        current.weekday != weekday;
    final due = scheduleChanged
        ? firstDue(
            frequency: frequency,
            today: today,
            dayOfMonth: dayOfMonth,
            weekday: weekday,
          )
        : current.nextDue;
    final end = endDate == null ? null : _day(endDate);
    // Pausar o reanudar es una acción aparte: editar no cambia ese estado,
    // salvo que la nueva fecha final deje el próximo vencimiento fuera.
    final active = (end != null && due.isAfter(end)) ? false : current.active;
    await (_db.update(_db.recurringRules)..where((r) => r.id.equals(id))).write(
      RecurringRulesCompanion(
        title: Value(title.trim()),
        kind: Value(kind),
        accountId: Value(accountId),
        categoryId: Value(categoryId),
        amount: Value(amount),
        frequency: Value(frequency.name),
        dayOfMonth: Value(dayOfMonth),
        weekday: Value(weekday),
        nextDue: Value(due),
        endDate: Value(end),
        remind: Value(remind),
        active: Value(active),
        spaceId: spaceId == null ? const Value.absent() : Value(spaceId),
      ),
    );
  }

  /// Pausa o reanuda. Al reanudar, una fecha final ya vencida se quita para
  /// que la regla no se apague sola en el siguiente vencimiento.
  Future<void> setActive(int id, bool active) async {
    final r = await get(id);
    if (r == null) return;
    final clearEnd = active &&
        r.endDate != null &&
        _day(r.endDate!.toLocal()).isBefore(_day(r.nextDue.toLocal()));
    await (_db.update(_db.recurringRules)..where((x) => x.id.equals(id))).write(
      RecurringRulesCompanion(
        active: Value(active),
        endDate: clearEnd ? const Value(null) : const Value.absent(),
      ),
    );
  }

  /// Termina la regla: no vuelve a vencer y queda en el historial.
  Future<void> end(int id, DateTime today) =>
      (_db.update(_db.recurringRules)..where((r) => r.id.equals(id))).write(
        RecurringRulesCompanion(
          active: const Value(false),
          endDate: Value(_day(today)),
        ),
      );

  Future<void> delete(int id) =>
      (_db.delete(_db.recurringRules)..where((r) => r.id.equals(id))).go();

  /// «Sí, registrar»: crea el movimiento y pasa al siguiente vencimiento.
  /// Devuelve el id del movimiento, o nulo si la regla ya no estaba pendiente
  /// (por ejemplo, un doble toque). Con [amountOverride] usa otro monto solo
  /// esta vez; con [updateRuleAmount] lo deja como nuevo monto de la regla.
  /// [date] es la fecha del movimiento (por defecto, ahora): sirve para pagos
  /// hechos antes de abrir la app. El vencimiento de la regla no depende de ella.
  Future<int?> register(
    int id, {
    int? amountOverride,
    bool updateRuleAmount = false,
    DateTime? date,
    required DateTime now,
  }) {
    if (amountOverride != null && amountOverride <= 0) {
      throw ArgumentError('El monto debe ser mayor a cero');
    }
    return _db.transaction(() async {
      final r = await get(id);
      if (r == null || !recurringIsPending(r, now)) return null;
      final amount = amountOverride ?? r.amount;
      final txId = await _finance.addTransaction(
        accountId: r.accountId,
        kind: r.kind,
        amount: amount,
        date: date ?? now,
        categoryId: r.categoryId,
        note: r.title,
        spaceId: r.spaceId,
      );
      final adv = recurringAdvance(r);
      await (_db.update(_db.recurringRules)..where((x) => x.id.equals(id)))
          .write(
        RecurringRulesCompanion(
          nextDue: Value(adv.nextDue),
          active: Value(adv.active),
          amount: updateRuleAmount ? Value(amount) : const Value.absent(),
        ),
      );
      return txId;
    });
  }

  /// «Omitir este mes»: pasa al siguiente vencimiento sin crear movimiento.
  Future<bool> skip(int id, {required DateTime now}) {
    return _db.transaction(() async {
      final r = await get(id);
      if (r == null || !recurringIsPending(r, now)) return false;
      final adv = recurringAdvance(r);
      await (_db.update(_db.recurringRules)..where((x) => x.id.equals(id)))
          .write(
        RecurringRulesCompanion(
          nextDue: Value(adv.nextDue),
          active: Value(adv.active),
        ),
      );
      return true;
    });
  }
}
