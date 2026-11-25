import '../../core/db/database.dart';
import '../../core/money/split.dart';
import '../finanzas/data/finance_repository.dart';
import '../finanzas/data/loan_repository.dart';

/// Guarda un gasto dividido: **mi parte** queda como gasto y lo de cada
/// persona queda como préstamo prestado ligado a ese gasto
/// (`Loans.sourceTransactionId`).
///
/// Cómo cuadra la cuenta: el gasto descuenta mi parte y cada préstamo
/// descuenta lo suyo (movimiento «Préstamo a …»), así que de la cuenta sale el
/// total que se pagó y los reportes de gasto solo cuentan lo mío.
class SplitRepository {
  SplitRepository(this._db, this._finance, this._loans);

  final AppDatabase _db;
  final FinanceRepository _finance;
  final LoanRepository _loans;

  /// Todo o nada. Devuelve el id del gasto (mi parte).
  Future<int> saveSplitExpense({
    required int accountId,
    required SplitPlan plan,
    required DateTime date,
    int? categoryId,
    String? note,
    int? spaceId,
  }) {
    return _db.transaction(() async {
      final txId = await _finance.addTransaction(
        accountId: accountId,
        kind: 'expense',
        amount: plan.mine.cents,
        date: date,
        categoryId: categoryId,
        note: note,
        spaceId: spaceId,
      );
      final concept = (note ?? '').trim();
      for (final share in plan.owing) {
        await _loans.createLoan(
          person: share.name,
          direction: 'lent',
          currency: plan.currency,
          principal: share.cents,
          startDate: date,
          note: concept.isEmpty ? 'Parte de una cuenta dividida' : 'Parte de «$concept»',
          accountId: accountId,
          sourceTransactionId: txId,
        );
      }
      return txId;
    });
  }
}
