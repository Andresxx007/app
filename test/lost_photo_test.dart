// 1.10 B5: foto del recibo recuperada cuando Android cerró la app con la
// cámara abierta. Aquí se simula lo que `retrieveLostData` entrega; que el
// teléfono realmente lo entregue con HyperOS NO se puede probar en la PC.
import 'dart:io';

import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/finanzas/movimiento_form_screen.dart';
import 'package:bitacora/features/recibos/lost_photo.dart';
import 'package:bitacora/features/recibos/receipt_providers.dart';
import 'package:bitacora/features/recibos/receipt_repository.dart';
import 'package:bitacora/features/recibos/receipts_field.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/receipt_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    await initializeDateFormatting('es_BO');
  });

  late AppDatabase db;
  late Directory dir;
  late ReceiptRepository repo;
  late int txId;

  final photo = Uint8List.fromList(
    img.encodeJpg(
      img.Image(width: 160, height: 120)..clear(img.ColorRgb8(20, 120, 200)),
    ),
  );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dir = await Directory.systemTemp.createTemp('foto_perdida');
    repo = ReceiptRepository(db, cipher: FakeCipher(), baseDir: () async => dir);
    final acc = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Banco',
            currency: 'BOB',
            type: 'bank',
            initialBalance: const Value(100000),
          ),
        );
    txId = await FinanceRepository(db).addTransaction(
      accountId: acc,
      kind: 'expense',
      amount: 5000,
      date: DateTime(2026, 11, 25),
    );
  });

  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 60 && !done(); i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    required Future<Uint8List?> Function() lost,
    Widget? home,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // La tarjeta de cuenta del formulario se desborda con la fuente de prueba.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) =>
              home ??
              Consumer(
                builder: (context, ref, _) => Scaffold(
                  body: TextButton(
                    onPressed: () => recoverLostPhoto(context, ref),
                    child: const Text('ABRIR APP'),
                  ),
                ),
              ),
        ),
        GoRoute(
          path: '/movimientos/nuevo',
          builder: (_, _) => const MovimientoFormScreen(),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          receiptRepositoryProvider.overrideWithValue(repo),
          lostPhotoFetcherProvider.overrideWithValue(lost),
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
    await tester.runAsync(db.close);
    await tester.runAsync(() async {
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {}
    });
  }

  Future<int?> markedValue(WidgetTester tester) async {
    final p = await tester.runAsync(() => SharedPreferences.getInstance());
    return p!.getInt(lostPhotoPrefsKey);
  }

  testWidgets('foto de un movimiento existente: pregunta y la agrega a ese movimiento',
      (tester) async {
    SharedPreferences.setMockInitialValues({lostPhotoPrefsKey: txId});
    await pump(tester, lost: () async => photo);
    await tester.tap(find.text('ABRIR APP'));
    await settle(tester);

    expect(find.text('Recuperamos la foto que tomaste. ¿Agregarla al movimiento?'),
        findsOneWidget);
    expect(await markedValue(tester), isNull, reason: 'la nota se borra al preguntar');

    await tester.tap(find.byKey(const ValueKey('foto-agregar')));
    await until(tester, () => false == find.text('Foto agregada al movimiento.').evaluate().isEmpty);
    expect(find.text('Foto agregada al movimiento.'), findsOneWidget);
    final saved = (await tester.runAsync(() => repo.list(txId)))!;
    expect(saved.length, 1);
    await unmount(tester);
  });

  testWidgets('movimiento nuevo: abre el formulario con la foto lista para guardar',
      (tester) async {
    SharedPreferences.setMockInitialValues({lostPhotoPrefsKey: 0});
    await pump(tester, lost: () async => photo);
    await tester.tap(find.text('ABRIR APP'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('foto-agregar')));
    await settle(tester);
    await settle(tester);

    expect(find.byType(MovimientoFormScreen), findsOneWidget);
    // La foto aparece como pendiente (con su botón «Quitar»).
    final quitar = find.text('Quitar');
    await tester.scrollUntilVisible(quitar, 300,
        scrollable: find.byType(Scrollable).first);
    expect(quitar, findsOneWidget);
    await unmount(tester);
  });

  testWidgets('«Descartar» no guarda nada ni abre nada', (tester) async {
    SharedPreferences.setMockInitialValues({lostPhotoPrefsKey: txId});
    await pump(tester, lost: () async => photo);
    await tester.tap(find.text('ABRIR APP'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('foto-descartar')));
    await settle(tester);
    expect((await tester.runAsync(() => repo.list(txId)))!, isEmpty);
    expect(find.byType(MovimientoFormScreen), findsNothing);
    expect(find.text('Recuperamos la foto que tomaste. ¿Agregarla al movimiento?'),
        findsNothing);
    await unmount(tester);
  });

  testWidgets('sin foto perdida no pregunta nada y limpia la nota', (tester) async {
    SharedPreferences.setMockInitialValues({lostPhotoPrefsKey: txId});
    await pump(tester, lost: () async => null);
    await tester.tap(find.text('ABRIR APP'));
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(await markedValue(tester), isNull);
    await unmount(tester);
  });

  testWidgets('si el movimiento ya no existe, la foto va a uno nuevo',
      (tester) async {
    SharedPreferences.setMockInitialValues({lostPhotoPrefsKey: 9999});
    await pump(tester, lost: () async => photo);
    await tester.tap(find.text('ABRIR APP'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('foto-agregar')));
    await settle(tester);
    await settle(tester);
    expect(find.byType(MovimientoFormScreen), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('con 3 recibos ya guardados avisa y no agrega', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 3; i++) {
        await repo.attach(txId, photo);
      }
    });
    SharedPreferences.setMockInitialValues({lostPhotoPrefsKey: txId});
    await pump(tester, lost: () async => photo);
    await tester.tap(find.text('ABRIR APP'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('foto-agregar')));
    await until(tester, () => find.textContaining('ya tiene 3 recibos').evaluate().isNotEmpty);
    expect(find.textContaining('ya tiene 3 recibos'), findsOneWidget);
    expect((await tester.runAsync(() => repo.list(txId)))!.length, 3);
    await unmount(tester);
  });

  testWidgets('al abrir la cámara se anota el movimiento y al volver se borra',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    int? duringPick;
    final holder = <int?>[];
    Widget field() => Scaffold(
          body: SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) => ReceiptsField(
                transactionId: txId,
                pending: const [],
                onPendingChanged: (_) {},
              ),
            ),
          ),
        );
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          receiptRepositoryProvider.overrideWithValue(repo),
          receiptPickerProvider.overrideWithValue((ImageSource s) async {
            final p = await SharedPreferences.getInstance();
            duringPick = p.getInt(lostPhotoPrefsKey);
            holder.add(duringPick);
            return photo;
          }),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: field(),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('recibo-agregar')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('recibo-camara')));
    await until(tester, () => holder.isNotEmpty);
    for (var i = 0; i < 10; i++) {
      final n = (await tester.runAsync(() => repo.list(txId)))!.length;
      if (n > 0) break;
      await settle(tester);
    }
    expect(duringPick, txId, reason: 'mientras la cámara está abierta queda anotado');
    expect(await markedValue(tester), isNull, reason: 'al volver con la foto se borra');
    await unmount(tester);
  });
}
