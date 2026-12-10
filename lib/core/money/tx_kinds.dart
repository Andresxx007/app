/// Clasificación de [Transactions.kind] para saldos, reportes y fiados (1.11).
///
/// - [tabCharge]: el gasto cuenta en categoría/presupuesto, **no** mueve el
///   saldo de la cuenta (todavía no pagaste).
/// - [tabPay]: baja el saldo de la cuenta al pagar el fiado, **no** vuelve a
///   contar como gasto de categoría.
abstract final class TxKinds {
  static const income = 'income';
  static const expense = 'expense';
  static const tabCharge = 'tab_charge';
  static const tabPay = 'tab_pay';

  static const balanceInflows = {
    income,
    'transfer_in',
    'loan_in',
    'invest_in',
  };

  /// Cuenta en reportes, presupuestos y «Hoy» como gasto.
  static bool countsAsExpense(String kind) =>
      kind == expense || kind == tabCharge;

  static bool countsAsIncome(String kind) => kind == income;

  /// Mueve el saldo de la cuenta hacia abajo.
  static bool affectsBalanceAsOutflow(String kind) {
    if (balanceInflows.contains(kind)) return false;
    if (kind == tabCharge) return false;
    return true;
  }

  /// Fragmento SQL: signo del movimiento sobre el saldo de la cuenta.
  static const balanceSignSql = '''
CASE
  WHEN t.kind IN ('income','transfer_in','loan_in','invest_in') THEN t.amount
  WHEN t.kind = 'tab_charge' THEN 0
  ELSE -t.amount
END''';

  /// Fragmento SQL: filtro de gastos (incluye cargos de fiado).
  static const expenseKindsSql = "t.kind IN ('expense', 'tab_charge')";

  /// Fragmento SQL: ingresos o gastos (resúmenes del mes).
  static const incomeOrExpenseSql =
      "t.kind IN ('income', 'expense', 'tab_charge')";
}
