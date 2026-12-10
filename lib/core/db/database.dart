import 'package:drift/drift.dart';
import 'package:flutter/material.dart' show Icons, IconData;

import 'open_encrypted_database.dart';

part 'database.g.dart';

/// Cuentas: efectivo, banco, billetera. [bankCode] es etiqueta interna (bnb, yape…),
/// sin logos de bancos reales.
class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get type => text()(); // cash | bank | wallet
  TextColumn get currency => text()(); // BOB | USD
  TextColumn get bankCode => text().nullable()();
  TextColumn get lastFour => text().nullable()();
  /// Color ARGB de la tarjeta (solo cuentas personalizadas).
  IntColumn get cardColor => integer().nullable()();
  IntColumn get initialBalance => integer().withDefault(const Constant(0))();
  IntColumn get declaredBalance => integer().nullable()();
  DateTimeColumn get declaredAt => dateTime().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  /// Interés opcional (solo cuentas de banco). Nunca se activa solo.
  BoolColumn get yieldEnabled =>
      boolean().withDefault(const Constant(false))();

  /// Tasa anual en basis points (200 = 2,00 %). Nulo = sin definir.
  IntColumn get yieldRateBps => integer().nullable()();

  /// Retención sobre el interés, en basis points (1300 = 13 %).
  IntColumn get yieldTaxBps => integer().withDefault(const Constant(0))();
}

class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get kind => text()(); // expense | income
  /// codePoint de Material Icons (nullable = usar default por nombre).
  IntColumn get iconCode => integer().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();
  // expense | income | transfer_out | transfer_in | loan_out | loan_in | invest_out | invest_in
  TextColumn get kind => text()();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().nullable()();
  IntColumn get loanId =>
      integer().nullable().references(Loans, #id, onDelete: KeyAction.setNull)();
  IntColumn get investmentId => integer()
      .nullable()
      .references(Investments, #id, onDelete: KeyAction.setNull)();
  IntColumn get transferGroup => integer().nullable()();
  IntColumn get fxRateE4 => integer().nullable()();
  TextColumn get fxKind => text().nullable()(); // official | parallel

  /// Etiqueta de espacio (1.7). Por defecto «Personal» (id 1), así cualquier
  /// punto que inserte un movimiento sin elegir queda en Personal. Sin FK: SQLite
  /// no deja agregar una columna con REFERENCES y valor por defecto.
  IntColumn get spaceId =>
      integer().nullable().withDefault(const Constant(1))();
}

class Loans extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get person => text()();
  TextColumn get direction => text()(); // lent | borrowed
  TextColumn get currency => text()();
  IntColumn get principal => integer()();
  IntColumn get interestBps => integer().withDefault(const Constant(0))();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('open'))();
  TextColumn get note => text().nullable()();

  /// Gasto que se dividió y dio origen a este préstamo (1.8). Sin clave foránea
  /// a propósito: si el gasto se borra y luego se deshace, el vínculo vuelve solo.
  IntColumn get sourceTransactionId => integer().nullable()();
}

class LoanPayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get loanId => integer().references(Loans, #id)();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();
}

class Investments extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  /// simple | yield | crypto
  TextColumn get kind => text()();
  TextColumn get currency => text()();
  IntColumn get amountInvested => integer()();
  IntColumn get currentValue => integer()();
  TextColumn get symbol => text().nullable()();
  RealColumn get quantity => real().nullable()();
  /// Tasa en basis points (ej. 100 = 1%).
  IntColumn get interestBps => integer().withDefault(const Constant(0))();
  /// daily | monthly | null
  TextColumn get interestPeriod => text().nullable()();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get valueUpdatedAt => dateTime()();
  TextColumn get status => text().withDefault(const Constant('active'))();
}

class InvestmentValuations extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get investmentId => integer().references(Investments, #id)();
  IntColumn get value => integer()();
  DateTimeColumn get date => dateTime()();
}

/// Tipos de [PlannedPurchases.kind].
const plannedKindPurchase = 'purchase';
const plannedKindPiggy = 'piggy';

class PlannedPurchases extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get currency => text()();
  IntColumn get targetPrice => integer()();
  IntColumn get savedSoFar => integer().withDefault(const Constant(0))();
  DateTimeColumn get targetDate => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('planned'))();

  /// «Apartada» (1.7): reserva virtual, no mueve dinero ni crea movimientos.
  BoolColumn get reserved => boolean().withDefault(const Constant(false))();

  /// `purchase` = compra planificada; `piggy` = chanchito / alcancía.
  TextColumn get kind =>
      text().withDefault(const Constant(plannedKindPurchase))();
}

/// Tipo de cambio propio. [kind]: official | parallel (FX dual desde Fase 1).
/// [sourceLabel]: de dónde salió el valor (oficial | paralelo | otro).
class ExchangeRates extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text().withDefault(const Constant('official'))();
  IntColumn get bobPerUsdE4 => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get sourceLabel =>
      text().withDefault(const Constant('oficial'))();
}

class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  TextColumn get month => text()(); // '2026-11'
  TextColumn get currency => text()();
  IntColumn get limitAmount => integer()();
}

