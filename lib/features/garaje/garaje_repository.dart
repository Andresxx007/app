import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/money/tx_kinds.dart';
import '../finanzas/data/finance_repository.dart';

/// Vehículos, cargas, mantenimiento y documentos (1.12–1.13).
class GarajeRepository {
  GarajeRepository(this._db);
  final AppDatabase _db;

  /// Referencias editables; no son norma del fabricante.
  static const defaultMaintenancePlan = <(String, int?, int?)>[
    ('Cambio de aceite y filtro', 5000, 6),
    ('Filtro de aire', 10000, 12),
    ('Rotación de llantas', 8000, 6),
    ('Alineación y balanceo', 10000, 12),
    ('Pastillas de freno', 20000, 24),
    ('Batería', null, 36),
    ('Refrigerante', 40000, 24),
    ('Correa de distribución', 60000, 60),
  ];

  Stream<List<Vehicle>> watchVehicles({bool includeArchived = false}) {
    final q = _db.select(_db.vehicles);
    if (!includeArchived) q.where((v) => v.archived.equals(false));
    q.orderBy([(v) => OrderingTerm.asc(v.name)]);
    return q.watch();
  }

  Future<Vehicle?> getVehicle(int id) {
    return (_db.select(_db.vehicles)..where((v) => v.id.equals(id)))
        .getSingleOrNull();
  }

  Future<int> createVehicle({
    required String name,
    required String fuelType,
    String kind = 'auto',
    String artKey = 'sedan',
    int initialOdometerKm = 0,
    int? tankCapacityMl,
    int? defaultSpaceId,
  }) {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError('Ponle nombre al vehículo');
    if (!_fuelOk(fuelType)) {
      throw ArgumentError('Combustible: gasolina, diésel o GNV');
    }
    final art = normalizeArtKey(artKey, kind: kind);
    final odo = initialOdometerKm.clamp(0, 9999999);
    return _db.transaction(() async {
      final id = await _db.into(_db.vehicles).insert(
            VehiclesCompanion.insert(
              name: n,
              fuelType: fuelType,
              kind: Value(kind),
              artKey: Value(art),
              initialOdometerKm: Value(odo),
              tankCapacityMl: Value(tankCapacityMl),
              defaultSpaceId: Value(defaultSpaceId),
            ),
          );
      await seedDefaultTasks(id, initialKm: odo);
      return id;
    });
  }

  Future<void> updateVehicleArt(int id, String artKey) async {
    final v = await getVehicle(id);
    if (v == null) throw StateError('Ese vehículo ya no está.');
    final art = normalizeArtKey(artKey, kind: v.kind);
    await (_db.update(_db.vehicles)..where((x) => x.id.equals(id)))
        .write(VehiclesCompanion(artKey: Value(art)));
  }

  Future<void> seedDefaultTasks(int vehicleId, {int initialKm = 0}) async {
    final existing = await (_db.select(_db.maintenanceTasks)
          ..where((t) => t.vehicleId.equals(vehicleId))
          ..limit(1))
        .get();
    if (existing.isNotEmpty) return;
    var order = 0;
    for (final (name, km, months) in defaultMaintenancePlan) {
      await _db.into(_db.maintenanceTasks).insert(
            MaintenanceTasksCompanion.insert(
              vehicleId: vehicleId,
              name: name,
              everyKm: Value(km),
              everyMonths: Value(months),
              lastDoneKm: Value(initialKm > 0 ? initialKm : null),
              lastDoneDate: Value(initialKm > 0 ? DateTime.now().toUtc() : null),
              sortOrder: Value(order++),
            ),
          );
    }
  }

  Future<int> currentOdometerKm(int vehicleId) async {
    final last = await (_db.select(_db.odometerReadings)
          ..where((r) => r.vehicleId.equals(vehicleId))
          ..orderBy([
            (r) => OrderingTerm.desc(r.odometerKm),
            (r) => OrderingTerm.desc(r.id),
          ])
          ..limit(1))
        .getSingleOrNull();
    if (last != null) return last.odometerKm;
    final v = await getVehicle(vehicleId);
    return v?.initialOdometerKm ?? 0;
  }

