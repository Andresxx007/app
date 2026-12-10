import '../money/money.dart';

/// Avisos de dinero (1.5b): qué avisar, cuándo y con qué texto. Todo es
/// lógica pura con un reloj recibido de afuera, para probarla sin teléfono.

/// Hora de los avisos programados de dinero (los de presupuesto son al
/// momento de guardar el gasto y el cierre del día tiene su propia hora).
const moneyReminderHour = 9;

/// Máximo de notificaciones de dinero por día, contando todas.
const moneyDailyCap = 3;

/// Días hacia adelante que se programan.
const moneyPlanDays = 14;

/// El cambio viejo se avisa como mucho una vez cada estos días.
const moneyFxEveryDays = 3;

/// De más a menos importante. El orden del enum es la prioridad.
enum MoneyPriority {
  dueToday,
  dueTomorrow,
  budget,
  expectedIncome,
  staleFx,
  closeDay,
}

class MoneyReminder {
  const MoneyReminder({
    required this.key,
    required this.fireAt,
    required this.title,
    required this.priority,
    this.body,
    this.payload = moneyPayload,
  });

  /// Clave única y estable, p. ej. `loan:12:due-1d`.
  final String key;
  final DateTime fireAt;
  final String title;
  final String? body;
  final MoneyPriority priority;
  final String payload;

  @override
  String toString() => '$key @ $fireAt: $title';
}

/// Al tocar un aviso de dinero se abre «Hoy».
const moneyPayload = 'money';

/// Al tocar el aviso de cierre se abre la pantalla de cierre del día.
const closeDayPayload = 'close-day';

class MoneyLoanInfo {
  const MoneyLoanInfo({
    required this.id,
    required this.person,
    required this.lent,
    required this.dueDay,
    required this.remainingCents,
    required this.currency,
  });

  final int id;
  final String person;

  /// `true`: yo presté (me deben). `false`: me prestaron (yo debo).
  final bool lent;
  final DateTime dueDay;
  final int remainingCents;
  final String currency;
}

class MoneyRuleInfo {
  const MoneyRuleInfo({
    required this.id,
    required this.title,
    required this.income,
    required this.nextDueDay,
    required this.cents,
    required this.currency,
    this.remind = true,
    this.active = true,
  });

  final int id;
  final String title;
  final bool income;
  final DateTime nextDueDay;
  final int cents;
  final String currency;

  /// Interruptor «Avisarme» del formulario.
  final bool remind;
  final bool active;
}

/// Una ronda de pasanaku con algo pendiente (cuota por pagar o cobro mío).
class MoneyPasanakuRound {
  const MoneyPasanakuRound({
    required this.groupId,
    required this.groupName,
    required this.round,
    required this.day,
    required this.quotaCents,
    required this.currency,
    required this.quotaPending,
    this.collectCents,
  });

  final int groupId;
  final String groupName;
  final int round;
  final DateTime day;
  final int quotaCents;
  final String currency;

  /// Falta pagar mi cuota de esta ronda.
  final bool quotaPending;

  /// Si es mi turno y no cobré: cuánto cobro. Nulo = no cobro en esta ronda.
  final int? collectCents;
}

class MoneyCloseDay {
  const MoneyCloseDay({
    required this.hour,
    required this.minute,
    required this.movementsToday,
  });

  final int hour;
  final int minute;
  final int movementsToday;
}

/// Fiado con saldo cuyo día de cierre cae en la ventana de avisos.
class MoneyTabClosing {
  const MoneyTabClosing({
    required this.id,
    required this.name,
    required this.closingDay,
    required this.balanceCents,
    required this.currency,
  });

  final int id;
  final String name;
  final DateTime closingDay;
  final int balanceCents;
  final String currency;
}

/// Documento del auto con vencimiento (1.13).
class MoneyVehicleDoc {
  const MoneyVehicleDoc({
    required this.id,
    required this.label,
    required this.vehicleName,
    required this.dueDay,
    required this.remindDays,
  });

