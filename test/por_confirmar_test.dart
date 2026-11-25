import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/capture/capture_providers.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/captura/por_confirmar_screen.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_capture_channel.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('es_BO');
  });

  late AppDatabase db;
  late FakeCaptureChannel channel;
  late int bob;
  late int usd;
  late int food;
  var seq = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    channel = FakeCaptureChannel(enabled: true, permission: true);
    bob = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Caja', type: 'cash', currency: 'BOB'),
        );
    usd = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Dólares', type: 'cash', currency: 'USD'),
        );
    food = await db.into(db.categories).insert(
          CategoriesCompanion.insert(name: 'Comida', kind: 'expense'),
        );
  });

  Future<int> entry({
    String kind = 'expense',
    int amount = 1550,
    String currency = 'BOB',
    String? who = 'TIENDA DON PEPE',
    int? accountId,
  }) {
    return db.into(db.pendingEntries).insert(
          PendingEntriesCompanion.insert(
            source: 'notification',
            kind: kind,
            amount: amount,
            currency: currency,
            occurredAt: DateTime(2026, 11, 25, 10),
            dedupeKey: 'k${seq++}',
            createdAt: DateTime(2026, 11, 25, 10),
            counterparty: Value(who),
            accountId: Value(accountId),
          ),
        );
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> pump(WidgetTester tester, Widget home, {double scale = 1}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => home),
        GoRoute(
          path: '/por-confirmar',
          builder: (_, _) => const PorConfirmarScreen(),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          captureChannelProvider.overrideWithValue(channel),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
            ),
            child: child!,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
  }

  Future<List<Transaction>> txs(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.transactions).get()))!;

  Future<List<PendingEntry>> entries(WidgetTester tester) async =>
      (await tester.runAsync(() => db.select(db.pendingEntries).get()))!;

  testWidgets('vacío: dice que no hay pagos y marca «Captura experimental»',
      (tester) async {
    await pump(tester, const PorConfirmarScreen());
    expect(find.text('No hay pagos por confirmar.'), findsOneWidget);
    expect(find.text('Captura experimental'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Aceptar crea el movimiento y aprende el comercio', (tester) async {
    final id = await tester.runAsync(() => entry(accountId: bob)) as int;
    await tester.runAsync(
      () => (db.update(db.pendingEntries)..where((e) => e.id.equals(id)))
          .write(PendingEntriesCompanion(categoryId: Value(food))),
    );
    await pump(tester, const PorConfirmarScreen());
    expect(find.text('TIENDA DON PEPE'), findsOneWidget);
    await tester.tap(find.byKey(Key('pc-aceptar-$id')));
    await settle(tester);

    final t = await txs(tester);
    expect(t.length, 1);
    expect(t.single.amount, 1550);
    expect(t.single.kind, 'expense');
    expect(t.single.accountId, bob);
    expect(t.single.categoryId, food);
    expect((await entries(tester)).single.status, 'accepted');
    final rules =
        (await tester.runAsync(() => db.select(db.merchantRules).get()))!;
    expect(rules.single.normalizedName, 'don pepe tienda');
    expect(rules.single.categoryId, food);
    expect(rules.single.accountId, bob);
    expect(find.text('No hay pagos por confirmar.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Descartar no crea ningún movimiento', (tester) async {
    final id = await tester.runAsync(() => entry(accountId: bob)) as int;
    await pump(tester, const PorConfirmarScreen());
    await tester.tap(find.byKey(Key('pc-descartar-$id')));
    await settle(tester);
    expect(await txs(tester), isEmpty);
    expect((await entries(tester)).single.status, 'dismissed');
    expect(find.text('No hay pagos por confirmar.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Editar cambia monto y cuenta antes de aceptar', (tester) async {
    final other = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Banco', type: 'bank', currency: 'BOB'),
        );
    final id =
        await tester.runAsync(() => entry(accountId: bob, kind: 'income')) as int;
    await pump(tester, const PorConfirmarScreen());
    await tester.tap(find.byKey(Key('pc-editar-$id')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('pc-monto')), '25,50');
    await tester.tap(find.byKey(const Key('pc-cuenta')));
    await settle(tester);
    await tester.tap(find.text('Banco (BOB)').last);
    await settle(tester);
    await tester.enterText(find.byKey(const Key('pc-concepto')), 'Venta de pan');
    await tester.tap(find.byKey(const Key('pc-guardar')));
    await settle(tester);

    final t = (await txs(tester)).single;
    expect(t.amount, 2550);
    expect(t.accountId, other);
    expect(t.kind, 'income');
    expect(t.note, 'Venta de pan');
    await unmount(tester);
  });

  testWidgets('sin cuenta, Aceptar abre el editor y pide elegirla', (tester) async {
    final id = await tester.runAsync(() => entry()) as int;
    await pump(tester, const PorConfirmarScreen());
    expect(find.textContaining('Sin cuenta'), findsOneWidget);
    await tester.tap(find.byKey(Key('pc-aceptar-$id')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('pc-guardar')));
    await settle(tester);
    expect(find.byKey(const Key('pc-error')), findsOneWidget);
    expect(await txs(tester), isEmpty);
    await unmount(tester);
  });

  testWidgets('aviso si el pago es en USD y la cuenta en Bs, y pide confirmar',
      (tester) async {
    final id = await tester
        .runAsync(() => entry(currency: 'USD', amount: 2000, accountId: bob)) as int;
    await pump(tester, const PorConfirmarScreen());
    expect(find.byKey(Key('pc-moneda-$id')), findsOneWidget);
    expect(
      find.textContaining('El aviso es en USD y la cuenta es en Bs'),
      findsWidgets,
    );
    await tester.tap(find.byKey(Key('pc-aceptar-$id')));
    await settle(tester);
    expect(find.byKey(const Key('pc-confirmar-moneda')), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await settle(tester);
    expect(await txs(tester), isEmpty); // no se aceptó
    await unmount(tester);
  });

  testWidgets('con cuenta en la misma moneda no hay aviso', (tester) async {
    final id = await tester
        .runAsync(() => entry(currency: 'USD', amount: 2000, accountId: usd)) as int;
    await pump(tester, const PorConfirmarScreen());
    expect(find.byKey(Key('pc-moneda-$id')), findsNothing);
    await unmount(tester);
  });

  testWidgets('la tarjeta de «Hoy» aparece solo si hay pendientes',
      (tester) async {
    await pump(tester, const Scaffold(body: PorConfirmarCard()));
    expect(find.byKey(const Key('hoy-por-confirmar')), findsNothing);
    await unmount(tester);

    await tester.runAsync(() => entry(accountId: bob));
    await tester.runAsync(() => entry(accountId: bob));
    await pump(tester, const Scaffold(body: PorConfirmarCard()));
    expect(find.text('2 pagos por confirmar'), findsOneWidget);
    await tester.tap(find.byKey(const Key('hoy-por-confirmar')));
    await settle(tester);
    expect(find.text('Por confirmar'), findsWidgets);
    expect(find.byType(PorConfirmarScreen), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('el interés mensual pasa por la bandeja y se registra al aceptar',
      (tester) async {
    final now = DateTime.now();
    final prev = DateTime(now.year, now.month - 2, 0); // fin del mes anterior al último cerrado
    final through =
        '${prev.year.toString().padLeft(4, '0')}-${prev.month.toString().padLeft(2, '0')}-${prev.day.toString().padLeft(2, '0')}';
    final bank = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'BNB',
            type: 'bank',
            currency: 'BOB',
            initialBalance: const Value(1000000),
            yieldEnabled: const Value(true),
            yieldRateBps: const Value(200),
            yieldTaxBps: const Value(1300),
          ),
        );
    SharedPreferences.setMockInitialValues({'bank_yield_through_$bank': through});

    await pump(tester, const PorConfirmarScreen());
    expect(find.byKey(Key('pc-interes-$bank')), findsOneWidget);
    // Nada entró solo.
    expect(
      (await txs(tester)).where((t) => t.note == 'Interés'),
      isEmpty,
    );
    await tester.tap(find.byKey(Key('pc-interes-aceptar-$bank')));
    await settle(tester);
    final interest = (await txs(tester)).where((t) => t.note == 'Interés').toList();
    expect(interest.length, 1);
    expect(interest.single.accountId, bank);
    expect(interest.single.kind, 'income');
    expect(interest.single.amount, greaterThan(0));
    await unmount(tester);
  });

  testWidgets('160 % de letra y oscuro: la tarjeta no desborda', (tester) async {
    await tester.runAsync(() => entry(accountId: bob));
    await pump(tester, const PorConfirmarScreen(), scale: 1.6);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Aceptar'));
    expect(tester.getSize(find.text('Aceptar')).height, greaterThan(0));
    await unmount(tester);
  });
}
