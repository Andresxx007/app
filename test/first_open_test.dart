import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/fx_service.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/core/security/biometric_service.dart';
import 'package:bitacora/features/finanzas/cuenta_form_screen.dart';
import 'package:bitacora/features/finanzas/fx_prompt.dart';
import 'package:bitacora/features/finanzas/resumen_screen.dart';
import 'package:bitacora/features/lock/register_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoBio extends BiometricService {
  @override
  Future<bool> available() async => false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    await initializeDateFormatting('es_BO');
  });

  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    fxPromptShownThisSession = false;
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> pump(WidgetTester tester, GoRouter router) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // La tarjeta de cuenta se desborda con la fuente de prueba (Ahem).
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          biometricServiceProvider.overrideWithValue(_NoBio()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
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

  GoRouter simple(Widget home) => GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => home),
          GoRoute(
            path: '/ajustes/tipo-cambio',
            builder: (_, _) => const Scaffold(body: Text('PANTALLA TIPO DE CAMBIO')),
          ),
        ],
      );

  testWidgets('registro: una línea dice qué es Bitácora', (tester) async {
    await pump(tester, simple(const RegisterScreen()));
    expect(
      find.text(
        'Bitácora guarda tus finanzas y tu agenda en este teléfono, cifradas. '
        'Sin cuenta ni internet.',
      ),
      findsOneWidget,
    );
    await unmount(tester);
  });

  group('primera cuenta en dólares', () {
    /// Abre el formulario como una pantalla apilada, igual que en la app.
    GoRouter stacked() => GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, _) => Scaffold(
                body: TextButton(
                  onPressed: () => context.push('/nueva'),
                  child: const Text('IR'),
                ),
              ),
            ),
            GoRoute(path: '/nueva', builder: (_, _) => const CuentaFormScreen()),
            GoRoute(
              path: '/ajustes/tipo-cambio',
              builder: (_, _) =>
                  const Scaffold(body: Text('PANTALLA TIPO DE CAMBIO')),
            ),
          ],
        );

    Future<void> createUsd(WidgetTester tester) async {
      await tester.tap(find.text('IR'));
      await settle(tester);
      await tester.tap(find.text('Dólares'));
      await tester.pump();
      final save = find.text('Guardar cuenta');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);
    }

    testWidgets('sin tipo de cambio: ofrece guardarlo y lleva a la pantalla',
        (tester) async {
      await pump(tester, stacked());
      await createUsd(tester);
      expect(find.text(fxPromptText), findsOneWidget);
      expect(
        fxPromptText,
        'Para ver tus dólares en bolivianos, guarda el tipo de cambio de hoy.',
      );
      await tester.tap(find.byKey(const Key('fx-prompt-guardar')));
      await settle(tester);
      expect(find.text('PANTALLA TIPO DE CAMBIO'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('«Más tarde» solo cierra el aviso', (tester) async {
      await pump(tester, stacked());
      await createUsd(tester);
      await tester.tap(find.text('Más tarde'));
      await settle(tester);
      expect(find.text('PANTALLA TIPO DE CAMBIO'), findsNothing);
      final accounts = (await tester.runAsync(() => db.select(db.accounts).get()))!;
      expect(accounts.single.currency, 'USD');
      await unmount(tester);
    });

    testWidgets('con tipo de cambio ya guardado no pregunta', (tester) async {
      await tester.runAsync(
        () => FxService(db).setRate(kind: 'official', bobPerUsdE4: 69600),
      );
      await pump(tester, stacked());
      await createUsd(tester);
      expect(find.text(fxPromptText), findsNothing);
      await unmount(tester);
    });

    testWidgets('una cuenta en bolivianos no pregunta', (tester) async {
      await pump(tester, stacked());
      await tester.tap(find.text('IR'));
      await settle(tester);
      final save = find.text('Guardar cuenta');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await settle(tester);
      expect(find.text(fxPromptText), findsNothing);
      await unmount(tester);
    });
  });

  group('primer gasto en Resumen', () {
    testWidgets('con cuenta y sin movimientos aparece; al registrar uno, desaparece',
        (tester) async {
      final acc = await tester.runAsync(
        () => db.into(db.accounts).insert(
              AccountsCompanion.insert(name: 'Efectivo', type: 'cash', currency: 'BOB'),
            ),
      ) as int;
      await pump(tester, simple(const ResumenScreen()));
      expect(
        find.text('Registra tu primer gasto. Puedes escribirlo o dictarlo.'),
        findsOneWidget,
      );

      await tester.runAsync(
        () => db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                accountId: acc,
                kind: 'expense',
                amount: 500,
                date: DateTime.now().toUtc(),
              ),
            ),
      );
      await settle(tester);
      expect(find.byKey(const Key('resumen-primer-gasto')), findsNothing);
      await unmount(tester);
    });

    testWidgets('sin ninguna cuenta no aparece (ahí va «Agregar cuenta»)',
        (tester) async {
      await pump(tester, simple(const ResumenScreen()));
      expect(find.byKey(const Key('resumen-primer-gasto')), findsNothing);
      expect(find.text('Aún no tienes cuentas'), findsOneWidget);
      await unmount(tester);
    });
  });

  testWidgets('acciones rápidas: Pasanaku y Mi plata, sin Recurrentes ni Reportes',
      (tester) async {
    await pump(tester, simple(const ResumenScreen()));
    final grid = find.ancestor(
      of: find.text('Pasanaku'),
      matching: find.byType(GridView),
    );
    expect(grid, findsOneWidget);
    for (final label in const [
      'Gasto',
      'Ingreso',
      'Transferir',
      'Cuentas',
      'Mi plata',
      'Invertir',
      'Pasanaku',
    ]) {
      expect(
        find.descendant(of: grid, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
    }
    expect(
      find.descendant(of: grid, matching: find.text('Recurrentes')),
      findsNothing,
    );
    expect(find.descendant(of: grid, matching: find.text('Reportes')), findsNothing);
    expect(find.descendant(of: grid, matching: find.text('Más')), findsNothing);
    await unmount(tester);
  });
}