  final int id;
  final String label;
  final String vehicleName;
  final DateTime dueDay;
  final List<int> remindDays;
}

/// Servicio del plan de mantenimiento próximo (1.13).
class MoneyServiceDue {
  const MoneyServiceDue({
    required this.taskId,
    required this.taskName,
    required this.vehicleName,
    required this.fireDay,
    this.kmLeft,
  });

  final int taskId;
  final String taskName;
  final String vehicleName;
  final DateTime fireDay;
  final int? kmLeft;
}

/// Plazo fijo (DPF) por vencer.
class MoneyTermDeposit {
  const MoneyTermDeposit({
    required this.id,
    required this.name,
    required this.matureDay,
    required this.payoutCents,
    required this.currency,
  });

  final int id;
  final String name;
  final DateTime matureDay;
  final int payoutCents;
  final String currency;
}

class MoneyPlanInput {
  const MoneyPlanInput({
    this.loans = const [],
    this.rules = const [],
    this.pasanaku = const [],
    this.tabs = const [],
    this.vehicleDocs = const [],
    this.services = const [],
    this.termDeposits = const [],
    this.fxFireAt,
    this.closeDay,
  });

  final List<MoneyLoanInfo> loans;
  final List<MoneyRuleInfo> rules;
  final List<MoneyPasanakuRound> pasanaku;
  final List<MoneyTabClosing> tabs;
  final List<MoneyVehicleDoc> vehicleDocs;
  final List<MoneyServiceDue> services;
  final List<MoneyTermDeposit> termDeposits;

  /// Cuándo avisar del cambio viejo (ver [nextFxNoticeAt]); nulo = no avisar.
  final DateTime? fxFireAt;

