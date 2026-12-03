import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/espacios/space_repository.dart';
import 'package:bitacora/features/finanzas/data/analytics_repository.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/data/recurring_repository.dart';
import 'package:bitacora/features/hoy/hoy_repository.dart';
import 'package:bitacora/core/money/recurrence.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SpaceRepository spaces;
  late FinanceRepository finance;
  late int cash;
  late int food;
  late int studio;

  // Mes actual: lastMonths() mira DateTime.now(), no una fecha fija.
  final now = DateTime(DateTime.now().year, DateTime.now().month, 15, 10);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    spaces = SpaceRepository(db);
    finance = FinanceRepository(db);
    cash = await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: 'Efectivo',
            currency: 'BOB',
            type: 'cash',
            initialBalance: const Value(1000000),
          ),
        );
    food = await db
        .into(db.categories)
        .insert(CategoriesCompanion.insert(name: 'Comida', kind: 'expense'));
    studio = await spaces.create('Pris Studio');
  });

  tearDown(() => db.close());

  test('Personal existe desde el inicio y va primero', () async {
    final list = await spaces.watchSpaces().first;
    expect(list.first.id, AppDatabase.personalSpaceId);
    expect(list.first.name, 'Personal');
    expect(list.map((s) => s.name), ['Personal', 'Pris Studio']);
  });

  test(
    'nombres: no vacío, no repetido sin importar mayúsculas, máx. 40',
    () async {
      await expectLater(spaces.create('   '), throwsA(isA<SpaceException>()));
      await expectLater(
        spaces.create('pris   STUDIO'),
        throwsA(isA<SpaceException>()),
      );
      await expectLater(
        spaces.create('x' * 41),
        throwsA(isA<SpaceException>()),
      );
      await spaces.rename(studio, '  Fortis  ');
      expect((await spaces.usageOf(studio)).space.name, 'Fortis');
      await expectLater(
        spaces.rename(studio, 'Personal'),
        throwsA(isA<SpaceException>()),
      );
    },
  );

  test('Personal no se archiva ni se elimina', () async {
    await expectLater(
      spaces.archive(AppDatabase.personalSpaceId),
      throwsA(isA<SpaceException>()),
    );
    await expectLater(
      spaces.deleteIfUnused(AppDatabase.personalSpaceId),
      throwsA(isA<SpaceException>()),
    );
  });

  test(
    'un espacio vacío se elimina; con movimientos solo se archiva',
    () async {
      final empty = await spaces.create('Temporal');
      expect(await spaces.deleteIfUnused(empty), isTrue);

      await finance.addTransaction(
        accountId: cash,
        kind: 'expense',
        amount: 5000,
        date: now,
        spaceId: studio,
      );
      expect(await spaces.deleteIfUnused(studio), isFalse);

      await spaces.archive(studio);
      final active = await spaces.watchSpaces().first;
      expect(active.map((s) => s.name), ['Personal']);
      final all = await spaces.watchSpaces(includeArchived: true).first;
      expect(all.map((s) => s.name), contains('Pris Studio'));

      // Los movimientos se quedan en su espacio archivado.
      final tx = await db.select(db.transactions).get();
      expect(tx.single.spaceId, studio);
    },
  );

  test('un movimiento sin espacio indicado queda en Personal', () async {
    await finance.addTransaction(
      accountId: cash,
      kind: 'expense',
      amount: 1000,
      date: now,
    );
    final tx = await db.select(db.transactions).getSingle();
    expect(tx.spaceId, AppDatabase.personalSpaceId);
  });

  test('los reportes por espacio suman exactamente el total', () async {
    Future<void> exp(int cents, int? space) => finance.addTransaction(
      accountId: cash,
      kind: 'expense',
      amount: cents,
      date: now,
      categoryId: food,
      spaceId: space,
    );
    await exp(10000, null); // Personal
    await exp(2550, AppDatabase.personalSpaceId);
    await exp(7777, studio);
    await finance.addTransaction(
      accountId: cash,
      kind: 'income',
      amount: 50000,
      date: now,
      spaceId: studio,
    );
    await finance.addTransaction(
      accountId: cash,
      kind: 'income',
      amount: 30000,
      date: now,
    );

    final total = await finance.monthSummary(now, 696);
    final personal = await finance.monthSummary(
      now,
      696,
      spaceId: AppDatabase.personalSpaceId,
    );
    final biz = await finance.monthSummary(now, 696, spaceId: studio);
    expect(total.expenseBob, 10000 + 2550 + 7777);
    expect(personal.expenseBob + biz.expenseBob, total.expenseBob);
    expect(personal.incomeBob + biz.incomeBob, total.incomeBob);
    expect(biz.expenseBob, 7777);
    expect(biz.incomeBob, 50000);

    final analytics = AnalyticsRepository(db);
    int sum(List<CategorySpend> l) => l.fold(0, (a, b) => a + b.amountBob);
    final all = await analytics.expensesByCategory(now, 696);
    final p = await analytics.expensesByCategory(
      now,
      696,
      spaceId: AppDatabase.personalSpaceId,
    );
    final b = await analytics.expensesByCategory(now, 696, spaceId: studio);
    expect(sum(p) + sum(b), sum(all));
    expect(sum(b), 7777);

    final flows = await analytics.lastMonths(1, 696);
    final bFlows = await analytics.lastMonths(1, 696, spaceId: studio);
    expect(flows.last.expenseBob, 10000 + 2550 + 7777);
    expect(bFlows.last.expenseBob, 7777);
  });

  test('la lista de movimientos respeta el filtro de espacio', () async {
    await finance.addTransaction(
      accountId: cash,
      kind: 'expense',
      amount: 100,
      date: now,
    );
    await finance.addTransaction(
      accountId: cash,
      kind: 'expense',
      amount: 200,
      date: now,
      spaceId: studio,
    );
    expect((await finance.watchAllTransactions().first).length, 2);
    final only = await finance.watchAllTransactions(spaceId: studio).first;
    expect(only.single.amount, 200);
    final recent = await finance.watchRecentTransactions(spaceId: studio).first;
    expect(recent.single.amount, 200);
  });

  test('Hoy cuenta solo el espacio activo', () async {
    await finance.addTransaction(
      accountId: cash,
      kind: 'expense',
      amount: 1500,
      date: now,
    );
    await finance.addTransaction(
      accountId: cash,
      kind: 'expense',
      amount: 4000,
      date: now,
      spaceId: studio,
    );
    final all = await HoyRepository(db).dayTotals(now);
    final biz = await HoyRepository(db, spaceId: studio).dayTotals(now);
    final personal = await HoyRepository(
      db,
      spaceId: AppDatabase.personalSpaceId,
    ).dayTotals(now);
    expect(all.spent['BOB'], 5500);
    expect(biz.spent['BOB'], 4000);
    expect(personal.spent['BOB'], 1500);
    expect(biz.movements, 1);
    expect(all.movements, 2);
  });

  test('una transferencia lleva el espacio en sus dos patas', () async {
    final bank = await db
        .into(db.accounts)
        .insert(
          AccountsCompanion.insert(
            name: 'Banco',
            currency: 'BOB',
            type: 'bank',
          ),
        );
    await finance.transfer(
      fromId: cash,
      toId: bank,
      amountFrom: 10000,
      amountTo: 10000,
      date: now,
      spaceId: studio,
    );
    final tx = await db.select(db.transactions).get();
    expect(tx.length, 2);
    expect(tx.every((t) => t.spaceId == studio), isTrue);
  });

  test('un recurrente conserva su espacio al generar el movimiento', () async {
    final rec = RecurringRepository(db, finance);
    final id = await rec.create(
      title: 'Hosting',
      kind: 'expense',
      accountId: cash,
      amount: 9000,
      frequency: RecurrenceFrequency.monthly,
      dayOfMonth: 24,
      today: DateTime(2026, 11, 1),
      spaceId: studio,
    );
    final txId = await rec.register(id, now: now);
    expect(txId, isNotNull);
    final tx = await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(txId!))).getSingle();
    expect(tx.spaceId, studio);
  });

  test('deshacer un borrado devuelve el movimiento a su espacio', () async {
    final id = await finance.addTransaction(
      accountId: cash,
      kind: 'expense',
      amount: 3000,
      date: now,
      spaceId: studio,
    );
    final bundle = await finance.deleteTransactionSmart(id);
    expect(bundle, isNotNull);
    await finance.restoreDeleted(bundle!);
    final tx = await db.select(db.transactions).getSingle();
    expect(tx.spaceId, studio);
  });
}
