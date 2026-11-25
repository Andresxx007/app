import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/pasanaku.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/core/share/text_share.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/pasanaku/pasanaku_detail_screen.dart';
import 'package:bitacora/features/pasanaku/pasanaku_form_screen.dart';
import 'package:bitacora/features/pasanaku/pasanaku_list_screen.dart';
import 'package:bitacora/features/pasanaku/pasanaku_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Sharer implements TextSharer {
  final shared = <String>[];

  @override
  Future<void> share(String text, {String? subject}) async => shared.add(text);
}

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  late AppDatabase db;
  late FinanceRepository finance;
  late PasanakuRepository repo;
  late _Sharer sharer;
  late int accountId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    finance = FinanceRepository(db);
    repo = PasanakuRepository(db, finance);
    sharer = _Sharer();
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

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 250)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> pump(
    WidgetTester tester, {
    String at = '/cuenta/pasanaku',
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(
          path: '/cuenta/pasanaku',
          builder: (context, state) => const PasanakuListScreen(),
        ),
        GoRoute(
          path: '/cuenta/pasanaku/nuevo',
          builder: (context, state) => const PasanakuFormScreen(),
        ),
        GoRoute(
          path: '/cuenta/pasanaku/:id',
          builder: (context, state) => PasanakuDetailScreen(
            groupId: int.parse(state.pathParameters['id']!),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          textSharerProvider.overrideWithValue(sharer),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<PasanakuRound> firstRound(WidgetTester tester) async =>
      (await tester.runAsync(() => repo.watchRounds(1).first))!.first;

  Future<int> balance(WidgetTester tester) async =>
      (await tester.runAsync(() => finance.watchAccountBalances().first))!
          .single
          .balance;

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final f = find.byKey(ValueKey(key));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> fillForm(
    WidgetTester tester, {
    String name = 'Oficina',
    String quota = '100',
  }) async {
    await tester.enterText(find.byKey(const ValueKey('pasanaku-nombre')), name);
    await tester.ensureVisible(find.byKey(const ValueKey('pasanaku-cuota')));
    await tester.enterText(find.byKey(const ValueKey('pasanaku-cuota')), quota);
    await tester.pump();
  }

  Future<int> seedGroup({int people = 8, int turn = 3, int? account}) =>
      repo.createGroup(
        name: 'Oficina',
        currency: 'BOB',
        quotaCents: 10000,
        frequency: PasanakuFrequency.weekly,
        startDate: DateTime(2026, 12, 5),
        participants: people,
        myTurn: turn,
        accountId: account,
      );

  group('lista', () {
    testWidgets('sin pasanakus: aviso, estado vacío y una acción', (tester) async {
      await pump(tester);
      expect(
        find.text('Este cuaderno no mueve dinero ni garantiza que los demás paguen.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('pasanaku-vacio')), findsOneWidget);
      expect(find.text('Anotar mi pasanaku'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('con un pasanaku: próxima cuota y mi cobro', (tester) async {
      final id = await seedGroup(account: accountId);
      await pump(tester);
      expect(find.byKey(const ValueKey('pasanaku-vacio')), findsNothing);
      expect(find.text('Oficina'), findsOneWidget);
      expect(find.textContaining('8 personas · semanal · cuota Bs 100,00'), findsOneWidget);
      expect(find.textContaining('Te toca cobrar: ronda 3'), findsOneWidget);
      expect(find.textContaining('Bs 800,00'), findsOneWidget);
      expect(find.byKey(ValueKey('pasanaku-$id')), findsOneWidget);
      await unmount(tester);
    });
  });

  group('formulario', () {
    Future<void> openForm(WidgetTester tester, {double scale = 1}) async {
      await pump(tester, at: '/cuenta/pasanaku/nuevo', scale: scale);
    }

    testWidgets('con 12 personas crea el grupo y abre su detalle', (tester) async {
      await openForm(tester);
      await fillForm(tester);
      await tapKey(tester, 'pasanaku-personas-12');
      expect(find.byKey(const ValueKey('pasanaku-resumen')), findsOneWidget);
      expect(find.textContaining('Cobrarás Bs 1.200,00'), findsOneWidget);
      await tapKey(tester, 'pasanaku-guardar');
      await settle(tester);
      final g = await db.select(db.pasanakuGroups).getSingle();
      expect(g.participants, 12);
      expect(g.quotaCents, 10000);
      expect(g.myTurn, 1);
      expect(g.accountId, isNull);
      expect(await db.select(db.pasanakuRounds).get(), hasLength(12));
      // Ahora se ve el detalle.
      expect(find.text('Ronda 12 · ', findRichText: true), findsNothing);
      expect(find.byKey(const ValueKey('pasanaku-cobro')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('«Otro número»: fuera de 2–30 no guarda; 7 sí', (tester) async {
      await openForm(tester);
      await fillForm(tester);
      await tapKey(tester, 'pasanaku-personas-otro');
      await tester.enterText(find.byKey(const ValueKey('pasanaku-otro')), '1');
      await tester.pump();
      expect(find.text('Escribe un número de 2 a 30.'), findsOneWidget);
      await tapKey(tester, 'pasanaku-guardar');
      expect(find.text('Los participantes van de 2 a 30.'), findsOneWidget);
      expect(await db.select(db.pasanakuGroups).get(), isEmpty);

      await tester.enterText(find.byKey(const ValueKey('pasanaku-otro')), '31');
      await tester.pump();
      expect(find.text('Escribe un número de 2 a 30.'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('pasanaku-otro')), '7');
      await tester.pump();
      await tapKey(tester, 'pasanaku-guardar');
      await settle(tester);
      expect((await db.select(db.pasanakuGroups).getSingle()).participants, 7);
      await unmount(tester);
    });

    testWidgets('sin nombre o sin cuota lo pide', (tester) async {
      await openForm(tester);
      await tapKey(tester, 'pasanaku-guardar');
      expect(find.text('Ponle un nombre al pasanaku.'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('pasanaku-nombre')), 'X');
      await tester.pump();
      await tester.pumpAndSettle(const Duration(seconds: 5)); // cierra el aviso
      await tapKey(tester, 'pasanaku-guardar');
      expect(find.text('Escribe la cuota (mayor que cero).'), findsOneWidget);
      expect(await db.select(db.pasanakuGroups).get(), isEmpty);
      await unmount(tester);
    });

    testWidgets('letra al 160 % sin desbordes', (tester) async {
      await openForm(tester, scale: 1.6);
      await fillForm(tester, name: 'Pasanaku de la oficina de los jueves');
      await tapKey(tester, 'pasanaku-personas-otro');
      await tester.enterText(find.byKey(const ValueKey('pasanaku-otro')), '9');
      await tester.pump();
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });
  });

  group('detalle', () {
    Future<int> openDetail(WidgetTester tester, {int? account}) async {
      final id = await seedGroup(account: account);
      await pump(tester, at: '/cuenta/pasanaku/$id');
      return id;
    }

    testWidgets('muestra el aviso, las 8 rondas y mi cobro de Bs 800', (tester) async {
      await openDetail(tester);
      expect(
        find.text('Este cuaderno no mueve dinero ni garantiza que los demás paguen.'),
        findsOneWidget,
      );
      expect(find.textContaining('(ronda 3): Bs 800,00'), findsOneWidget);
      for (var n = 1; n <= 8; n++) {
        await tester.ensureVisible(find.byKey(ValueKey('ronda-recordar-$n')));
        expect(find.byKey(ValueKey('ronda-recordar-$n')), findsOneWidget);
      }
      // Solo mi ronda tiene «Cobré».
      expect(find.byKey(const ValueKey('ronda-cobrar-3')), findsOneWidget);
      expect(find.byKey(const ValueKey('ronda-cobrar-2')), findsNothing);
      await unmount(tester);
    });

    testWidgets('«Pagué mi cuota» con cuenta: anota el gasto si se deja marcado', (tester) async {
      await openDetail(tester, account: accountId);
      await tapKey(tester, 'ronda-pagar-1');
      expect(find.text('Confirmar tu cuota'), findsOneWidget);
      expect(find.text('Anotar el gasto en Caja'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pasanaku-confirmar')));
      await settle(tester);
      await tester.pumpAndSettle();
      final r1 = (await firstRound(tester));
      expect(r1.paid, isTrue);
      expect(r1.transactionId, isNotNull);
      expect(find.text('Cuota pagada ✓'), findsOneWidget);
      expect((await balance(tester)), 490000);
      await unmount(tester);
    });

    testWidgets('con la casilla desmarcada solo se anota en el cuaderno', (tester) async {
      await openDetail(tester, account: accountId);
      await tapKey(tester, 'ronda-pagar-1');
      await tester.tap(find.byKey(const ValueKey('pasanaku-anotar')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('pasanaku-confirmar')));
      await settle(tester);
      await tester.pumpAndSettle();
      final r1 = (await firstRound(tester));
      expect(r1.paid, isTrue);
      expect(r1.transactionId, isNull);
      expect((await balance(tester)), 500000);
      await unmount(tester);
    });

    testWidgets('sin cuenta lo dice y no anota nada', (tester) async {
      await openDetail(tester);
      await tapKey(tester, 'ronda-pagar-1');
      expect(
        find.text('Sin cuenta elegida, no se anota ningún movimiento.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('pasanaku-anotar')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pasanaku-confirmar')));
      await settle(tester);
      await tester.pumpAndSettle();
      expect((await firstRound(tester)).paid, isTrue);
      await unmount(tester);
    });

    testWidgets('cancelar no cambia nada', (tester) async {
      await openDetail(tester, account: accountId);
      await tapKey(tester, 'ronda-pagar-1');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect((await firstRound(tester)).paid, isFalse);
      await unmount(tester);
    });

    testWidgets('«Cobré» en mi turno anota Bs 800 y se puede deshacer', (tester) async {
      await openDetail(tester, account: accountId);
      await tapKey(tester, 'ronda-cobrar-3');
      expect(find.text('Cobraste Bs 800,00 en la ronda 3.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pasanaku-confirmar')));
      await settle(tester);
      await tester.pumpAndSettle();
      expect((await balance(tester)), 580000);
      expect(find.text('Cobrado ✓'), findsOneWidget);

      await tapKey(tester, 'ronda-deshacer-cobro-3');
      expect(
        find.text('También se borrará el movimiento que se anotó al confirmar.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('pasanaku-confirmar-deshacer')));
      await settle(tester);
      await tester.pumpAndSettle();
      expect((await balance(tester)), 500000);
      expect(find.byKey(const ValueKey('ronda-cobrar-3')), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('«Recordar» abre el texto editable y solo comparte al tocar', (tester) async {
      await openDetail(tester);
      await tapKey(tester, 'ronda-recordar-3');
      expect(find.byKey(const ValueKey('cobro-texto')), findsOneWidget);
      expect(sharer.shared, isEmpty);
      final field = tester.widget<TextField>(find.byKey(const ValueKey('cobro-texto')));
      expect(field.controller!.text, contains('me toca cobrar'));
      await tapKey(tester, 'cobro-compartir');
      expect(sharer.shared, hasLength(1));
      await unmount(tester);
    });

    testWidgets('eliminar pide confirmación y deja los movimientos', (tester) async {
      await openDetail(tester, account: accountId);
      await tapKey(tester, 'ronda-pagar-1');
      await tester.tap(find.byKey(const ValueKey('pasanaku-confirmar')));
      await settle(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('pasanaku-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('Eliminar este pasanaku'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pasanaku-confirmar-eliminar')));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(await db.select(db.pasanakuGroups).get(), isEmpty);
      expect(
        (await db.select(db.transactions).get()).where((t) => t.kind == 'expense'),
        hasLength(1),
      );
      await unmount(tester);
    });
  });
}