class Events extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  TextColumn get type => text()(); // event | task
  DateTimeColumn get start => dateTime()();
  DateTimeColumn get end => dateTime().nullable()();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  IntColumn get notifyMinutesBefore => integer().nullable()();
  BoolColumn get isImportant => boolean().withDefault(const Constant(false))();
  TextColumn get repeat => text().withDefault(const Constant('none'))();
  TextColumn get sourceType => text().nullable()(); // loan | purchase | note
  IntColumn get sourceId => integer().nullable()();
}

class Notes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get body => text()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get eventId => integer()
      .nullable()
      .references(Events, #id, onDelete: KeyAction.setNull)();
}

/// Pago o ingreso que se repite (alquiler, sueldo, internet, cuotas).
/// Nunca crea el movimiento solo: al llegar [nextDue] queda pendiente hasta que
/// el usuario lo registra, lo cambia o lo omite (1.5).
class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 80)();
  TextColumn get kind => text()(); // expense | income
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();

  /// Centavos, siempre en la moneda de la cuenta.
  IntColumn get amount => integer()();
  TextColumn get frequency => text()(); // weekly | biweekly | monthly
  IntColumn get dayOfMonth => integer().nullable()();
  IntColumn get weekday => integer().nullable()(); // 1..7 (lunes = 1)

  /// Próximo vencimiento: día local, guardado a medianoche local.
  DateTimeColumn get nextDue => dateTime()();
  DateTimeColumn get endDate => dateTime().nullable()();
  BoolColumn get remind => boolean().withDefault(const Constant(true))();
  BoolColumn get active => boolean().withDefault(const Constant(true))();
  IntColumn get spaceId =>
      integer().nullable().withDefault(const Constant(1))();
}

/// Espacio (1.7): etiqueta para separar «Personal» de un negocio, etc. Las
/// cuentas siguen siendo únicas; el espacio NO separa dinero. «Personal» es el
/// espacio con id 1: no se elimina ni se deja sin nombre.
class Spaces extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  IntColumn get colorValue => integer().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Lote de dólares (o USDT) del libro: una compra con su cambio de ese día.
class FxLots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get asset => text()(); // USD | USDT
  DateTimeColumn get date => dateTime()();
  IntColumn get qtyCents => integer()();
  IntColumn get remainingCents => integer()();

  /// Bs por unidad × 10.000. Nulo = «sin costo conocido» (saldo inicial).
  IntColumn get rateE4 => integer().nullable()();
  IntColumn get accountId => integer()
      .nullable()
      .references(Accounts, #id, onDelete: KeyAction.setNull)();
  TextColumn get note => text().nullable()();

  /// Transferencia que lo creó (si vino de una compra de dólares).
  IntColumn get transferGroup => integer().nullable()();
}

/// Venta (o gasto) en dólares que consumió [lotId] por FIFO.
class FxDisposals extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get lotId => integer().references(FxLots, #id)();
  DateTimeColumn get date => dateTime()();
  IntColumn get qtyCents => integer()();
  IntColumn get sellRateE4 => integer()();

  /// Costo en Bs de lo consumido; nulo si el lote no tiene costo conocido.
  IntColumn get costBobCents => integer().nullable()();
  IntColumn get proceedsBobCents => integer()();

  /// Transferencia que la originó, si la hubo.
  IntColumn get transferGroup => integer().nullable()();
}

