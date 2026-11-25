import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/features/finanzas/data/bank_yield_service.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late FinanceRepository repo;
  late SharedPreferences prefs;
  late BankYieldService service;
  final now = DateTime(2026, 12, 5, 9);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    repo = FinanceRepository(db);
    service = BankYieldService(repo, prefs);
  });

  tearDown(() async {
    await db.close();
  });

  Future<Account> bank({bool enabled = true, int tax = 1300}) async {
    final id = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'BNB',
            type: 'bank',
            currency: 'BOB',
            initialBalance: const Value(1000000),
            yieldEnabled: Value(enabled),
            yieldRateBps: const Value(200),
            yieldTaxBps: Value(tax),
          ),
        );
    return (await repo.getAccount(id))!;
  }

  Future<int> interestRows() async {
    final rows = await (db.select(db.transactions)
          ..where((t) => t.note.equals('Interés')))
        .get();
    return rows.length;
  }

  test('una cuenta nueva no propone ni inserta nada', () async {
    final a = await bank(enabled: false);
    expect(await service.pendingFor(a, now), isNull);
    expect(await interestRows(), 0);
  });

  test('con interés activo propone el mes cerrado y NO inserta solo', () async {
    final a = await bank();
    await prefs.setString('bank_yield_through_${a.id}', '2026-10-31');

    final p = await service.pendingFor(a, now);
    expect(p, isNotNull);
    expect(p!.netCents, 1450);
    expect(p.grossCents, 1667);
    expect(p.taxCents, 217);
    expect(p.days, 30);
    expect(p.rateBps, 200);
    expect(await interestRows(), 0);

    // Preguntar otra vez sigue sin insertar nada.
    await service.pendingFor(a, now);
    expect(await interestRows(), 0);
  });

  test('Registrar inserta un solo ingreso y no vuelve a proponerlo', () async {
    final a = await bank();
    await prefs.setString('bank_yield_through_${a.id}', '2026-10-31');
    final p = (await service.pendingFor(a, now))!;

    expect(await service.register(p), isTrue);
    expect(await interestRows(), 1);
    expect(await service.register(p), isFalse); // doble toque
    expect(await interestRows(), 1);
    expect(await service.pendingFor(a, now), isNull);

    final bal = (await repo.watchAccountBalances().first).single;
    expect(bal.balance, 1000000 + 1450);
  });

  test('Ignorar no crea ningún movimiento y avanza al mes siguiente', () async {
    final a = await bank();
    await prefs.setString('bank_yield_through_${a.id}', '2026-10-31');
    final p = (await service.pendingFor(a, now))!;

    await service.ignore(p);
    expect(await interestRows(), 0);
    expect(await service.pendingFor(a, now), isNull);
    final bal = (await repo.watchAccountBalances().first).single;
    expect(bal.balance, 1000000);
  });

  test('la primera vez no reescribe el pasado', () async {
    final a = await bank();
    expect(await service.pendingFor(a, now), isNull);
    expect(prefs.getString('bank_yield_through_${a.id}'), '2026-11-30');
    expect(await interestRows(), 0);
  });

  test('startTracking cuenta desde hoy, no desde el mes pasado', () async {
    final a = await bank();
    await service.startTracking(a.id, DateTime(2026, 11, 20, 8));
    expect(prefs.getString('bank_yield_through_${a.id}'), '2026-11-19');
    final p = await service.pendingFor(a, now);
    // 20 al 30 de noviembre = 11 días
    expect(p!.days, 11);
  });

  test('sin retención el neto es el bruto', () async {
    final a = await bank(tax: 0);
    await prefs.setString('bank_yield_through_${a.id}', '2026-10-31');
    final p = (await service.pendingFor(a, now))!;
    expect(p.taxCents, 0);
    expect(p.netCents, p.grossCents);
  });

  test('el aviso único se recuerda por cuenta', () async {
    final a = await bank();
    expect(service.noticeSeen(a.id), isFalse);
    await service.ackNotice(a.id);
    expect(service.noticeSeen(a.id), isTrue);
  });
}
