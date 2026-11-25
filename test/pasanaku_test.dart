import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/pasanaku.dart';
import 'package:bitacora/core/notifications/money_reminders.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/pasanaku/pasanaku_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  group('fechas y montos', () {
    final start = DateTime(2026, 12, 5);

    test('semanal: cada 7 días; mi ronda 3 cae 14 días después del inicio', () {
      expect(pasanakuRoundDate(start, PasanakuFrequency.weekly, 1), start);
      expect(
        pasanakuRoundDate(start, PasanakuFrequency.weekly, 2),
        DateTime(2026, 12, 12),
      );
      expect(
        pasanakuRoundDate(start, PasanakuFrequency.weekly, 3),
        DateTime(2026, 12, 19),
      );
    });

    test('quincenal: cada 14 días', () {
      expect(
        pasanakuRoundDate(start, PasanakuFrequency.biweekly, 3),
        DateTime(2027, 1, 2),
      );
    });

    test('mensual: meses calendario desde el inicio, sin arrastrar el recorte', () {
      final jan31 = DateTime(2027, 1, 31);
      expect(pasanakuRoundDate(jan31, PasanakuFrequency.monthly, 2), DateTime(2027, 2, 28));
      expect(pasanakuRoundDate(jan31, PasanakuFrequency.monthly, 3), DateTime(2027, 3, 31));
      expect(pasanakuRoundDate(jan31, PasanakuFrequency.monthly, 4), DateTime(2027, 4, 30));
      // Cambio de año.
      expect(
        pasanakuRoundDate(DateTime(2026, 11, 15), PasanakuFrequency.monthly, 4),
        DateTime(2027, 2, 15),
      );
      expect(
        pasanakuRoundDate(DateTime(2026, 11, 15), PasanakuFrequency.monthly, 14),
        DateTime(2027, 12, 15),
      );
    });

    test('lo que cobro es cuota × participantes', () {
      expect(pasanakuPot(10000, 8), 80000); // 8 personas, cuota Bs 100 → Bs 800
      expect(pasanakuPot(2550, 12), 30600);
    });

    test('el aviso y los atajos son los acordados', () {
      expect(
        pasanakuDisclaimer,
        'Este cuaderno no mueve dinero ni garantiza que los demás paguen.',
      );
      expect(pasanakuPresets, [5, 10, 12]);
      expect(pasanakuMinPeople, 2);
      expect(pasanakuMaxPeople, 30);
    });

    test('mensajes de recordatorio', () {
      expect(
        pasanakuReminderMessage(
          groupName: 'Oficina',
          round: 3,
          date: DateTime(2026, 12, 19),
          quotaCents: 10000,
          currency: 'BOB',
          iCollect: false,
          collectorName: 'Rosa',
        ),
        'Hola, te recuerdo que la cuota de Bs 100,00 del pasanaku «Oficina» '
        '(ronda 3) es el 19 de diciembre de 2026. Cobra Rosa.',
      );
      expect(
        pasanakuReminderMessage(
          groupName: 'Oficina',
          round: 3,
          date: DateTime(2026, 12, 19),
          quotaCents: 10000,
          currency: 'BOB',
          iCollect: true,
        ),
        'Hola, te recuerdo que la ronda 3 del pasanaku «Oficina» es el 19 de '
        'diciembre de 2026 y me toca cobrar. ¿Me ayudas con tu cuota de Bs '
        '100,00? Gracias.',
      );
    });
  });

  group('cuaderno', () {
    late AppDatabase db;
    late FinanceRepository finance;
    late PasanakuRepository repo;
    late int accountId;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      finance = FinanceRepository(db);
      repo = PasanakuRepository(db, finance);
      accountId = await db
          .into(db.accounts)
          .insert(AccountsCompanion.insert(name: 'Caja', currency: 'BOB', type: 'cash'));
      await finance.addTransaction(
        accountId: accountId,
        kind: 'income',
        amount: 500000,
        date: DateTime(2026, 11, 1),
      );
    });

    tearDown(() => db.close());

    Future<int> group({
      int people = 8,
      int turn = 3,
      int? account,
      PasanakuFrequency freq = PasanakuFrequency.weekly,
    }) => repo.createGroup(
      name: 'Oficina',
      currency: 'BOB',
      quotaCents: 10000,
      frequency: freq,
      startDate: DateTime(2026, 12, 5),
      participants: people,
      myTurn: turn,
      accountId: account,
    );

    Future<List<PasanakuRound>> rounds(int g) => repo.watchRounds(g).first;

    Future<int> txCount() async => (await db.select(db.transactions).get()).length;

    test('el ejemplo acordado: 8 personas, turno 3, cuota 100 semanal → 800 el día 19', () async {
      final g = await group();
      final r = await rounds(g);
      expect(r, hasLength(8));
      final mine = r.singleWhere((x) => x.roundNumber == 3);
      expect(mine.date.toLocal(), DateTime(2026, 12, 19));
      expect(mine.collectorName, isNull); // nulo = yo
      final group_ = (await repo.watchGroup(g).first)!;
      expect(pasanakuPot(group_.quotaCents, group_.participants), 80000);
      expect(r.where((x) => x.collectorName == null), hasLength(1));
      expect(r.every((x) => !x.paid && !x.collected), isTrue);
    });

    test('5, 10, 12 y otro número generan esa cantidad de rondas', () async {
      for (final n in [5, 10, 12, 2, 7, 30]) {
        final g = await group(people: n, turn: 1);
        expect(await rounds(g), hasLength(n), reason: '$n personas');
      }
    });

    test('crear el cuaderno no mueve dinero', () async {
      final before = await txCount();
      await group(account: accountId);
      expect(await txCount(), before);
      final balance = (await finance.watchAccountBalances().first).single.balance;
      expect(balance, 500000);
    });

    test('datos inválidos se rechazan', () async {
      Future<void> bad(Future<int> f) => expectLater(f, throwsArgumentError);
      await bad(group(people: 1, turn: 1));
      await bad(group(people: 31, turn: 1));
      await bad(group(people: 5, turn: 6));
      await bad(group(people: 5, turn: 0));
      await bad(repo.createGroup(
        name: '  ',
        currency: 'BOB',
        quotaCents: 100,
        frequency: PasanakuFrequency.monthly,
        startDate: DateTime(2026, 12, 5),
        participants: 5,
        myTurn: 1,
      ));
      await bad(repo.createGroup(
        name: 'X',
        currency: 'BOB',
        quotaCents: 0,
        frequency: PasanakuFrequency.monthly,
        startDate: DateTime(2026, 12, 5),
        participants: 5,
        myTurn: 1,
      ));
      expect(await db.select(db.pasanakuGroups).get(), isEmpty);
    });

    test('confirmar el pago sin movimiento solo marca el cuaderno', () async {
      final g = await group(account: accountId);
      final r1 = (await rounds(g)).first;
      final before = await txCount();
      await repo.confirmPayment(r1.id);
      final after = (await rounds(g)).first;
      expect(after.paid, isTrue);
      expect(after.paidAt, isNotNull);
      expect(after.transactionId, isNull);
      expect(await txCount(), before);
    });

    test('confirmar el pago con movimiento anota el gasto una sola vez', () async {
      final g = await group(account: accountId);
      final r1 = (await rounds(g)).first;
      await repo.confirmPayment(r1.id, createMovement: true);
      await repo.confirmPayment(r1.id, createMovement: true); // doble toque
      final expenses = (await db.select(db.transactions).get())
          .where((t) => t.kind == 'expense')
          .toList();
      expect(expenses, hasLength(1));
      expect(expenses.single.amount, 10000);
      expect(expenses.single.accountId, accountId);
      expect(expenses.single.note, contains('Oficina'));
      expect((await rounds(g)).first.transactionId, expenses.single.id);
      expect((await finance.watchAccountBalances().first).single.balance, 490000);
    });

    test('sin cuenta en el grupo no se crea movimiento aunque se pida', () async {
      final g = await group();
      final before = await txCount();
      await repo.confirmPayment((await rounds(g)).first.id, createMovement: true);
      expect(await txCount(), before);
      expect((await rounds(g)).first.paid, isTrue);
    });

    test('mi cobro: solo en mi turno, y anota cuota × participantes', () async {
      final g = await group(account: accountId);
      final r = await rounds(g);
      await expectLater(
        repo.confirmCollection(r.first.id),
        throwsStateError,
      );
      final mine = r.singleWhere((x) => x.roundNumber == 3);
      await repo.confirmCollection(mine.id, createMovement: true);
      final after = (await rounds(g)).singleWhere((x) => x.roundNumber == 3);
      expect(after.collected, isTrue);
      final incomes = (await db.select(db.transactions).get())
          .where((t) => t.kind == 'income' && t.note != null)
          .toList();
      expect(incomes.single.amount, 80000);
      expect(after.collectionTransactionId, incomes.single.id);
      expect((await finance.watchAccountBalances().first).single.balance, 580000);
    });

    test('en mi turno el pago y el cobro guardan cada uno su movimiento', () async {
      final g = await group(account: accountId);
      final mine = (await rounds(g)).singleWhere((x) => x.roundNumber == 3);
      await repo.confirmPayment(mine.id, createMovement: true);
      await repo.confirmCollection(mine.id, createMovement: true);
      final after = (await rounds(g)).singleWhere((x) => x.roundNumber == 3);
      expect(after.transactionId, isNotNull);
      expect(after.collectionTransactionId, isNotNull);
      expect(after.transactionId, isNot(after.collectionTransactionId));
      // Pagué 100 y cobré 800: de 5.000 a 5.700.
      expect((await finance.watchAccountBalances().first).single.balance, 570000);
    });

    test('deshacer borra el movimiento que se anotó y reabre la ronda', () async {
      final g = await group(account: accountId);
      final mine = (await rounds(g)).singleWhere((x) => x.roundNumber == 3);
      await repo.confirmPayment(mine.id, createMovement: true);
      await repo.confirmCollection(mine.id, createMovement: true);
      await repo.undoPayment(mine.id);
      await repo.undoCollection(mine.id);
      final after = (await rounds(g)).singleWhere((x) => x.roundNumber == 3);
      expect(after.paid, isFalse);
      expect(after.collected, isFalse);
      expect(after.transactionId, isNull);
      expect(after.collectionTransactionId, isNull);
      expect((await finance.watchAccountBalances().first).single.balance, 500000);
    });

    test('quién cobra: se puede nombrar en las rondas ajenas, no en la mía', () async {
      final g = await group();
      final r = await rounds(g);
      await repo.renameCollector(r.first.id, '  Rosa ');
      final mine = r.singleWhere((x) => x.roundNumber == 3);
      await repo.renameCollector(mine.id, 'Otro');
      final after = await rounds(g);
      expect(after.first.collectorName, 'Rosa');
      expect(after.singleWhere((x) => x.roundNumber == 3).collectorName, isNull);
    });

    test('eliminar el grupo borra sus rondas y deja los movimientos', () async {
      final g = await group(account: accountId);
      await repo.confirmPayment((await rounds(g)).first.id, createMovement: true);
      await repo.deleteGroup(g);
      expect(await db.select(db.pasanakuGroups).get(), isEmpty);
      expect(await db.select(db.pasanakuRounds).get(), isEmpty);
      expect(
        (await db.select(db.transactions).get()).where((t) => t.kind == 'expense'),
        hasLength(1),
      );
    });

    test('archivar lo saca de la lista activa', () async {
      final g = await group();
      await repo.setArchived(g, true);
      expect(await repo.watchGroups().first, isEmpty);
      expect(await repo.watchGroups(archived: true).first, hasLength(1));
    });

    test('si se borra la cuenta, el grupo sigue y queda sin cuenta', () async {
      final empty = await db
          .into(db.accounts)
          .insert(AccountsCompanion.insert(name: 'Vacía', currency: 'BOB', type: 'cash'));
      final g = await group(account: empty);
      await (db.delete(db.accounts)..where((a) => a.id.equals(empty))).go();
      expect((await repo.watchGroup(g).first)!.accountId, isNull);
    });
  });

  group('avisos', () {
    final now = DateTime(2026, 12, 4, 8); // viernes; la ronda 1 es el sábado 5

    MoneyPasanakuRound round({
      int number = 1,
      DateTime? day,
      bool quotaPending = true,
      int? collect,
    }) => MoneyPasanakuRound(
      groupId: 7,
      groupName: 'Oficina',
      round: number,
      day: day ?? DateTime(2026, 12, 5),
      quotaCents: 10000,
      currency: 'BOB',
      quotaPending: quotaPending,
      collectCents: collect,
    );

    test('avisa el día antes de la cuota', () {
      final plan = buildMoneyPlan(MoneyPlanInput(pasanaku: [round()]), now);
      expect(plan.single.key, 'pasanaku:7:1:quota-1d');
      expect(
        plan.single.title,
        'Mañana toca tu cuota del pasanaku «Oficina»: 100,00 Bs',
      );
    });

    test('mi turno avisa la cuota y también el cobro', () {
      final plan = buildMoneyPlan(
        MoneyPlanInput(pasanaku: [round(collect: 80000)]),
        now,
      );
      expect(plan.map((r) => r.key), containsAll([
        'pasanaku:7:1:quota-1d',
        'pasanaku:7:1:collect-1d',
      ]));
      expect(
        plan.singleWhere((r) => r.key.endsWith('collect-1d')).title,
        'Mañana te toca cobrar el pasanaku «Oficina»: 800,00 Bs',
      );
    });

    test('lo ya pagado no se avisa; el cobro pendiente sí', () {
      final paid = buildMoneyPlan(
        MoneyPlanInput(pasanaku: [round(quotaPending: false)]),
        now,
      );
      expect(paid, isEmpty);
      final onlyCollect = buildMoneyPlan(
        MoneyPlanInput(pasanaku: [round(quotaPending: false, collect: 80000)]),
        now,
      );
      expect(onlyCollect.single.key, 'pasanaku:7:1:collect-1d');
    });

    test('rondas lejanas (más de 14 días) o pasadas no avisan', () {
      final far = buildMoneyPlan(
        MoneyPlanInput(pasanaku: [round(day: DateTime(2027, 2, 5))]),
        now,
      );
      final past = buildMoneyPlan(
        MoneyPlanInput(pasanaku: [round(day: DateTime(2026, 11, 20))]),
        now,
      );
      expect(far, isEmpty);
      expect(past, isEmpty);
    });
  });
}