/// Aporte a una meta (compra planificada), en la moneda de la meta.
class GoalContributions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get purchaseId => integer()
      .references(PlannedPurchases, #id, onDelete: KeyAction.cascade)();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();

  /// Gasto que descontó el aporte de una cuenta; nulo = aporte virtual.
  IntColumn get transactionId => integer()
      .nullable()
      .references(Transactions, #id, onDelete: KeyAction.setNull)();
}

/// Recibo (foto cifrada) de un movimiento. El archivo vive en la carpeta
/// privada de la app; aquí solo van la ruta relativa y el tamaño.
class Attachments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get transactionId => integer()
      .references(Transactions, #id, onDelete: KeyAction.cascade)();
  TextColumn get relativePath => text()();
  IntColumn get bytes => integer()();
  DateTimeColumn get createdAt => dateTime()();
}

/// Cuaderno de pasanaku (1.8). No mueve dinero ni garantiza nada: solo anota.
class PasanakuGroups extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
  TextColumn get currency => text()();

  /// Cuota por ronda y por persona, en centavos.
  IntColumn get quotaCents => integer()();

  /// weekly | biweekly | monthly
  TextColumn get frequency => text()();
  DateTimeColumn get startDate => dateTime()();
  IntColumn get participants => integer()();

  /// Ronda en la que me toca cobrar (1..participants).
  IntColumn get myTurn => integer()();

  /// Cuenta que se usa al confirmar pagos y cobros (opcional).
  IntColumn get accountId => integer()
      .nullable()
      .references(Accounts, #id, onDelete: KeyAction.setNull)();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
}

/// Una ronda del pasanaku: quién cobra, si pagué y si cobré.
class PasanakuRounds extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get groupId =>
      integer().references(PasanakuGroups, #id, onDelete: KeyAction.cascade)();
  IntColumn get roundNumber => integer()();
  DateTimeColumn get date => dateTime()();

  /// Quién cobra esta ronda; nulo = yo.
  TextColumn get collectorName => text().nullable()();
  BoolColumn get paid => boolean().withDefault(const Constant(false))();
  DateTimeColumn get paidAt => dateTime().nullable()();
  BoolColumn get collected => boolean().withDefault(const Constant(false))();
  DateTimeColumn get collectedAt => dateTime().nullable()();

  /// Movimiento creado al confirmar MI PAGO de la cuota (opcional).
  IntColumn get transactionId => integer()
      .nullable()
      .references(Transactions, #id, onDelete: KeyAction.setNull)();

  /// Movimiento creado al confirmar MI COBRO de la ronda (opcional).
  IntColumn get collectionTransactionId => integer()
      .nullable()
      .references(Transactions, #id, onDelete: KeyAction.setNull)();
}

/// Propuesta por confirmar (1.6). Nunca es un movimiento: solo pasa a
/// [Transactions] cuando el usuario la acepta. No guarda el texto original de
/// ninguna notificación; solo lo que se extrajo (monto, dirección, contraparte).
class PendingEntries extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// notification | recurring | interest | voice
  TextColumn get source => text()();
  TextColumn get kind => text()(); // expense | income

  /// Centavos enteros, en [currency].
  IntColumn get amount => integer()();
  TextColumn get currency => text()();
  TextColumn get counterparty => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  IntColumn get accountId => integer()
      .nullable()
      .references(Accounts, #id, onDelete: KeyAction.setNull)();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();
  IntColumn get recurringId => integer()
      .nullable()
      .references(RecurringRules, #id, onDelete: KeyAction.setNull)();

  /// Evita proponer dos veces lo mismo (hash, nunca el texto original).
  TextColumn get dedupeKey => text().unique()();

  /// pending | accepted | dismissed
  TextColumn get status => text().withDefault(const Constant('pending'))();
  DateTimeColumn get createdAt => dateTime()();
}

/// Comercios que el usuario ya categorizó (1.6): la próxima propuesta del mismo
/// nombre llega con categoría y cuenta sugeridas.
class MerchantRules extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Nombre normalizado (minúsculas, sin tildes, palabras ordenadas).
  TextColumn get normalizedName => text().unique()();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();
  IntColumn get accountId => integer()
      .nullable()
      .references(Accounts, #id, onDelete: KeyAction.setNull)();
  IntColumn get hits => integer().withDefault(const Constant(1))();
}

/// Lista de compra / pendientes (1.11 Libreta).
class ShoppingLists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  IntColumn get spaceId => integer().nullable()();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();
  BoolColumn get showPrices => boolean().withDefault(const Constant(false))();
  BoolColumn get isTemplate => boolean().withDefault(const Constant(false))();

  /// open | done
  TextColumn get status => text().withDefault(const Constant('open'))();
  DateTimeColumn get createdAt => dateTime()();
}

class ListItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get listId => integer()
      .references(ShoppingLists, #id, onDelete: KeyAction.cascade)();

  /// Qué anotaste (no se llama `text`: choca con Table.text()).
  TextColumn get label => text().withLength(min: 1, max: 120)();
  RealColumn get qty => real().nullable()();
  TextColumn get unit => text().nullable()();
  IntColumn get estPriceCents => integer().nullable()();
  IntColumn get realPriceCents => integer().nullable()();
  BoolColumn get checked => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// Cuenta de fiado con una tienda o persona (1.11). Dirección owe = yo debo.
class OpenTabs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();

  /// owe | owed (v1 solo usa owe)
  TextColumn get direction => text().withDefault(const Constant('owe'))();

  /// 1–31; 0 = último día del mes.
  IntColumn get closingDay => integer().withDefault(const Constant(0))();
  IntColumn get limitCents => integer().nullable()();
  TextColumn get currency => text()();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();
  IntColumn get spaceId => integer().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

class TabEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get tabId =>
      integer().references(OpenTabs, #id, onDelete: KeyAction.cascade)();

  /// charge | payment
  TextColumn get kind => text()();
  DateTimeColumn get date => dateTime()();
  TextColumn get description => text().withLength(min: 0, max: 120)();
  IntColumn get amountCents => integer()();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();

  /// Gasto (tab_charge) o pago (tab_pay) ligado.
  IntColumn get transactionId => integer()
      .nullable()
      .references(Transactions, #id, onDelete: KeyAction.setNull)();
  IntColumn get attachmentId => integer()
      .nullable()
      .references(Attachments, #id, onDelete: KeyAction.setNull)();
}

/// Vehículo del Garaje (1.12).
class Vehicles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();

  /// auto | camioneta | moto | otro
  TextColumn get kind => text().withDefault(const Constant('auto'))();

  /// Ilustración: sedan | hatch | suv | pickup | moto
  TextColumn get artKey => text().withDefault(const Constant('sedan'))();

  /// gasolina | diesel | gnv
  TextColumn get fuelType => text()();
  IntColumn get initialOdometerKm =>
      integer().withDefault(const Constant(0))();
  IntColumn get tankCapacityMl => integer().nullable()();
  IntColumn get defaultSpaceId => integer().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Carga de combustible (1.12). volumeMilli: ml (L×1000) o m³×1000 (GNV).
class FuelFills extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId =>
      integer().references(Vehicles, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get date => dateTime()();
  IntColumn get odometerKm => integer()();
  IntColumn get volumeMilli => integer()();
  TextColumn get fuelType => text()();
  IntColumn get priceCentsPerUnit => integer()();
  IntColumn get totalCents => integer()();
  BoolColumn get fullTank => boolean().withDefault(const Constant(false))();
  TextColumn get station => text().nullable()();
  IntColumn get transactionId => integer()
      .nullable()
      .references(Transactions, #id, onDelete: KeyAction.setNull)();
  IntColumn get spaceId => integer().nullable()();
}

class OdometerReadings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId =>
      integer().references(Vehicles, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get date => dateTime()();
  IntColumn get odometerKm => integer()();

  /// fill | manual | service
  TextColumn get source => text()();
}

/// Tarea del plan de mantenimiento (1.13).
class MaintenanceTasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId =>
      integer().references(Vehicles, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  IntColumn get everyKm => integer().nullable()();
  IntColumn get everyMonths => integer().nullable()();
  DateTimeColumn get lastDoneDate => dateTime().nullable()();
  IntColumn get lastDoneKm => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Servicio realizado (1.13).
class ServiceRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId =>
      integer().references(Vehicles, #id, onDelete: KeyAction.cascade)();
  IntColumn get taskId => integer()
      .nullable()
      .references(MaintenanceTasks, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get date => dateTime()();
  IntColumn get odometerKm => integer()();
  IntColumn get costCents => integer()();
  TextColumn get shop => text().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get transactionId => integer()
      .nullable()
      .references(Transactions, #id, onDelete: KeyAction.setNull)();
  IntColumn get spaceId => integer().nullable()();
}

/// Documento con vencimiento (1.13).
class VehicleDocuments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get vehicleId =>
      integer().references(Vehicles, #id, onDelete: KeyAction.cascade)();

  /// soat | inspeccion | impuesto | licencia | seguro | otro
  TextColumn get kind => text()();
  TextColumn get title => text().nullable()();
  DateTimeColumn get dueDate => dateTime()();
  IntColumn get costCents => integer().nullable()();

  /// Días de aviso, separados por coma: «30,7,1».
  TextColumn get remindDays =>
      text().withDefault(const Constant('30,7,1'))();
  TextColumn get notes => text().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Plan del mes («Mi plata»): agenda virtual del sueldo. No mueve saldos.
class MonthPlans extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// `yyyy-MM` en hora local.
  TextColumn get month => text()();
  IntColumn get spaceId =>
      integer().nullable().withDefault(const Constant(1))();

  /// Ingresos ya recibidos este mes (centavos BOB).
  IntColumn get incomeReceivedCents =>
      integer().withDefault(const Constant(0))();

  /// Sobrante arrastrado del mes anterior.
  IntColumn get carryoverCents => integer().withDefault(const Constant(0))();

  /// simple | full
  TextColumn get mode => text().withDefault(const Constant('simple'))();

  /// open | closed
  TextColumn get status => text().withDefault(const Constant('open'))();
  DateTimeColumn get closedAt => dateTime().nullable()();
}

/// Sobre del plan: fijo, variable, ahorro o colchón. Montos en centavos BOB.
class PlanEnvelopes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get planId =>
      integer().references(MonthPlans, #id, onDelete: KeyAction.cascade)();

  /// fixed | variable | savings | buffer
  TextColumn get kind => text()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  IntColumn get categoryId => integer()
      .nullable()
      .references(Categories, #id, onDelete: KeyAction.setNull)();
  IntColumn get recurringRuleId => integer()
      .nullable()
      .references(RecurringRules, #id, onDelete: KeyAction.setNull)();

  /// Meta / chanchito (`planned_purchases.id`).
  IntColumn get savingsPocketId => integer().nullable()();
  IntColumn get plannedCents => integer()();

  /// carry | release al cerrar el mes.
  TextColumn get rollover => text().withDefault(const Constant('release'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// Plazo fijo (DPF) en Ahorros. La tasa la escribe el usuario.
class TermDeposits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get currency => text().withDefault(const Constant('BOB'))();
  IntColumn get capitalCents => integer()();

  /// Tasa anual en puntos básicos (200 = 2 %).
  IntColumn get rateBps => integer()();
  IntColumn get days => integer()();
  DateTimeColumn get startDate => dateTime()();
  IntColumn get accountId => integer()
      .nullable()
      .references(Accounts, #id, onDelete: KeyAction.setNull)();

  /// active | matured | closed
  TextColumn get status => text().withDefault(const Constant('active'))();
}

/// Grupo compartido por archivo (2.0, experimental). Las cuentas privadas no
/// entran aquí: solo un registro de eventos que crece y se intercambia cifrado.
class ShareGroups extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Identificador estable entre teléfonos (UUID).
  TextColumn get uuid => text().unique()();
  TextColumn get name => text().withLength(min: 1, max: 80)();

  /// Últimos 4 del código de invitación (solo pista; la clave vive en el Keystore).
  TextColumn get inviteHint => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Integrante de un grupo compartido (2.0).
class ShareGroupMembers extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get groupId =>
      integer().references(ShareGroups, #id, onDelete: KeyAction.cascade)();

  /// UUID del integrante (estable entre paquetes).
  TextColumn get memberUuid => text()();
  TextColumn get displayName => text().withLength(min: 1, max: 60)();
  BoolColumn get isSelf => boolean().withDefault(const Constant(false))();
  DateTimeColumn get joinedAt => dateTime()();
}

/// Evento del grupo (2.0): solo se agrega; editar/borrar es otro evento.
/// La fusión ignora [eventUuid] ya vistos → sin conflictos.
class ShareGroupEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get groupId =>
      integer().references(ShareGroups, #id, onDelete: KeyAction.cascade)();
  TextColumn get eventUuid => text()();
  TextColumn get authorUuid => text()();

  /// add_expense | edit_expense | delete_expense | settle | member_join
  TextColumn get kind => text()();
  TextColumn get payloadJson => text()();

  /// Hora del autor (UTC).
  DateTimeColumn get occurredAt => dateTime()();

  /// Cuándo llegó a este teléfono.
  DateTimeColumn get receivedAt => dateTime()();
}

@DriftDatabase(tables: [
  Accounts,
  Categories,
  Transactions,
  Loans,
  LoanPayments,
  Investments,
  InvestmentValuations,
  PlannedPurchases,
  ExchangeRates,
  Budgets,
  Events,
  Notes,
  RecurringRules,
  PendingEntries,
  MerchantRules,
  Spaces,
  FxLots,
  FxDisposals,
  GoalContributions,
  Attachments,
  PasanakuGroups,
  PasanakuRounds,
  ShareGroups,
  ShareGroupMembers,
  ShareGroupEvents,
  ShoppingLists,
  ListItems,
  OpenTabs,
  TabEntries,
  Vehicles,
  FuelFills,
  OdometerReadings,
  MaintenanceTasks,
  ServiceRecords,
  VehicleDocuments,
  MonthPlans,
  PlanEnvelopes,
  TermDeposits,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? openEncryptedExecutor());

  /// Única fuente de verdad para migraciones y validación de respaldos.
  static const int currentSchemaVersion = 17;

  /// Cuenta interna donde viven los `tab_charge` (no mueve saldo real).
  static const String systemTabBankCode = 'system_tab';

  /// «Personal»: el espacio base (id 1). No se elimina ni se renombra a vacío.
  static const int personalSpaceId = 1;
  static const String personalSpaceName = 'Personal';

  /// Valores de ejemplo que sembraban versiones anteriores (no eran reales).
  static const legacySeedOfficialE4 = 69600;
  static const legacySeedParallelE4 = 100000;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
          await customStatement(
            'CREATE INDEX IF NOT EXISTS idx_pending_status ON pending_entries(status, created_at)',
          );
          await _createIndexesV9();
          await _createIndexesV10();
          await _createIndexesV11();
          await _createIndexesV12();
          await _createIndexesV13();
          await _createIndexesV14();
          await _createIndexesV16();
          await _seed();
          await _ensureGarageCategories();
          await into(spaces).insert(
            SpacesCompanion.insert(name: personalSpaceName),
          );
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(accounts, accounts.cardColor);
          }
          if (from < 3) {
            await m.addColumn(investments, investments.interestBps);
            await m.addColumn(investments, investments.interestPeriod);
          }
          if (from < 4) {
            await m.addColumn(categories, categories.iconCode);
            await _backfillCategoryIcons();
          }
          if (from < 5) {
            await _scrubForeignKeyOrphans();
            await _createIndexes();
          }
          if (from < 6) {
            await _migrateTo6(m);
          }
          if (from < 7) {
            await _migrateTo7(m);
          }
          if (from < 8) {
            await _migrateTo8(m);
          }
          if (from < 9) {
            await _migrateTo9(m);
          }
          if (from < 10) {
            await _migrateTo10(m);
          }
          if (from < 11) {
            await _migrateTo11(m);
          }
          if (from < 12) {
            await _migrateTo12(m);
          }
          if (from < 13) {
            await _migrateTo13(m);
          }
          if (from < 14) {
            await _migrateTo14(m);
          }
          if (from < 15) {
            await _migrateTo15(m);
          }
          if (from < 16) {
            await _migrateTo16(m);
          }
          if (from < 17) {
            await _migrateTo17(m);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// 1.7 Dinero con sentido: espacios, libro de dólares, aportes a metas,
  /// recibos y «apartar». Siembra «Personal» y le asigna lo que ya existe.
  Future<void> _migrateTo9(Migrator m) async {
    await m.createTable(spaces);
    await m.createTable(fxLots);
    await m.createTable(fxDisposals);
    await m.createTable(goalContributions);
    await m.createTable(attachments);
    // Una tabla creada por una migración anterior en esta misma subida (p. ej.
    // recurring_rules al venir del esquema 6) ya trae la columna nueva.
    if (!await _hasColumn('transactions', 'space_id')) {
      await m.addColumn(transactions, transactions.spaceId);
    }
    if (!await _hasColumn('recurring_rules', 'space_id')) {
      await m.addColumn(recurringRules, recurringRules.spaceId);
    }
    if (!await _hasColumn('planned_purchases', 'reserved')) {
      await m.addColumn(plannedPurchases, plannedPurchases.reserved);
    }
    await customStatement(
      "INSERT INTO spaces (id, name, archived) VALUES ($personalSpaceId, '$personalSpaceName', 0)",
    );
    await customStatement(
      'UPDATE transactions SET space_id = $personalSpaceId',
    );
    await customStatement(
      'UPDATE recurring_rules SET space_id = $personalSpaceId',
    );
    await _createIndexesV9();
  }

  /// 1.8 Compartir: préstamos ligados a un gasto dividido y cuaderno de
  /// pasanaku. Solo agrega; no toca datos existentes.
  Future<void> _migrateTo10(Migrator m) async {
    final hasLoans = (await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='loans'",
    ).get()).isNotEmpty;
    if (!hasLoans) {
      await m.createTable(loans); // ya trae la columna nueva
    } else if (!await _hasColumn('loans', 'source_transaction_id')) {
      await m.addColumn(loans, loans.sourceTransactionId);
    }
    await m.createTable(pasanakuGroups);
    await m.createTable(pasanakuRounds);
    await _createIndexesV10();
  }

  Future<void> _createIndexesV10() async {
    const sql = [
      'CREATE INDEX IF NOT EXISTS idx_loans_source_tx ON loans(source_transaction_id)',
      'CREATE INDEX IF NOT EXISTS idx_pasanaku_rounds ON pasanaku_rounds(group_id, round_number)',
    ];
    for (final s in sql) {
      await customStatement(s);
    }
  }

  /// 2.0 Grupos por archivo: registro de eventos compartidos (sin cuentas privadas).
  Future<void> _migrateTo11(Migrator m) async {
    await m.createTable(shareGroups);
    await m.createTable(shareGroupMembers);
    await m.createTable(shareGroupEvents);
    await _createIndexesV11();
  }

  Future<void> _createIndexesV11() async {
    const sql = [
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_share_event_uuid '
          'ON share_group_events(group_id, event_uuid)',
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_share_member_uuid '
          'ON share_group_members(group_id, member_uuid)',
      'CREATE INDEX IF NOT EXISTS idx_share_events_group_time '
          'ON share_group_events(group_id, occurred_at)',
    ];
    for (final s in sql) {
      await customStatement(s);
    }
  }

  /// 1.11 Libreta: listas de compra y fiados.
  Future<void> _migrateTo12(Migrator m) async {
    await m.createTable(shoppingLists);
    await m.createTable(listItems);
    await m.createTable(openTabs);
    await m.createTable(tabEntries);
    await _createIndexesV12();
  }

  Future<void> _createIndexesV12() async {
    const sql = [
      'CREATE INDEX IF NOT EXISTS idx_list_items_list ON list_items(list_id, sort_order)',
      'CREATE INDEX IF NOT EXISTS idx_tab_entries_tab ON tab_entries(tab_id, date)',
      'CREATE INDEX IF NOT EXISTS idx_open_tabs_archived ON open_tabs(archived, name)',
    ];
    for (final s in sql) {
      await customStatement(s);
    }
  }

  /// 1.12 Garaje: vehículos y cargas de combustible.
  Future<void> _migrateTo13(Migrator m) async {
    await m.createTable(vehicles);
    await m.createTable(fuelFills);
    await m.createTable(odometerReadings);
    await _createIndexesV13();
    await _ensureGarageCategories();
  }

  Future<void> _createIndexesV13() async {
    const sql = [
      'CREATE INDEX IF NOT EXISTS idx_fuel_fills_vehicle ON fuel_fills(vehicle_id, date)',
      'CREATE INDEX IF NOT EXISTS idx_odo_vehicle ON odometer_readings(vehicle_id, date)',
      'CREATE INDEX IF NOT EXISTS idx_vehicles_archived ON vehicles(archived, name)',
    ];
    for (final s in sql) {
      await customStatement(s);
    }
  }

  Future<void> _ensureGarageCategories() async {
    final hasCats = (await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='categories'",
    ).get()).isNotEmpty;
    if (!hasCats) return;

    Future<void> ensure(String name, IconData icon) async {
      final existing = await (select(categories)
            ..where((c) => c.name.equals(name) & c.kind.equals('expense')))
          .getSingleOrNull();
      if (existing != null) return;
      await into(categories).insert(
        CategoriesCompanion.insert(
          name: name,
          kind: 'expense',
          iconCode: Value(icon.codePoint),
        ),
      );
    }

    await ensure('Combustible', Icons.local_gas_station_rounded);
    await ensure('Mantenimiento del auto', Icons.build_rounded);
    await ensure('Documentos del auto', Icons.badge_outlined);
  }

  /// 1.13 Garaje parte 2: mantenimiento y documentos.
  Future<void> _migrateTo14(Migrator m) async {
    await m.createTable(maintenanceTasks);
    await m.createTable(serviceRecords);
    await m.createTable(vehicleDocuments);
    await _createIndexesV14();
  }

  /// 2.0.4: ilustración elegible por vehículo.
  Future<void> _migrateTo15(Migrator m) async {
    if (!await _hasColumn('vehicles', 'art_key')) {
      await m.addColumn(vehicles, vehicles.artKey);
    }
    await customStatement(
      "UPDATE vehicles SET art_key = 'moto' WHERE kind = 'moto'",
    );
    await customStatement(
      "UPDATE vehicles SET art_key = 'pickup' "
      "WHERE kind = 'camioneta' AND (art_key IS NULL OR art_key = 'sedan')",
    );
  }

  /// Mi plata: plan del mes (sobres) y plazos fijos. Migra presupuestos del
  /// mes actual a sobres variables; no borra la tabla budgets.
  Future<void> _migrateTo16(Migrator m) async {
    await m.createTable(monthPlans);
    await m.createTable(planEnvelopes);
    await m.createTable(termDeposits);
    await _createIndexesV16();
  }

  /// Chanchito ≠ compra: columna kind en planned_purchases.
  Future<void> _migrateTo17(Migrator m) async {
    final hasTable = await customSelect(
      "SELECT 1 AS ok FROM sqlite_master "
      "WHERE type = 'table' AND name = 'planned_purchases' LIMIT 1",
    ).get();
    if (hasTable.isEmpty) return;
    if (!await _hasColumn('planned_purchases', 'kind')) {
      await m.addColumn(plannedPurchases, plannedPurchases.kind);
    }
  }

  Future<void> _createIndexesV16() async {
    const sql = [
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_month_plans_month_space '
          'ON month_plans(month, space_id)',
      'CREATE INDEX IF NOT EXISTS idx_plan_envelopes_plan '
          'ON plan_envelopes(plan_id, sort_order)',
      'CREATE INDEX IF NOT EXISTS idx_term_deposits_status '
          'ON term_deposits(status, start_date)',
    ];
    for (final s in sql) {
      await customStatement(s);
    }
  }

  Future<void> _createIndexesV14() async {
    const sql = [
      'CREATE INDEX IF NOT EXISTS idx_maint_tasks_vehicle '
          'ON maintenance_tasks(vehicle_id, archived, sort_order)',
      'CREATE INDEX IF NOT EXISTS idx_service_records_vehicle '
          'ON service_records(vehicle_id, date)',
      'CREATE INDEX IF NOT EXISTS idx_vehicle_docs_due '
          'ON vehicle_documents(archived, due_date)',
    ];
    for (final s in sql) {
      await customStatement(s);
    }
  }

  Future<bool> _hasColumn(String table, String column) async {
    final rows = await customSelect('PRAGMA table_info($table)').get();
    return rows.any((r) => r.read<String>('name') == column);
  }

  Future<void> _createIndexesV9() async {
    const sql = [
      'CREATE INDEX IF NOT EXISTS idx_tx_space_date ON transactions(space_id, date DESC)',
      'CREATE INDEX IF NOT EXISTS idx_fxlots_asset ON fx_lots(asset, date)',
      'CREATE INDEX IF NOT EXISTS idx_fxdisp_lot ON fx_disposals(lot_id)',
      'CREATE INDEX IF NOT EXISTS idx_goalc_purchase ON goal_contributions(purchase_id, date)',
      'CREATE INDEX IF NOT EXISTS idx_attach_tx ON attachments(transaction_id)',
    ];
    for (final s in sql) {
      await customStatement(s);
    }
  }

  /// 1.6 Captura automática: propuestas por confirmar y comercios aprendidos.
  /// Solo tablas nuevas; no toca datos existentes.
  Future<void> _migrateTo8(Migrator m) async {
    await m.createTable(pendingEntries);
    await m.createTable(merchantRules);
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_pending_status ON pending_entries(status, created_at)',
    );
  }

  /// 1.5 Hoy: pagos recurrentes. Solo tabla nueva; no toca datos existentes.
  Future<void> _migrateTo7(Migrator m) async {
    await m.createTable(recurringRules);
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_recurring_due ON recurring_rules(active, next_due)',
    );
  }

  /// 1.4 Confianza: interés opcional por cuenta y origen del tipo de cambio.
  Future<void> _migrateTo6(Migrator m) async {
    await m.addColumn(accounts, accounts.yieldEnabled);
    await m.addColumn(accounts, accounts.yieldRateBps);
    await m.addColumn(accounts, accounts.yieldTaxBps);
    // Las cuentas de banco ya generaban interés (2 % / 0,10 % y 13 % de
    // retención). Siguen con esos valores, ahora visibles y editables.
    await customStatement('''
UPDATE accounts
SET yield_enabled = 1,
    yield_rate_bps = CASE WHEN currency = 'USD' THEN 10 ELSE 200 END,
    yield_tax_bps = 1300
WHERE type = 'bank'
''');

    await m.addColumn(exchangeRates, exchangeRates.sourceLabel);
    await customStatement('''
UPDATE exchange_rates
SET source_label = CASE WHEN kind = 'parallel' THEN 'paralelo' ELSE 'oficial' END
''');
    // Quita los valores de ejemplo que nunca confirmó el usuario: una sola
    // fila por tipo y exactamente 6,96 / 10,00.
    final rows = await customSelect(
      'SELECT id, kind, bob_per_usd_e4 AS rate FROM exchange_rates',
    ).get();
    final official = rows.where((r) => r.read<String>('kind') == 'official');
    final parallel = rows.where((r) => r.read<String>('kind') == 'parallel');
    final onlySeeds = official.length <= 1 &&
        parallel.length <= 1 &&
        official.every(
          (r) => r.read<int>('rate') == legacySeedOfficialE4,
        ) &&
        parallel.every(
          (r) => r.read<int>('rate') == legacySeedParallelE4,
        );
    if (onlySeeds && rows.isNotEmpty) {
      await customStatement('DELETE FROM exchange_rates');
    }
  }

  Future<void> _createIndexes() async {
    const sql = [
      'CREATE INDEX IF NOT EXISTS idx_tx_account_date ON transactions(account_id, date DESC)',
      'CREATE INDEX IF NOT EXISTS idx_tx_date ON transactions(date DESC)',
      'CREATE INDEX IF NOT EXISTS idx_tx_category_date ON transactions(category_id, date)',
      'CREATE INDEX IF NOT EXISTS idx_tx_loan ON transactions(loan_id)',
      'CREATE INDEX IF NOT EXISTS idx_tx_transfer ON transactions(transfer_group)',
      'CREATE INDEX IF NOT EXISTS idx_loanpay_loan ON loan_payments(loan_id)',
      'CREATE INDEX IF NOT EXISTS idx_events_start ON events(start)',
      'CREATE INDEX IF NOT EXISTS idx_events_source ON events(source_type, source_id)',
      'CREATE INDEX IF NOT EXISTS idx_budgets_month ON budgets(month, category_id)',
      'CREATE INDEX IF NOT EXISTS idx_valuations_inv ON investment_valuations(investment_id, date)',
      'CREATE INDEX IF NOT EXISTS idx_recurring_due ON recurring_rules(active, next_due)',
    ];
    for (final s in sql) {
      await customStatement(s);
    }
  }

  /// Limpia huérfanos antes de activar `foreign_keys` en bases ya existentes.
  Future<void> _scrubForeignKeyOrphans() async {
    await customStatement('''
UPDATE transactions SET category_id = NULL
WHERE category_id IS NOT NULL
  AND category_id NOT IN (SELECT id FROM categories)
''');
    await customStatement('''
UPDATE transactions SET loan_id = NULL
WHERE loan_id IS NOT NULL
  AND loan_id NOT IN (SELECT id FROM loans)
''');
    await customStatement('''
UPDATE transactions SET investment_id = NULL
WHERE investment_id IS NOT NULL
  AND investment_id NOT IN (SELECT id FROM investments)
''');
    await customStatement('''
UPDATE notes SET event_id = NULL
WHERE event_id IS NOT NULL
  AND event_id NOT IN (SELECT id FROM events)
''');
    await customStatement('''
DELETE FROM loan_payments
WHERE loan_id NOT IN (SELECT id FROM loans)
   OR account_id NOT IN (SELECT id FROM accounts)
''');
    await customStatement('''
DELETE FROM investment_valuations
WHERE investment_id NOT IN (SELECT id FROM investments)
''');
    await customStatement('''
DELETE FROM budgets
WHERE category_id NOT IN (SELECT id FROM categories)
''');
    await customStatement('''
DELETE FROM transactions
WHERE account_id NOT IN (SELECT id FROM accounts)
''');
  }

  Future<void> _backfillCategoryIcons() async {
    final pairs = <(String, IconData)>[
      ('Alimentación', Icons.restaurant_rounded),
      ('Transporte', Icons.directions_bus_rounded),
      ('Servicios', Icons.bolt_rounded),
      ('Salud', Icons.local_hospital_rounded),
      ('Ocio', Icons.sports_esports_rounded),
      ('Educación', Icons.school_rounded),
      ('Sueldo', Icons.work_rounded),
      ('Otros ingresos', Icons.attach_money_rounded),
    ];
    for (final p in pairs) {
      await (update(categories)..where((c) => c.name.equals(p.$1))).write(
        CategoriesCompanion(iconCode: Value(p.$2.codePoint)),
      );
    }
  }

  Future<void> _seed() async {
    await batch((b) {
      b.insertAll(categories, [
        CategoriesCompanion.insert(
          name: 'Alimentación',
          kind: 'expense',
          iconCode: Value(Icons.restaurant_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Transporte',
          kind: 'expense',
          iconCode: Value(Icons.directions_bus_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Servicios',
          kind: 'expense',
          iconCode: Value(Icons.bolt_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Salud',
          kind: 'expense',
          iconCode: Value(Icons.local_hospital_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Ocio',
          kind: 'expense',
          iconCode: Value(Icons.sports_esports_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Educación',
          kind: 'expense',
          iconCode: Value(Icons.school_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Combustible',
          kind: 'expense',
          iconCode: Value(Icons.local_gas_station_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Mantenimiento del auto',
          kind: 'expense',
          iconCode: Value(Icons.build_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Documentos del auto',
          kind: 'expense',
          iconCode: Value(Icons.badge_outlined.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Sueldo',
          kind: 'income',
          iconCode: Value(Icons.work_rounded.codePoint),
        ),
        CategoriesCompanion.insert(
          name: 'Otros ingresos',
          kind: 'income',
          iconCode: Value(Icons.attach_money_rounded.codePoint),
        ),
      ]);
      // Sin tipo de cambio por defecto: el primer uso pide un valor real.
    });
  }
}