  /// Cierre del día activado; nulo = apagado.
  final MoneyCloseDay? closeDay;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Monto con el formato de la app (500,00 Bs), sin espacios de más.
String moneyText(int cents, String currency) =>
    Money.format(cents, currency).replaceAll('\u00a0', ' ').trim();

String _name(String s) {
  final t = s.trim();
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

DateTime _at(DateTime day, int hour, [int minute = 0]) =>
    DateTime(day.year, day.month, day.day, hour, minute);

/// Todos los avisos posibles en los próximos [moneyPlanDays] días, sin tope.
/// Nunca devuelve uno en el pasado: si la hora de hoy ya pasó, ese aviso no
/// sale (lo pendiente sigue a la vista en «Hoy»).
List<MoneyReminder> moneyCandidates(MoneyPlanInput input, DateTime now) {
  final today = _day(now);
  final horizon = DateTime(today.year, today.month, today.day + moneyPlanDays);
  final out = <MoneyReminder>[];

  void add(MoneyReminder r) {
    if (!r.fireAt.isAfter(now)) return;
    if (!r.fireAt.isBefore(horizon)) return;
    out.add(r);
  }

  for (final l in input.loans) {
    if (l.remainingCents <= 0) continue;
    final due = _day(l.dueDay);
    final dayBefore = DateTime(due.year, due.month, due.day - 1);
    final amount = moneyText(l.remainingCents, l.currency);
    final name = _name(l.person);
    if (l.lent) {
      add(MoneyReminder(
        key: 'loan:${l.id}:due-1d',
        fireAt: _at(dayBefore, moneyReminderHour),
        title: '$name te debe $amount y vence mañana',
        priority: MoneyPriority.dueTomorrow,
      ));
      add(MoneyReminder(
        key: 'loan:${l.id}:due-0d',
        fireAt: _at(due, moneyReminderHour),
        title: '$name te debe $amount y vence hoy',
        priority: MoneyPriority.dueToday,
      ));
    } else {
      add(MoneyReminder(
        key: 'loan:${l.id}:due-1d',
        fireAt: _at(dayBefore, moneyReminderHour),
        title: 'Vence mañana: préstamo con $name, $amount',
        priority: MoneyPriority.dueTomorrow,
      ));
    }
  }

  for (final r in input.rules) {
    if (!r.active || !r.remind || r.cents <= 0) continue;
    final due = _day(r.nextDueDay);
    final dayBefore = DateTime(due.year, due.month, due.day - 1);
    final amount = moneyText(r.cents, r.currency);
    add(MoneyReminder(
      key: 'rule:${r.id}:${_ymd(due)}:due-1d',
      fireAt: _at(dayBefore, moneyReminderHour),
      title: r.income
          ? 'Mañana cobras: $amount'
          : 'Vence mañana: ${r.title.trim()}, $amount',
      body: r.income ? r.title.trim() : null,
      priority:
          r.income ? MoneyPriority.expectedIncome : MoneyPriority.dueTomorrow,
    ));
  }

  for (final p in input.pasanaku) {
    final due = _day(p.day);
    final dayBefore = DateTime(due.year, due.month, due.day - 1);
    final name = p.groupName.trim();
    if (p.quotaPending && p.quotaCents > 0) {
      add(MoneyReminder(
        key: 'pasanaku:${p.groupId}:${p.round}:quota-1d',
        fireAt: _at(dayBefore, moneyReminderHour),
        title: 'Mañana toca tu cuota del pasanaku «$name»: '
            '${moneyText(p.quotaCents, p.currency)}',
        priority: MoneyPriority.dueTomorrow,
      ));
    }
    final collect = p.collectCents;
    if (collect != null && collect > 0) {
      add(MoneyReminder(
        key: 'pasanaku:${p.groupId}:${p.round}:collect-1d',
        fireAt: _at(dayBefore, moneyReminderHour),
        title: 'Mañana te toca cobrar el pasanaku «$name»: '
            '${moneyText(collect, p.currency)}',
        priority: MoneyPriority.expectedIncome,
      ));
    }
  }

  for (final t in input.tabs) {
    if (t.balanceCents <= 0) continue;
    final due = _day(t.closingDay);
    final dayBefore = DateTime(due.year, due.month, due.day - 1);
    final amount = moneyText(t.balanceCents, t.currency);
    final name = _name(t.name);
    add(MoneyReminder(
      key: 'tab:${t.id}:${_ymd(due)}:due-1d',
      fireAt: _at(dayBefore, moneyReminderHour),
      title: 'Mañana cierras en $name: debes $amount',
      priority: MoneyPriority.dueTomorrow,
    ));
    add(MoneyReminder(
      key: 'tab:${t.id}:${_ymd(due)}:due-0d',
      fireAt: _at(due, moneyReminderHour),
      title: 'Hoy cierras en $name: debes $amount',
      priority: MoneyPriority.dueToday,
    ));
  }

  for (final d in input.vehicleDocs) {
    final due = _day(d.dueDay);
    final label = d.label;
    final car = d.vehicleName.trim();
    for (final daysBefore in d.remindDays) {
      final fireDay =
          DateTime(due.year, due.month, due.day - daysBefore);
      final title = daysBefore == 0
          ? '$label de $car vence hoy'
          : daysBefore == 1
              ? '$label de $car vence mañana'
              : '$label de $car vence en $daysBefore días';
      add(MoneyReminder(
        key: 'vdoc:${d.id}:${_ymd(due)}:${daysBefore}d',
        fireAt: _at(fireDay, moneyReminderHour),
        title: title,
        priority: daysBefore <= 1
            ? MoneyPriority.dueToday
            : MoneyPriority.dueTomorrow,
      ));
    }
  }

  for (final s in input.services) {
    final day = _day(s.fireDay);
    final km = s.kmLeft;
    final body = km == null
        ? null
        : (km <= 0 ? 'Ya tocó por kilometraje' : 'Faltan $km km');
    add(MoneyReminder(
      key: 'svc:${s.taskId}:${_ymd(day)}',
      fireAt: _at(day, moneyReminderHour),
      title: '${s.taskName}: toca en ${s.vehicleName}',
      body: body,
      priority: MoneyPriority.dueTomorrow,
    ));
  }

  for (final t in input.termDeposits) {
    final due = _day(t.matureDay);
    final dayBefore7 = DateTime(due.year, due.month, due.day - 7);
    final amount = moneyText(t.payoutCents, t.currency);
    final name = t.name.trim().isEmpty ? 'Plazo fijo' : t.name.trim();
    add(MoneyReminder(
      key: 'dpf:${t.id}:${_ymd(due)}:7d',
      fireAt: _at(dayBefore7, moneyReminderHour),
      title: 'Vence en 7 días: $name. Recibirás ≈ $amount',
      priority: MoneyPriority.dueTomorrow,
    ));
    add(MoneyReminder(
      key: 'dpf:${t.id}:${_ymd(due)}:0d',
      fireAt: _at(due, moneyReminderHour),
      title: 'Hoy vence $name. Recibirás ≈ $amount',
      priority: MoneyPriority.dueToday,
    ));
  }

  final fx = input.fxFireAt;
  if (fx != null) {
    add(MoneyReminder(
      key: 'fx:stale:${_ymd(fx)}',
      fireAt: fx,
      title: 'Actualiza tu tipo de cambio: tienes dólares guardados',
      priority: MoneyPriority.staleFx,
    ));
  }

  final close = input.closeDay;
  if (close != null && close.movementsToday > 0) {
    final n = close.movementsToday;
    add(MoneyReminder(
      key: 'close:${_ymd(today)}',
      fireAt: _at(today, close.hour, close.minute),
      title: '¿Cerramos el día? Anotaste $n '
          '${n == 1 ? 'movimiento' : 'movimientos'}.',
      priority: MoneyPriority.closeDay,
      payload: closeDayPayload,
    ));
  }

  return out;
}

int _byPriority(MoneyReminder a, MoneyReminder b) {
  final c = a.priority.index.compareTo(b.priority.index);
  if (c != 0) return c;
  final t = a.fireAt.compareTo(b.fireAt);
  return t != 0 ? t : a.key.compareTo(b.key);
}

/// Aplica el tope diario. Si un día tiene más avisos de los que caben, quedan
/// los más importantes y uno más: «Tienes {n} avisos de dinero hoy».
/// [usedToday]: avisos de hoy que ya salieron (presupuesto inmediato y
/// programados cuya hora ya pasó).
List<MoneyReminder> applyMoneyCap(
  List<MoneyReminder> candidates,
  DateTime now, {
  int usedToday = 0,
}) {
  final today = _day(now);
  final byDay = <DateTime, List<MoneyReminder>>{};
  for (final r in candidates) {
    (byDay[_day(r.fireAt)] ??= []).add(r);
  }

  final out = <MoneyReminder>[];
  for (final entry in byDay.entries) {
    final day = entry.key;
    final list = [...entry.value]..sort(_byPriority);
    final allowed = moneyDailyCap - (day == today ? usedToday : 0);
    if (allowed <= 0) continue;
    if (list.length <= allowed) {
      out.addAll(list);
      continue;
    }
    final kept = list.take(allowed - 1).toList();
    out.addAll(kept);
    final summaryAt = _at(day, moneyReminderHour);
    final rest = list.skip(allowed - 1).map((r) => r.title).toList();
    out.add(MoneyReminder(
      key: 'summary:${_ymd(day)}',
      fireAt: summaryAt.isAfter(now) ? summaryAt : list.skip(allowed - 1).first.fireAt,
      title: 'Tienes ${list.length} avisos de dinero hoy',
      body: rest.join(' · '),
      priority: MoneyPriority.dueToday,
    ));
  }
  out.sort((a, b) {
    final t = a.fireAt.compareTo(b.fireAt);
    return t != 0 ? t : _byPriority(a, b);
  });
  return out;
}

/// Plan completo: candidatos + tope.
List<MoneyReminder> buildMoneyPlan(
  MoneyPlanInput input,
  DateTime now, {
  int usedToday = 0,
}) =>
    applyMoneyCap(moneyCandidates(input, now), now, usedToday: usedToday);

/// Cuándo avisar que el tipo de cambio está viejo, o nulo si no toca.
///
/// Solo si hay dólares guardados y el cambio tiene más de 3 días. Como mucho
/// una vez cada [moneyFxEveryDays] días. Un aviso ya programado y todavía
/// futuro ([pendingFireAt]) se respeta para que la clave no cambie.
DateTime? nextFxNoticeAt({
  required bool hasUsd,
  required DateTime? rateUpdatedAt,
  required DateTime now,
  DateTime? lastNoticeAt,
  DateTime? pendingFireAt,
}) {
  if (!hasUsd) return null;
  final today = _day(now);
  // Sin ningún cambio guardado: Resumen ya lo pide; no hace falta notificar.
  if (rateUpdatedAt == null) return null;
  final rateDay = _day(rateUpdatedAt.toLocal());
  final staleFrom = DateTime(rateDay.year, rateDay.month, rateDay.day + 4);
  if (pendingFireAt != null && pendingFireAt.isAfter(now)) {
    return _day(pendingFireAt).isBefore(staleFrom) ? null : pendingFireAt;
  }
  var eligible = staleFrom;
  if (lastNoticeAt != null) {
    final last = _day(lastNoticeAt);
    final again = DateTime(last.year, last.month, last.day + moneyFxEveryDays);
    if (again.isAfter(eligible)) eligible = again;
  }
  if (eligible.isBefore(today)) eligible = today;
  var at = _at(eligible, moneyReminderHour);
  if (!at.isAfter(now)) {
    at = _at(DateTime(eligible.year, eligible.month, eligible.day + 1),
        moneyReminderHour);
  }
  return at;
}

/// Estado de una categoría con presupuesto este mes.
class MoneyBudgetState {
  const MoneyBudgetState({
    required this.categoryId,
    required this.categoryName,
    required this.limitCents,
    required this.spentCents,
    required this.currency,
  });

  final int categoryId;
  final String categoryName;
  final int limitCents;
  final int spentCents;
  final String currency;
}

class MoneyBudgetAlert {
  const MoneyBudgetAlert({
    required this.key,
    required this.title,
    required this.markKeys,
  });

  /// Clave del umbral avisado, p. ej. `budget:3:2026-11:80`.
  final String key;
  final String title;

  /// Claves a marcar como avisadas (al saltar directo al 100 % también se
  /// marca el 80 %, para no avisarlo después).
  final List<String> markKeys;
}

String budgetAlertKey(int categoryId, String month, int threshold) =>
    'budget:$categoryId:$month:$threshold';

/// Umbrales (80 % y 100 %) cruzados que todavía no se avisaron este mes.
/// El 100 % es «pasar» el presupuesto: gastar más que el límite.
List<MoneyBudgetAlert> budgetAlertsToSend(
  List<MoneyBudgetState> states,
  String month,
  Set<String> alreadySent,
) {
  final out = <MoneyBudgetAlert>[];
  for (final s in states) {
    if (s.limitCents <= 0) continue;
    final k80 = budgetAlertKey(s.categoryId, month, 80);
    final k100 = budgetAlertKey(s.categoryId, month, 100);
    final cat = s.categoryName.trim();
    if (s.spentCents > s.limitCents) {
      if (alreadySent.contains(k100)) continue;
      out.add(MoneyBudgetAlert(
        key: k100,
        title: 'Pasaste el presupuesto de $cat en '
            '${moneyText(s.spentCents - s.limitCents, s.currency)}',
        markKeys: [k80, k100],
      ));
    } else if (s.spentCents * 100 >= s.limitCents * 80) {
      if (alreadySent.contains(k80)) continue;
      out.add(MoneyBudgetAlert(
        key: k80,
        title: 'Ya usaste el 80 % de $cat este mes. Quedan '
            '${moneyText(s.limitCents - s.spentCents, s.currency)}',
        markKeys: [k80],
      ));
    }
  }
  return out;
}

/// Id de notificación estable para una clave (rango propio, lejos de los de
/// la agenda: `eventId * 1000 + n`).
int moneyNotificationId(String key) {
  var h = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    h ^= unit;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return 1500000000 + (h % 500000000);
}
