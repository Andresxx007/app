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
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  // expense | income | transfer_out | transfer_in | loan_out | loan_in | invest_out | invest_in
  TextColumn get kind => text()();
  IntColumn get amount => integer()();
  DateTimeColumn get date => dateTime()();
  TextColumn get note => text().nullable()();
  IntColumn get loanId => integer().nullable().references(Loans, #id)();
  IntColumn get investmentId => integer().nullable().references(Investments, #id)();
  IntColumn get transferGroup => integer().nullable()();
  IntColumn get fxRateE4 => integer().nullable()();
  TextColumn get fxKind => text().nullable()(); // official | parallel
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

class PlannedPurchases extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get currency => text()();
  IntColumn get targetPrice => integer()();
  IntColumn get savedSoFar => integer().withDefault(const Constant(0))();
  DateTimeColumn get targetDate => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('planned'))();
}

/// Tipo de cambio propio. [kind]: official | parallel (FX dual desde Fase 1).
class ExchangeRates extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text().withDefault(const Constant('official'))();
  IntColumn get bobPerUsdE4 => integer()();
  DateTimeColumn get date => dateTime()();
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
  IntColumn get eventId => integer().nullable().references(Events, #id)();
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
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? openEncryptedExecutor());

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seed();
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
        },
      );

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
      // Tipos de cambio iniciales (6,96 oficial / 10,00 paralelo de ejemplo)
      final now = DateTime.now().toUtc();
      b.insertAll(exchangeRates, [
        ExchangeRatesCompanion.insert(
          kind: const Value('official'),
          bobPerUsdE4: 69600,
          date: now,
        ),
        ExchangeRatesCompanion.insert(
          kind: const Value('parallel'),
          bobPerUsdE4: 100000,
          date: now,
        ),
      ]);
    });
  }
}
