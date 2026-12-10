import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/tx_kinds.dart';
import 'package:bitacora/features/finanzas/data/budget_purchase_repository.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/libreta/libreta_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Prueba obligatoria 2.5: fiar el día 5 y pagar el 30 → gasto 100, no 200.
void main() {
  late AppDatabase db;
  late FinanceRepository finance;
  late LibretaRepository libreta;
  late int cash;
  late int food;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    finance = FinanceRepository(db);
    libreta = LibretaRepository(db);
    cash = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Efectivo',
            type: 'cash',
            currency: 'BOB',
            initialBalance: const Value(1_000_000),
          ),
        );
    food = await db.into(db.categories).insert(
          CategoriesCompanion.insert(name: 'Comida', kind: 'expense'),
        );
  });

  tearDown(() => db.close());

  test('fiar Bs 100 el día 5 y pagar el 30: gasto 100, saldo −100 el 30', () async {
    final tabId = await libreta.createTab(
      name: 'Doña Rosa',
      currency: 'BOB',
      categoryId: food,
      closingDay: 30,
    );

    final day5 = DateTime(2026, 12, 5, 12);
    final day30 = DateTime(2026, 12, 30, 18);

    await libreta.addCharge(
      tabId: tabId,
      amountCents: 10000,
      description: 'Mercado',
      date: day5,
      categoryId: food,
    );

    // Tras fiar: el gasto de Comida ya cuenta; el efectivo no bajó.
    final mid = await finance.monthSummary(day5, 69600);
    expect(mid.expenseBob, 10000);

    final cashAcc = (await finance.getAccount(cash))!;
    expect(await finance.balanceOf(cashAcc), 1_000_000);
    expect(await libreta.tabBalanceCents(tabId), 10000);

    // Presupuesto de Comida consumió 100 el día 5.
    final monthKey = BudgetPurchaseRepository.monthKey(day5);
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            categoryId: food,
            month: monthKey,
            currency: 'BOB',
            limitAmount: 50000,
          ),
        );
    final budgets = await BudgetPurchaseRepository(db)
        .watchBudgetsForMonth(monthKey)
        .first;
    expect(budgets.single.spent, 10000);

    await libreta.addPayment(
      tabId: tabId,
      amountCents: 10000,
      accountId: cash,
      date: day30,
    );

    // Tras pagar: el gasto del mes sigue en 100 (no 200).
    final end = await finance.monthSummary(day30, 69600);
    expect(end.expenseBob, 10000);

    expect(await finance.balanceOf(cashAcc), 990_000);
    expect(await libreta.tabBalanceCents(tabId), 0);

    final txs = await db.select(db.transactions).get();
    expect(txs.where((t) => t.kind == TxKinds.tabCharge), hasLength(1));
    expect(txs.where((t) => t.kind == TxKinds.tabPay), hasLength(1));
    expect(txs.where((t) => t.kind == 'expense'), isEmpty);

    final budgetsAfter = await BudgetPurchaseRepository(db)
        .watchBudgetsForMonth(monthKey)
        .first;
    expect(budgetsAfter.single.spent, 10000);
  });

  test('lista «me la fiaron» crea cargo; «la pagué» crea gasto', () async {
    final listId = await libreta.createList(name: 'Mercado', categoryId: food);
    await libreta.addItem(listId: listId, text: 'Leche');
    final tabId = await libreta.createTab(
      name: 'Tienda',
      currency: 'BOB',
      categoryId: food,
    );

    await libreta.finishListPurchase(
      listId: listId,
      totalCents: 4500,
      paidNow: false,
      tabId: tabId,
      clock: () => DateTime(2026, 12, 10),
    );
    expect(await libreta.tabBalanceCents(tabId), 4500);
    expect((await finance.monthSummary(DateTime(2026, 12, 10), 0)).expenseBob, 4500);

    final list2 = await libreta.createList(name: 'Pan', categoryId: food);
    await libreta.finishListPurchase(
      listId: list2,
      totalCents: 1000,
      paidNow: true,
      accountId: cash,
      clock: () => DateTime(2026, 12, 11),
    );
    final cashAcc = (await finance.getAccount(cash))!;
    expect(await finance.balanceOf(cashAcc), 999_000);
    expect((await finance.monthSummary(DateTime(2026, 12, 11), 0)).expenseBob, 5500);
  });

  test('pagar fiado no deja usar una cuenta sin saldo suficiente', () async {
    final poor = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Vacía',
            type: 'cash',
            currency: 'BOB',
            initialBalance: const Value(500),
          ),
        );
    final tabId = await libreta.createTab(
      name: 'Tienda',
      currency: 'BOB',
      categoryId: food,
    );
    await libreta.addCharge(
      tabId: tabId,
      amountCents: 10000,
      description: 'Fiado',
      date: DateTime(2026, 12, 1),
    );

    await expectLater(
      () => libreta.addPayment(
        tabId: tabId,
        amountCents: 10000,
        accountId: poor,
        date: DateTime(2026, 12, 2),
      ),
      throwsA(isA<StateError>()),
    );
    expect(await libreta.tabBalanceCents(tabId), 10000);
  });
}
