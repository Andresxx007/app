import '../share/collection_message.dart';

/// Cuaderno de pasanaku (1.8). Lógica pura: fechas, montos y textos.
/// El cuaderno **no mueve dinero ni garantiza nada**: solo anota y avisa.

const pasanakuDisclaimer =
    'Este cuaderno no mueve dinero ni garantiza que los demás paguen.';

/// Atajos de participantes; «Otro número» permite de [pasanakuMinPeople] a
/// [pasanakuMaxPeople].
const pasanakuPresets = [5, 10, 12];
const pasanakuMinPeople = 2;
const pasanakuMaxPeople = 30;

enum PasanakuFrequency {
  weekly('weekly', 'Cada semana', 'semanal'),
  biweekly('biweekly', 'Cada 15 días', 'quincenal'),
  monthly('monthly', 'Cada mes', 'mensual');

  const PasanakuFrequency(this.code, this.label, this.adjective);

  /// Valor guardado en la base de datos.
  final String code;
  final String label;
  final String adjective;

  static PasanakuFrequency fromCode(String code) => PasanakuFrequency.values
      .firstWhere((f) => f.code == code, orElse: () => PasanakuFrequency.monthly);
}

/// Fecha (solo día) de la ronda [round] (1 = la del inicio).
///
/// Semanal suma 7 días y quincenal 14. Mensual suma meses calendario desde
/// el inicio (no acumulando): 31 de enero → 28 de febrero → 31 de marzo.
DateTime pasanakuRoundDate(
  DateTime start,
  PasanakuFrequency frequency,
  int round,
) {
  if (round < 1) throw ArgumentError.value(round, 'round', 'Desde 1');
  final first = DateTime(start.year, start.month, start.day);
  final k = round - 1;
  switch (frequency) {
    case PasanakuFrequency.weekly:
      return DateTime(first.year, first.month, first.day + 7 * k);
    case PasanakuFrequency.biweekly:
      return DateTime(first.year, first.month, first.day + 14 * k);
    case PasanakuFrequency.monthly:
      final total = first.month - 1 + k;
      final year = first.year + total ~/ 12;
      final month = total % 12 + 1;
      final lastDay = DateTime(year, month + 1, 0).day;
      return DateTime(year, month, first.day > lastDay ? lastDay : first.day);
  }
}

/// Lo que cobra quien tiene el turno: cuota × participantes.
int pasanakuPot(int quotaCents, int participants) => quotaCents * participants;

/// Mensaje de recordatorio para compartir (el usuario lo puede editar).
///
/// Si me toca cobrar, pide la cuota; si no, recuerda quién cobra la ronda.
String pasanakuReminderMessage({
  required String groupName,
  required int round,
  required DateTime date,
  required int quotaCents,
  required String currency,
  required bool iCollect,
  String? collectorName,
}) {
  final quota = plainMoney(quotaCents, currency);
  final day = longDate(date);
  final name = groupName.trim();
  if (iCollect) {
    return 'Hola, te recuerdo que la ronda $round del pasanaku «$name» es el '
        '$day y me toca cobrar. ¿Me ayudas con tu cuota de $quota? Gracias.';
  }
  final who = (collectorName ?? '').trim();
  final tail = who.isEmpty ? '' : ' Cobra $who.';
  return 'Hola, te recuerdo que la cuota de $quota del pasanaku «$name» '
      '(ronda $round) es el $day.$tail';
}
