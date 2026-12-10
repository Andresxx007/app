import '../../core/money/money.dart';

/// Monto con el formato de la app, sin espacios de más (720,00 Bs).
String _m(int cents, String currency) =>
    Money.format(cents, currency).replaceAll('\u00a0', ' ').trim();

/// Préstamo que vence mañana (dato para una frase).
class NarratorLoanDue {
  const NarratorLoanDue({
    required this.lent,
    required this.person,
    required this.cents,
    required this.currency,
  });

  /// `true` si yo presté (me deben); `false` si me prestaron (yo debo).
  final bool lent;
  final String person;
  final int cents;
  final String currency;
}

class NarratorCategory {
  const NarratorCategory(this.name, this.cents);
  final String name;
  final int cents;
}

class NarratorBudget {
  const NarratorBudget({
    required this.limitCents,
    required this.spentCents,
    required this.daysLeft,
  });

  final int limitCents;
  final int spentCents;

  /// Días que quedan del mes, hoy incluido.
  final int daysLeft;
}

/// Meta que antes se cumple con el ritmo actual (dato para una frase).
class NarratorGoal {
  const NarratorGoal({required this.name, required this.monthLabel});
  final String name;
  final String monthLabel;
}

/// Libro de dólares con cambio de hoy (dato para una frase). Solo lo que tiene
/// costo conocido.
class NarratorFx {
  const NarratorFx({
    required this.usdCents,
    required this.costBobCents,
    required this.valueBobCents,
  });
  final int usdCents;
  final int costBobCents;
  final int valueBobCents;
}

class NarratorTabClosing {
  const NarratorTabClosing({
    required this.name,
    required this.cents,
    required this.currency,
  });
  final String name;
  final int cents;
  final String currency;
}

class NarratorInput {
  const NarratorInput({
    this.fx,
    this.topCategories = const [],
    this.budget,
    this.loansDueTomorrow = const [],
    this.tabsClosingTomorrow = const [],
    this.goal,
  });

  final NarratorGoal? goal;
  final NarratorFx? fx;

  /// Categorías con más gasto del mes, de mayor a menor (en Bs).
  final List<NarratorCategory> topCategories;
  final NarratorBudget? budget;
  final List<NarratorLoanDue> loansDueTomorrow;
  final List<NarratorTabClosing> tabsClosingTomorrow;
}

/// Resumen en palabras: frases armadas con reglas y datos reales.
///
/// Reglas (sección 6 de la especificación): máximo 3 frases, solo si el dato
/// existe, sin adjetivos ni juicios. Orden: lo que vence mañana, el
/// presupuesto, la meta más cercana, el libro de dólares y, al final, las categorías.
List<String> narrate(NarratorInput input) {
  final out = <String>[];

  for (final d in input.loansDueTomorrow.take(2)) {
    final name = _capitalize(d.person.trim());
    if (name.isEmpty || d.cents <= 0) continue;
    final amount = _m(d.cents, d.currency);
    out.add(
      d.lent
          ? '$name debe pagarte mañana $amount.'
          : 'Mañana vence el préstamo de $name: $amount.',
    );
  }

  for (final t in input.tabsClosingTomorrow.take(2)) {
    final name = _capitalize(t.name.trim());
    if (name.isEmpty || t.cents <= 0) continue;
    out.add('Mañana cierras en $name: debes ${_m(t.cents, t.currency)}.');
  }

  final b = input.budget;
  if (b != null && b.limitCents > 0 && b.daysLeft > 0) {
    final days = b.daysLeft;
    if (b.spentCents > b.limitCents) {
      final excess = _m(b.spentCents - b.limitCents, 'BOB');
      out.add(
        'Pasaste el presupuesto en $excess. '
        '${days == 1 ? 'Queda 1 día' : 'Quedan $days días'}.',
      );
    } else {
      final rest = _m(b.limitCents - b.spentCents, 'BOB');
      out.add(
        days == 1
            ? 'Te queda 1 día y $rest del presupuesto.'
            : 'Te quedan $days días y $rest del presupuesto.',
      );
    }
  }

  final g = input.goal;
  if (g != null && g.name.trim().isNotEmpty) {
    out.add('A este ritmo llegas a «${g.name.trim()}» en ${g.monthLabel}.');
  }

  final fx = input.fx;
  if (fx != null && fx.usdCents > 0) {
    final diff = fx.valueBobCents - fx.costBobCents;
    out.add(
      'Tus ${_m(fx.usdCents, 'USD')} te costaron ${_m(fx.costBobCents, 'BOB')}. '
      'Hoy valen ${_m(fx.valueBobCents, 'BOB')}: '
      '${diff < 0 ? '-' : '+'}${_m(diff.abs(), 'BOB')} por el cambio.',
    );
  }

  final cats = input.topCategories.where((c) => c.cents > 0).toList();
  if (cats.length >= 2 && cats[0].cents > cats[1].cents) {
    out.add(
      'Este mes gastaste más en ${cats[0].name} '
      '(${_m(cats[0].cents, 'BOB')}) que en ${cats[1].name} '
      '(${_m(cats[1].cents, 'BOB')}).',
    );
  }

  return out.take(3).toList();
}

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