  Stream<List<FuelFill>> watchFills(int vehicleId) {
    return (_db.select(_db.fuelFills)
          ..where((f) => f.vehicleId.equals(vehicleId))
          ..orderBy([
            (f) => OrderingTerm.desc(f.date),
            (f) => OrderingTerm.desc(f.id),
          ]))
        .watch();
  }

  Future<int?> lastPriceCentsPerUnit(int vehicleId, String fuelType) async {
    final row = await (_db.select(_db.fuelFills)
          ..where(
            (f) =>
                f.vehicleId.equals(vehicleId) & f.fuelType.equals(fuelType),
          )
          ..orderBy([
            (f) => OrderingTerm.desc(f.date),
            (f) => OrderingTerm.desc(f.id),
          ])
          ..limit(1))
        .getSingleOrNull();
    return row?.priceCentsPerUnit;
  }

  Future<int> _combustibleCategoryId() async {
    final c = await (_db.select(_db.categories)
          ..where(
            (x) => x.name.equals('Combustible') & x.kind.equals('expense'),
          ))
        .getSingleOrNull();
    if (c != null) return c.id;
    return _db.into(_db.categories).insert(
          CategoriesCompanion.insert(
            name: 'Combustible',
            kind: 'expense',
          ),
        );
  }

  /// Registra carga + gasto + lectura de km.
  Future<int> addFuelFill({
    required int vehicleId,
    required int accountId,
    required int totalCents,
    required int volumeMilli,
    required int priceCentsPerUnit,
    required int odometerKm,
    required bool fullTank,
    required DateTime date,
    String? station,
    String? fuelTypeOverride,
    int? spaceId,
  }) async {
    if (totalCents <= 0) throw ArgumentError('El monto debe ser mayor a 0');
    if (volumeMilli <= 0) throw ArgumentError('El volumen debe ser mayor a 0');
    if (odometerKm < 0) throw ArgumentError('Revisa el kilometraje');
    final v = await getVehicle(vehicleId);
    if (v == null || v.archived) {
      throw StateError('Ese vehículo ya no está.');
    }
    final prev = await currentOdometerKm(vehicleId);
    if (odometerKm < prev) {
      throw StateError(
        'El kilometraje es menor que el anterior ($prev km). Revísalo.',
      );
    }
    final finance = FinanceRepository(_db);
    await finance.ensureSufficientBalance(
      accountId: accountId,
      amountCents: totalCents,
    );
    final fuel = fuelTypeOverride ?? v.fuelType;
    final cat = await _combustibleCategoryId();
    final note = station == null || station.trim().isEmpty
        ? 'Combustible · ${v.name}'
        : 'Combustible · ${v.name} · ${station.trim()}';
    return _db.transaction(() async {
      final txId = await FinanceRepository(_db).addTransaction(
        accountId: accountId,
        kind: TxKinds.expense,
        amount: totalCents,
        date: date,
        categoryId: cat,
        note: note,
        spaceId: spaceId ?? v.defaultSpaceId,
      );
      final fillId = await _db.into(_db.fuelFills).insert(
            FuelFillsCompanion.insert(
              vehicleId: vehicleId,
              date: date.toUtc(),
              odometerKm: odometerKm,
              volumeMilli: volumeMilli,
              fuelType: fuel,
              priceCentsPerUnit: priceCentsPerUnit,
              totalCents: totalCents,
              fullTank: Value(fullTank),
              station: Value(station?.trim().isEmpty == true ? null : station?.trim()),
              transactionId: Value(txId),
              spaceId: Value(spaceId ?? v.defaultSpaceId),
            ),
          );
      await _db.into(_db.odometerReadings).insert(
            OdometerReadingsCompanion.insert(
              vehicleId: vehicleId,
              date: date.toUtc(),
              odometerKm: odometerKm,
              source: 'fill',
            ),
          );
      return fillId;
    });
  }

  Future<void> archiveVehicle(int id) async {
    await (_db.update(_db.vehicles)..where((v) => v.id.equals(id))).write(
      const VehiclesCompanion(archived: Value(true)),
    );
  }

