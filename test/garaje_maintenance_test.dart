import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/tx_kinds.dart';
import 'package:bitacora/core/notifications/money_reminders.dart';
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

  test('crear vehículo siembra plan de mantenimiento', () async {
    final id = await garaje.createVehicle(
      name: 'Moto',
      fuelType: 'gasolina',
      kind: 'moto',
      initialOdometerKm: 5000,
    );
    final tasks = await garaje.watchTasks(id).first;
    expect(tasks.length, GarajeRepository.defaultMaintenancePlan.length);
    expect(tasks.first.name, contains('aceite'));
  });

  test('servicio crea gasto y reinicia la tarea', () async {
    final vehicleId = await garaje.createVehicle(
      name: 'Auto',
      fuelType: 'gasolina',
      initialOdometerKm: 10000,
    );
    final tasks = await garaje.watchTasks(vehicleId).first;
    final oil = tasks.first;

    await garaje.recordService(
      vehicleId: vehicleId,
      accountId: cash,
      costCents: 25000,
      odometerKm: 10500,
      date: DateTime(2026, 12, 3, 12),
      taskId: oil.id,
      shop: 'Lubricentro',
    );

    final updated = await garaje.getTask(oil.id);
    expect(updated!.lastDoneKm, 10500);
    expect(await garaje.currentOdometerKm(vehicleId), 10500);

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(1));
    expect(txs.single.kind, TxKinds.expense);
    expect(txs.single.amount, 25000);
    final cat = await (db.select(db.categories)
          ..where((c) => c.id.equals(txs.single.categoryId!)))
        .getSingle();
    expect(cat.name, 'Mantenimiento del auto');

    final bal = await finance.watchAccountBalances().first;
    expect(
      bal.firstWhere((b) => b.account.id == cash).balance,
      1_000_000 - 25000,
    );
  });

  test('renovar documento con costo crea gasto Documentos', () async {
    final vehicleId = await garaje.createVehicle(
      name: 'Camioneta',
      fuelType: 'diesel',
      kind: 'camioneta',
    );
    final docId = await garaje.addDocument(
      vehicleId: vehicleId,
      kind: 'soat',
      dueDate: DateTime(2026, 12, 31),
    );
    await garaje.renewDocument(
      documentId: docId,
      newDueDate: DateTime(2027, 12, 31),
      accountId: cash,
      costCents: 18000,
    );
    final docs = await garaje.watchDocuments(vehicleId).first;
    expect(docs.single.dueDate.toLocal().year, 2027);
    final txs = await db.select(db.transactions).get();
    expect(txs.single.amount, 18000);
    final cat = await (db.select(db.categories)
          ..where((c) => c.id.equals(txs.single.categoryId!)))
        .getSingle();
    expect(cat.name, 'Documentos del auto');
  });

  test('avisos de documentos respetan remindDays', () {
    final plan = moneyCandidates(
      MoneyPlanInput(
        vehicleDocs: [
          MoneyVehicleDoc(
            id: 1,
            label: 'SOAT',
            vehicleName: 'Corolla',
            dueDay: DateTime(2026, 12, 20),
            remindDays: const [7, 1],
          ),
        ],
      ),
      DateTime(2026, 12, 10, 8),
    );
    expect(plan.any((r) => r.key.contains('7d')), isTrue);
    expect(plan.any((r) => r.title.contains('SOAT')), isTrue);
  });
}
