import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/tx_kinds.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/garaje/garaje_repository.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late GarajeRepository garaje;
  late FinanceRepository finance;
  late int cash;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    garaje = GarajeRepository(db);
    finance = FinanceRepository(db);
    cash = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Efectivo',
            type: 'cash',
            currency: 'BOB',
            initialBalance: const Value(1_000_000),
          ),
        );
  });

  tearDown(() => db.close());

  test('parseVolumeToMilli y priceCentsPerUnit', () {
    expect(parseVolumeToMilli('25'), 25000);
    expect(parseVolumeToMilli('25,5'), 25500);
    expect(parseVolumeToMilli('8,250'), 8250);
    expect(priceCentsPerUnit(20000, 25000), 800); // Bs 200 / 25 L = 8 Bs/L
  });

  test('carga crea gasto Combustible y lectura de km', () async {
    final vehicleId = await garaje.createVehicle(
      name: 'Corolla',
      fuelType: 'gasolina',
      initialOdometerKm: 10000,
    );

    await garaje.addFuelFill(
      vehicleId: vehicleId,
      accountId: cash,
      totalCents: 20000,
      volumeMilli: 25000,
      priceCentsPerUnit: priceCentsPerUnit(20000, 25000),
      odometerKm: 10200,
      fullTank: true,
      date: DateTime(2026, 12, 3, 10),
      station: 'YPFB',
    );

    final fills = await garaje.watchFills(vehicleId).first;
    expect(fills, hasLength(1));
    expect(fills.single.totalCents, 20000);
    expect(fills.single.fullTank, isTrue);

    expect(await garaje.currentOdometerKm(vehicleId), 10200);

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(1));
    expect(txs.single.kind, TxKinds.expense);
    expect(txs.single.amount, 20000);
    expect(txs.single.note, contains('Corolla'));

    final cat = await (db.select(db.categories)
          ..where((c) => c.id.equals(txs.single.categoryId!)))
        .getSingle();
    expect(cat.name, 'Combustible');

    final bal = await finance.watchAccountBalances().first;
    final cashBal = bal.firstWhere((b) => b.account.id == cash);
    expect(cashBal.balance, 1_000_000 - 20000);
  });

  test('rendimiento solo con dos tanques llenos', () async {
    final vehicleId = await garaje.createVehicle(
      name: 'Moto',
      fuelType: 'gasolina',
      kind: 'moto',
      initialOdometerKm: 1000,
    );
    await garaje.addFuelFill(
      vehicleId: vehicleId,
      accountId: cash,
      totalCents: 5000,
      volumeMilli: 5000,
      priceCentsPerUnit: 1000,
      odometerKm: 1000,
      fullTank: true,
      date: DateTime(2026, 11, 1),
    );
    expect(await garaje.tankToTankEconomy(vehicleId), isNull);

    await garaje.addFuelFill(
      vehicleId: vehicleId,
      accountId: cash,
      totalCents: 5000,
      volumeMilli: 5000,
      priceCentsPerUnit: 1000,
      odometerKm: 1100,
      fullTank: true,
      date: DateTime(2026, 11, 15),
    );
    final eco = await garaje.tankToTankEconomy(vehicleId);
    expect(eco, isNotNull);
    // 100 km / 5 L = 20 km/L → E2 = 2000
    expect(eco!.kmPerUnitE2, 2000);
    // Tablero BO: 100/20 = 5,0 L/100 km
    expect(unitsPer100KmE2(eco.kmPerUnitE2), 500);
    expect(formatBoardConsumption(eco.kmPerUnitE2, 'gasolina'), '5,0 L/100 km');
    expect(formatKmPerUnit(eco.kmPerUnitE2, 'gasolina'), '20,0 km/L');
  });

  test('tipos de auto y L/100 de uso mixto Bolivia', () {
    expect(vehicleKindLabel('auto', artKey: 'hatch'), 'Hatchback');
    expect(vehicleKindLabel('suv', artKey: 'suv'), 'SUV');
    expect(vehicleKindLabel('camioneta'), 'Camioneta');
    expect(normalizeArtKey('nope', kind: 'suv'), 'suv');
    // 7,6 L/100 km ≈ 13,2 km/L → E2 = 1315
    expect(unitsPer100KmE2(1315), 760);
    expect(formatBoardConsumption(1315, 'gasolina'), '7,6 L/100 km');
  });
}