  // —— Mantenimiento (1.13) ——

  Stream<List<MaintenanceTask>> watchTasks(int vehicleId) {
    return (_db.select(_db.maintenanceTasks)
          ..where(
            (t) =>
                t.vehicleId.equals(vehicleId) & t.archived.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Future<MaintenanceTask?> getTask(int id) {
    return (_db.select(_db.maintenanceTasks)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<int> addTask({
    required int vehicleId,
    required String name,
    int? everyKm,
    int? everyMonths,
  }) async {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError('Ponle nombre a la tarea');
    if ((everyKm == null || everyKm <= 0) &&
        (everyMonths == null || everyMonths <= 0)) {
      throw ArgumentError('Indica kilómetros, meses o ambos');
    }
    final maxOrder = await (_db.select(_db.maintenanceTasks)
          ..where((t) => t.vehicleId.equals(vehicleId))
          ..orderBy([(t) => OrderingTerm.desc(t.sortOrder)])
          ..limit(1))
        .getSingleOrNull();
    return _db.into(_db.maintenanceTasks).insert(
          MaintenanceTasksCompanion.insert(
            vehicleId: vehicleId,
            name: n,
            everyKm: Value(everyKm != null && everyKm > 0 ? everyKm : null),
            everyMonths:
                Value(everyMonths != null && everyMonths > 0 ? everyMonths : null),
            sortOrder: Value((maxOrder?.sortOrder ?? -1) + 1),
          ),
        );
  }

  Future<void> archiveTask(int id) async {
    await (_db.update(_db.maintenanceTasks)..where((t) => t.id.equals(id)))
        .write(const MaintenanceTasksCompanion(archived: Value(true)));
  }

  Future<int> _mantenimientoCategoryId() async {
    final c = await (_db.select(_db.categories)
          ..where(
            (x) =>
                x.name.equals('Mantenimiento del auto') &
                x.kind.equals('expense'),
          ))
        .getSingleOrNull();
    if (c != null) return c.id;
    return _db.into(_db.categories).insert(
          CategoriesCompanion.insert(
            name: 'Mantenimiento del auto',
            kind: 'expense',
          ),
        );
  }

  Future<int> _documentosCategoryId() async {
    final c = await (_db.select(_db.categories)
          ..where(
            (x) =>
                x.name.equals('Documentos del auto') &
                x.kind.equals('expense'),
          ))
        .getSingleOrNull();
    if (c != null) return c.id;
    return _db.into(_db.categories).insert(
          CategoriesCompanion.insert(
            name: 'Documentos del auto',
            kind: 'expense',
          ),
        );
  }

  /// Registra servicio + gasto + km + reinicia la tarea.
  Future<int> recordService({
    required int vehicleId,
    required int costCents,
    required int odometerKm,
    required DateTime date,
    int? accountId,
    int? taskId,
    String? shop,
    String? notes,
    int? spaceId,
  }) async {
    if (costCents < 0) throw ArgumentError('El costo no puede ser negativo');
    if (odometerKm < 0) throw ArgumentError('Revisa el kilometraje');
    if (costCents > 0 && accountId == null) {
      throw ArgumentError('Elige la cuenta con la que pagaste');
    }
    final v = await getVehicle(vehicleId);
    if (v == null || v.archived) {
      throw StateError('Ese vehículo ya no está.');
    }
    final prev = await currentOdometerKm(vehicleId);
    if (odometerKm < prev) {
      throw StateError(
        'El kilometraje es menor que el anterior ($prev km). Revísalo.',
      );
    }
    MaintenanceTask? task;
    if (taskId != null) {
      task = await getTask(taskId);
      if (task == null || task.vehicleId != vehicleId) {
        throw StateError('Esa tarea no es de este vehículo.');
      }
    }
    final cat = await _mantenimientoCategoryId();
    final label = task?.name ?? 'Servicio';
    final note = shop == null || shop.trim().isEmpty
        ? '$label · ${v.name}'
        : '$label · ${v.name} · ${shop.trim()}';
    return _db.transaction(() async {
      int? txId;
      if (costCents > 0) {
        txId = await FinanceRepository(_db).addTransaction(
          accountId: accountId!,
          kind: TxKinds.expense,
          amount: costCents,
          date: date,
          categoryId: cat,
          note: note,
          spaceId: spaceId ?? v.defaultSpaceId,
        );
      }
      final id = await _db.into(_db.serviceRecords).insert(
            ServiceRecordsCompanion.insert(
              vehicleId: vehicleId,
              taskId: Value(taskId),
              date: date.toUtc(),
              odometerKm: odometerKm,
              costCents: costCents,
              shop: Value(shop?.trim().isEmpty == true ? null : shop?.trim()),
              notes: Value(notes?.trim().isEmpty == true ? null : notes?.trim()),
              transactionId: Value(txId),
              spaceId: Value(spaceId ?? v.defaultSpaceId),
            ),
          );
      await _db.into(_db.odometerReadings).insert(
            OdometerReadingsCompanion.insert(
              vehicleId: vehicleId,
              date: date.toUtc(),
              odometerKm: odometerKm,
              source: 'service',
            ),
          );
      if (taskId != null) {
        await (_db.update(_db.maintenanceTasks)
              ..where((t) => t.id.equals(taskId)))
            .write(
          MaintenanceTasksCompanion(
            lastDoneDate: Value(date.toUtc()),
            lastDoneKm: Value(odometerKm),
          ),
        );
      }
      return id;
    });
  }

  /// km/día recientes (últimos ~90 días) para estimar «unas N semanas».
  Future<double?> kmPerDay(int vehicleId) async {
    final now = DateTime.now().toUtc();
    final from = now.subtract(const Duration(days: 90));
    final rows = await (_db.select(_db.odometerReadings)
          ..where(
            (r) =>
                r.vehicleId.equals(vehicleId) &
                r.date.isBiggerOrEqualValue(from),
          )
          ..orderBy([(r) => OrderingTerm.asc(r.date)]))
        .get();
    if (rows.length < 2) {
      final odo = await currentOdometerKm(vehicleId);
      final v = await getVehicle(vehicleId);
      final start = v?.initialOdometerKm ?? 0;
      if (odo <= start) return null;
      return (odo - start) / 90.0;
    }
    final first = rows.first;
    final last = rows.last;
    final days = last.date.difference(first.date).inDays;
    if (days <= 0) return null;
    final dist = last.odometerKm - first.odometerKm;
    if (dist <= 0) return null;
    return dist / days;
  }

  List<TaskDueInfo> taskDueInfos(
    List<MaintenanceTask> tasks,
    int currentKm, {
    double? kmPerDay,
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final local = DateTime(today.year, today.month, today.day);
    return [
      for (final t in tasks)
        _dueForTask(t, currentKm, kmPerDay: kmPerDay, today: local),
    ];
  }

  TaskDueInfo _dueForTask(
    MaintenanceTask t,
    int currentKm, {
    double? kmPerDay,
    required DateTime today,
  }) {
    int? kmLeft;
    if (t.everyKm != null && t.everyKm! > 0) {
      final base = t.lastDoneKm ?? currentKm;
      kmLeft = (base + t.everyKm!) - currentKm;
    }
    int? daysLeft;
    if (t.everyMonths != null && t.everyMonths! > 0) {
      final base = t.lastDoneDate?.toLocal() ?? today;
      final due = DateTime(base.year, base.month + t.everyMonths!, base.day);
      daysLeft = due.difference(today).inDays;
    }
    // Lo que ocurra primero.
    var soonKm = kmLeft;
    var soonDays = daysLeft;
    if (kmLeft != null && daysLeft != null) {
      if (kmPerDay != null && kmPerDay > 0) {
        final daysFromKm = (kmLeft / kmPerDay).ceil();
        if (daysFromKm < daysLeft) {
          soonDays = daysFromKm;
        } else {
          soonKm = (daysLeft * kmPerDay).round();
        }
      }
    }
    return TaskDueInfo(
      task: t,
      kmLeft: soonKm,
      daysLeft: soonDays,
      overdue: (soonKm != null && soonKm <= 0) ||
          (soonDays != null && soonDays <= 0),
    );
  }

  // —— Documentos (1.13) ——

  Stream<List<VehicleDocument>> watchDocuments(int vehicleId) {
    return (_db.select(_db.vehicleDocuments)
          ..where(
            (d) =>
                d.vehicleId.equals(vehicleId) & d.archived.equals(false),
          )
          ..orderBy([(d) => OrderingTerm.asc(d.dueDate)]))
        .watch();
  }

  Future<List<VehicleDocument>> documentsDueWithin(int days) async {
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day).toUtc();
    final end = DateTime(today.year, today.month, today.day + days + 1).toUtc();
    return (_db.select(_db.vehicleDocuments)
          ..where(
            (d) =>
                d.archived.equals(false) &
                d.dueDate.isBiggerOrEqualValue(start) &
                d.dueDate.isSmallerThanValue(end),
          )
          ..orderBy([(d) => OrderingTerm.asc(d.dueDate)]))
        .get();
  }

  Future<List<VehicleDocument>> allOpenDocuments() {
    return (_db.select(_db.vehicleDocuments)
          ..where((d) => d.archived.equals(false))
          ..orderBy([(d) => OrderingTerm.asc(d.dueDate)]))
        .get();
  }

  Future<int> addDocument({
    required int vehicleId,
    required String kind,
    required DateTime dueDate,
    String? title,
    int? costCents,
    String remindDays = '30,7,1',
    String? notes,
  }) {
    if (!_docKindOk(kind)) {
      throw ArgumentError('Tipo de documento no válido');
    }
    return _db.into(_db.vehicleDocuments).insert(
          VehicleDocumentsCompanion.insert(
            vehicleId: vehicleId,
            kind: kind,
            title: Value(title?.trim().isEmpty == true ? null : title?.trim()),
            dueDate: DateTime(dueDate.year, dueDate.month, dueDate.day).toUtc(),
            costCents: Value(costCents),
            remindDays: Value(_normalizeRemindDays(remindDays)),
            notes: Value(notes?.trim().isEmpty == true ? null : notes?.trim()),
          ),
        );
  }

  Future<void> archiveDocument(int id) async {
    await (_db.update(_db.vehicleDocuments)..where((d) => d.id.equals(id)))
        .write(const VehicleDocumentsCompanion(archived: Value(true)));
  }

  /// Renueva: actualiza vencimiento; si hay costo, crea el gasto.
  Future<void> renewDocument({
    required int documentId,
    required DateTime newDueDate,
    int? accountId,
    int? costCents,
  }) async {
    final doc = await (_db.select(_db.vehicleDocuments)
          ..where((d) => d.id.equals(documentId)))
        .getSingleOrNull();
    if (doc == null || doc.archived) {
      throw StateError('Ese documento ya no está.');
    }
    final v = await getVehicle(doc.vehicleId);
    if (v == null) throw StateError('Ese vehículo ya no está.');
    await _db.transaction(() async {
      if (costCents != null && costCents > 0) {
        if (accountId == null) {
          throw ArgumentError('Elige la cuenta con la que pagaste');
        }
        final cat = await _documentosCategoryId();
        await FinanceRepository(_db).addTransaction(
          accountId: accountId,
          kind: TxKinds.expense,
          amount: costCents,
          date: DateTime.now(),
          categoryId: cat,
          note: '${documentKindLabel(doc.kind)} · ${v.name}',
          spaceId: v.defaultSpaceId,
        );
      }
      await (_db.update(_db.vehicleDocuments)
            ..where((d) => d.id.equals(documentId)))
          .write(
        VehicleDocumentsCompanion(
          dueDate: Value(
            DateTime(newDueDate.year, newDueDate.month, newDueDate.day)
                .toUtc(),
          ),
          costCents: costCents != null ? Value(costCents) : const Value.absent(),
        ),
      );
    });
  }

  static bool _docKindOk(String k) => const {
        'soat',
        'inspeccion',
        'impuesto',
        'licencia',
        'seguro',
        'otro',
      }.contains(k);

  static String _normalizeRemindDays(String raw) {
    final parts = raw
        .split(RegExp(r'[,;\s]+'))
        .map((s) => int.tryParse(s.trim()))
        .whereType<int>()
        .where((d) => d > 0 && d <= 365)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));
    if (parts.isEmpty) return '30,7,1';
    return parts.join(',');
  }

  static List<int> parseRemindDays(String raw) {
    return _normalizeRemindDays(raw)
        .split(',')
        .map(int.parse)
        .toList();
  }

  Future<void> addManualOdometer({
    required int vehicleId,
    required int odometerKm,
    DateTime? date,
  }) async {
    final prev = await currentOdometerKm(vehicleId);
    if (odometerKm < prev) {
      throw StateError(
        'El kilometraje es menor que el anterior ($prev km). Revísalo.',
      );
    }
    final when = date ?? DateTime.now();
    await _db.into(_db.odometerReadings).insert(
          OdometerReadingsCompanion.insert(
            vehicleId: vehicleId,
            date: when.toUtc(),
            odometerKm: odometerKm,
            source: 'manual',
          ),
        );
  }

  /// Resumen del mes local: gasto, km, volumen, rendimiento si hay 2 llenos.
  Future<VehicleMonthStats> monthStats(int vehicleId, DateTime monthLocal) async {
    final start = DateTime(monthLocal.year, monthLocal.month, 1).toUtc();
    final end = DateTime(monthLocal.year, monthLocal.month + 1, 1).toUtc();
    final fills = await (_db.select(_db.fuelFills)
          ..where(
            (f) =>
                f.vehicleId.equals(vehicleId) &
                f.date.isBiggerOrEqualValue(start) &
                f.date.isSmallerThanValue(end),
          ))
        .get();
    var spend = 0;
    var volume = 0;
    for (final f in fills) {
      spend += f.totalCents;
      volume += f.volumeMilli;
    }
    final odoStart = await _odometerAtOrBefore(vehicleId, start);
    final odoEnd = await currentOdometerKm(vehicleId);
    final distance = (odoEnd - odoStart).clamp(0, 9999999);
    final economy = await tankToTankEconomy(vehicleId);
    final costPerKm = distance > 0 ? (spend / distance).round() : null;
    return VehicleMonthStats(
      spendCents: spend,
      volumeMilli: volume,
      distanceKm: distance,
      costPerKmCents: costPerKm,
      kmPerUnitE2: economy?.kmPerUnitE2,
    );
  }

  Future<int> _odometerAtOrBefore(int vehicleId, DateTime utc) async {
    final row = await (_db.select(_db.odometerReadings)
          ..where(
            (r) =>
                r.vehicleId.equals(vehicleId) &
                r.date.isSmallerThanValue(utc),
          )
          ..orderBy([(r) => OrderingTerm.desc(r.odometerKm)])
          ..limit(1))
        .getSingleOrNull();
    if (row != null) return row.odometerKm;
    final v = await getVehicle(vehicleId);
    return v?.initialOdometerKm ?? 0;
  }

  /// km por litro (o m³) ×100 entre los dos últimos tanques llenos.
  Future<TankEconomy?> tankToTankEconomy(int vehicleId) async {
    final fulls = await (_db.select(_db.fuelFills)
          ..where(
            (f) => f.vehicleId.equals(vehicleId) & f.fullTank.equals(true),
          )
          ..orderBy([
            (f) => OrderingTerm.desc(f.odometerKm),
            (f) => OrderingTerm.desc(f.id),
          ]))
        .get();
    if (fulls.length < 2) return null;
    final end = fulls[0];
    final start = fulls[1];
    final distance = end.odometerKm - start.odometerKm;
    if (distance <= 0) return null;
    final between = await (_db.select(_db.fuelFills)
          ..where(
            (f) =>
                f.vehicleId.equals(vehicleId) &
                f.odometerKm.isBiggerThanValue(start.odometerKm) &
                f.odometerKm.isSmallerOrEqualValue(end.odometerKm),
          ))
        .get();
    var volume = 0;
    for (final f in between) {
      volume += f.volumeMilli;
    }
    if (volume <= 0) return null;
    // km / (milli/1000) = km * 1000 / milli; ×100 for E2 → km*100000/milli
    final kmPerUnitE2 = (distance * 100000) ~/ volume;
    return TankEconomy(
      kmPerUnitE2: kmPerUnitE2,
      distanceKm: distance,
      volumeMilli: volume,
      fuelType: end.fuelType,
    );
  }

  static bool _fuelOk(String f) =>
      f == 'gasolina' || f == 'diesel' || f == 'gnv';
}

class VehicleMonthStats {
  const VehicleMonthStats({
    required this.spendCents,
    required this.volumeMilli,
    required this.distanceKm,
    this.costPerKmCents,
    this.kmPerUnitE2,
  });
  final int spendCents;
  final int volumeMilli;
  final int distanceKm;
  final int? costPerKmCents;

  /// km por unidad ×100 (null si faltan 2 tanques llenos).
  final int? kmPerUnitE2;
}

class TankEconomy {
  const TankEconomy({
    required this.kmPerUnitE2,
    required this.distanceKm,
    required this.volumeMilli,
    required this.fuelType,
  });
  final int kmPerUnitE2;
  final int distanceKm;
  final int volumeMilli;
  final String fuelType;
}

String fuelUnitLabel(String fuelType) => fuelType == 'gnv' ? 'm³' : 'L';

String fuelTypeLabel(String fuelType) => switch (fuelType) {
      'gasolina' => 'Gasolina',
      'diesel' => 'Diésel',
      'gnv' => 'GNV',
      _ => fuelType,
    };

/// Tipos de vehículo que el usuario elige al crear (kind + art juntos).
const vehicleTypeOptions = <({String id, String label, String kind, String artKey})>[
  (id: 'sedan', label: 'Sedán', kind: 'auto', artKey: 'sedan'),
  (id: 'hatch', label: 'Hatchback', kind: 'auto', artKey: 'hatch'),
  (id: 'suv', label: 'SUV / crossover', kind: 'suv', artKey: 'suv'),
  (id: 'pickup', label: 'Camioneta', kind: 'camioneta', artKey: 'pickup'),
  (id: 'moto', label: 'Moto', kind: 'moto', artKey: 'moto'),
  (id: 'otro', label: 'Otro', kind: 'otro', artKey: 'sedan'),
];

String vehicleKindLabel(String kind, {String? artKey}) {
  if (kind == 'moto') return 'Moto';
  if (kind == 'camioneta') return 'Camioneta';
  if (kind == 'suv') return 'SUV';
  if (kind == 'otro') return 'Otro';
  final art = artKey == null ? null : normalizeArtKey(artKey, kind: kind);
  return switch (art) {
    'hatch' => 'Hatchback',
    'suv' => 'SUV',
    'pickup' => 'Camioneta',
    'moto' => 'Moto',
    _ => 'Sedán',
  };
}

String vehicleTypeIdFor({required String kind, required String artKey}) {
  final art = normalizeArtKey(artKey, kind: kind);
  for (final o in vehicleTypeOptions) {
    if (o.kind == kind && o.artKey == art) return o.id;
  }
  if (kind == 'moto') return 'moto';
  if (kind == 'camioneta') return 'pickup';
  if (kind == 'suv') return 'suv';
  if (kind == 'otro') return 'otro';
  return art == 'hatch' ? 'hatch' : 'sedan';
}

/// Claves de ilustración disponibles.
const vehicleArtKeys = <String>['sedan', 'hatch', 'suv', 'pickup', 'moto'];

String vehicleArtLabel(String key) => switch (key) {
      'hatch' => 'Hatchback',
      'suv' => 'SUV',
      'pickup' => 'Camioneta',
      'moto' => 'Moto',
      _ => 'Sedán',
    };

String normalizeArtKey(String raw, {required String kind}) {
  if (kind == 'moto') return 'moto';
  final k = raw.trim().toLowerCase();
  if (vehicleArtKeys.contains(k) && k != 'moto') return k;
  if (kind == 'camioneta') return 'pickup';
  if (kind == 'suv') return 'suv';
  return 'sedan';
}

/// L o m³ por 100 km (×100) a partir de km/unidad ×100.
/// En Bolivia el tablero (Chery y la mayoría) suele mostrar L/100 km.
int? unitsPer100KmE2(int? kmPerUnitE2) {
  if (kmPerUnitE2 == null || kmPerUnitE2 <= 0) return null;
  return 1000000 ~/ kmPerUnitE2;
}

/// Texto corto del consumo al estilo tablero boliviano (L/100 km primero).
String formatBoardConsumption(int? kmPerUnitE2, String fuelType) {
  final per100 = unitsPer100KmE2(kmPerUnitE2);
  final unit = fuelUnitLabel(fuelType);
  if (per100 == null) return '—';
  // Una decimal, como en el tablero (ej. 7,6 L/100 km).
  final tenths = (per100 + 5) ~/ 10;
  final whole = tenths ~/ 10;
  final frac = tenths % 10;
  return '$whole,$frac $unit/100 km';
}

String formatKmPerUnit(int? kmPerUnitE2, String fuelType) {
  if (kmPerUnitE2 == null || kmPerUnitE2 <= 0) return '—';
  final unit = fuelUnitLabel(fuelType);
  final tenths = (kmPerUnitE2 + 5) ~/ 10;
  final whole = tenths ~/ 10;
  final frac = tenths % 10;
  return '$whole,$frac km/$unit';
}

String documentKindLabel(String kind) => switch (kind) {
      'soat' => 'SOAT',
      'inspeccion' => 'Inspección técnica',
      'impuesto' => 'Impuesto del vehículo',
      'licencia' => 'Licencia de conducir',
      'seguro' => 'Seguro',
      'otro' => 'Documento',
      _ => kind,
    };

class TaskDueInfo {
  const TaskDueInfo({
    required this.task,
    this.kmLeft,
    this.daysLeft,
    required this.overdue,
  });
  final MaintenanceTask task;
  final int? kmLeft;
  final int? daysLeft;
  final bool overdue;
}

/// milli → texto «14,37 L» o «12,50 m³».
String formatVolumeMilli(int milli, String fuelType) {
  final whole = milli ~/ 1000;
  final frac = (milli % 1000).toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
  final n = frac.isEmpty ? '$whole' : '$whole,$frac';
  return '$n ${fuelUnitLabel(fuelType)}';
}

/// «25,5» → 25500 · «8» → 8000. Sin double en el resultado.
int parseVolumeToMilli(String text) {
  var t = text.trim().replaceAll(' ', '').replaceAll('\u00a0', '');
  if (t.isEmpty) throw FormatException('Volumen vacío');
  final lastComma = t.lastIndexOf(',');
  final lastDot = t.lastIndexOf('.');
  String normalized;
  if (lastComma >= 0 && lastDot >= 0) {
    normalized = lastComma > lastDot
        ? t.replaceAll('.', '').replaceAll(',', '.')
        : t.replaceAll(',', '');
  } else if (lastComma >= 0) {
    normalized = t.replaceAll(',', '.');
  } else {
    normalized = t;
  }
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(normalized)) {
    throw FormatException('Volumen inválido');
  }
  final parts = normalized.split('.');
  final whole = int.parse(parts[0]);
  var frac = 0;
  if (parts.length > 1) {
    var dec = parts[1];
    if (dec.length > 3) {
      final fourth = int.parse(dec[3]);
      dec = dec.substring(0, 3);
      frac = int.parse(dec.padRight(3, '0'));
      if (fourth >= 5) frac += 1;
      if (frac >= 1000) {
        return (whole + 1) * 1000;
      }
    } else {
      frac = int.parse(dec.padRight(3, '0'));
    }
  }
  return whole * 1000 + frac;
}

int priceCentsPerUnit(int totalCents, int volumeMilli) {
  if (volumeMilli <= 0) return 0;
  return (totalCents * 1000) ~/ volumeMilli;
}
