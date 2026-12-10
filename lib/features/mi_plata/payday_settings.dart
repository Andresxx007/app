import 'package:shared_preferences/shared_preferences.dart';

import 'data/month_plan_repository.dart';

/// Preferencias del día de cobro / primer armado del plan.
class PaydaySettings {
  PaydaySettings._();

  static String _dismissedKey(String month) => 'mi_plata_payday_dismissed_$month';
  static String _armedKey(String month) => 'mi_plata_plan_armed_$month';

  static Future<bool> isDismissed(String month) async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_dismissedKey(month)) ?? false;
  }

  static Future<void> dismiss(String month) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_dismissedKey(month), true);
  }

  static Future<bool> isArmed(String month) async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_armedKey(month)) ?? false;
  }

  static Future<void> markArmed(String month) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_armedKey(month), true);
    await p.setBool(_dismissedKey(month), true);
  }

  /// ¿Conviene ofrecer armar el plan?
  /// Ingreso recibido (o pendiente de cobro) y plan aún no «listo».
  static bool shouldOffer({
    required MonthPlanView view,
    required bool dismissed,
    required bool armed,
    required int pendingIncomeCents,
  }) {
    if (dismissed || armed) return false;
    if (view.plan.status == 'closed') return false;
    final hasMoney =
        view.plan.incomeReceivedCents > 0 || pendingIncomeCents > 0;
    if (!hasMoney) return false;
    if (!view.hasPlan) return true;
    final assigned = view.envelopes.fold<int>(0, (s, e) => s + e.plannedCents);
    // Sin montos o mucho por asignar → conviene armar.
    if (assigned <= 0) return true;
    return view.breakdown.unassignedCents >
        view.plan.incomeReceivedCents ~/ 5;
  }
}
