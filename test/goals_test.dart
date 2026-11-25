import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/daily_allowance.dart';
import 'package:bitacora/features/finanzas/data/budget_purchase_repository.dart';
import 'package:bitacora/features/hoy/hoy_repository.dart';
import 'package:bitacora/features/hoy/narrator.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late BudgetPurchaseRepository repo;
  late int cash;
  late int food;

  final now = DateTime(2026, 11, 25, 10);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = BudgetPurchaseRepository(db);
    cash = await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: 'Efectivo',
            currency: 'BOB',
            type: 'cash',
            initialBalance: const Value(500000),
          ),
        );
    food = await db
        .into(db.categories)
        .insert(CategoriesCompanion.insert(name: 'Comida', kind: 'expense'));
  });

  tearDown(() => db.close());

  Future<int> goal({String name = 'Moto', int target = 100000}) =>
      repo.createPurchase(name: name, currency: 'BOB', targetPrice: target);

  test('cada aporte queda en GoalContributions con su fecha', () async {
    final id = await goal();
    await repo.addSavings(
      purchaseId: id,
      amount: 20000,
      date: DateTime(2026, 11, 1),
    );
    await repo.addSavings(
      purchaseId: id,
      amount: 5000,
      accountId: cash,
      date: DateTime(2026, 11, 10),
    );
    final c = await repo.contributionsOf(id);
    expect(c.map((e) => e.amount), [20000, 5000]);
    expect(c[0].transactionId, isNull); // virtual
    expect(c[1].transactionId, isNotNull); // salió de la cuenta
    final p = await (db.select(db.plannedPurchases)).getSingle();
    expect(p.savedSoFar, 25000);
  });

  test('un aporte de cero o negativo se rechaza', () async {
    final id = await goal();
    expect(
      () => repo.addSavings(purchaseId: id, amount: 0),
      throwsArgumentError,
    );
  });

  test('sin aportes no hay frase; con aportes la hay', () async {
    final id = await goal();
    var v = (await repo.watchPurchases().first).single;
    expect(v.phrase, isNull);

    await repo.addSavings(
      purchaseId: id,
      amount: 10000,
      date: DateTime.now().subtract(const Duration(days: 3)),
    );
    v = (await repo.watchPurchases().first).single;
    expect(v.phrase, startsWith('A este ritmo llegas en '));
  });

  test('«Apartar» no crea movimientos ni cambia saldos', () async {
    final id = await goal();
    await repo.addSavings(purchaseId: id, amount: 30000);
    final txBefore = await db.select(db.transactions).get();
    final accBefore = await db.select(db.accounts).get();

    await repo.setReserved(id, true);

    expect(await db.select(db.transactions).get(), txBefore);
    expect(await db.select(db.accounts).get(), accBefore);
    expect(await repo.reservedForGoalsCents(), 30000);

    await repo.setReserved(id, false);
    expect(await repo.reservedForGoalsCents(), 0);
  });

  test('lo que ya salió de una cuenta no se aparta dos veces', () async {
    final id = await goal();
    await repo.addSavings(purchaseId: id, amount: 30000); // virtual
    await repo.addSavings(purchaseId: id, amount: 10000, accountId: cash);
    await repo.setReserved(id, true);
    expect(await repo.reservedForGoalsCents(), 30000);
  });

  test('metas en dólares y metas compradas no se apartan', () async {
    final usd = await repo.createPurchase(
      name: 'Laptop',
      currency: 'USD',
      targetPrice: 100000,
      savedSoFar: 20000,
    );
    await repo.setReserved(usd, true);
    final bought = await goal(name: 'Bici');
    await repo.addSavings(purchaseId: bought, amount: 7000);
    await repo.setReserved(bought, true);
    await repo.markBought(purchaseId: bought, actualPrice: 0);
    expect(await repo.reservedForGoalsCents(), 0);
  });

  test('goalReservedCents nunca es negativo', () {
    expect(goalReservedCents(savedCents: 100, takenFromAccountsCents: 300), 0);
    expect(
      goalReservedCents(savedCents: 500, takenFromAccountsCents: 200),
      300,
    );
  });

  test(
    '«Hoy puedes gastar» baja con lo apartado y la meta aparece en frases',
    () async {
      // Presupuesto de Bs 3.000 para Comida este mes, sin gastos.
      await db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              categoryId: food,
              month: BudgetPurchaseRepository.monthKey(now),
              currency: 'BOB',
              limitAmount: 300000,
            ),
          );
      final hoy = HoyRepository(db);
      final base = await hoy.load(now);
      // 26 de noviembre en adelante: quedan 6 días (25 al 30).
      expect(base.budget!.daysLeft, 6);
      expect(base.budget!.allowanceCents, 300000 ~/ 6);

      final id = await goal();
      await repo.addSavings(
        purchaseId: id,
        amount: 60000,
        date: now.subtract(const Duration(days: 5)),
      );
      await repo.setReserved(id, true);

      final after = await hoy.load(now);
      expect(after.budget!.reservedCents, 60000);
      expect(after.budget!.allowanceCents, (300000 - 60000) ~/ 6);
      expect(
        after.phrases.any(
          (p) => p.startsWith('A este ritmo llegas a «Moto» en '),
        ),
        isTrue,
      );
    },
  );

  test('la frase de meta del narrador sigue el texto de la especificación', () {
    final out = narrate(
      const NarratorInput(
        goal: NarratorGoal(name: 'Moto', monthLabel: 'marzo'),
      ),
    );
    expect(out, ['A este ritmo llegas a «Moto» en marzo.']);
    expect(narrate(const NarratorInput()), isEmpty);
  });

  test('dailyAllowanceCents resta lo apartado', () {
    expect(
      dailyAllowanceCents(
        monthlyBudgetCents: 100000,
        spentThisMonthCents: 20000,
        pendingFixedCents: 0,
        reservedForGoalsCents: 30000,
        daysLeftInclToday: 5,
      ),
      10000,
    );
  });
}
