import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;

import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/finanzas/data/finance_repository.dart';
import 'package:bitacora/features/recibos/receipt_providers.dart';
import 'package:bitacora/features/recibos/receipt_repository.dart';
import 'package:bitacora/features/recibos/receipt_viewer.dart';
import 'package:bitacora/features/recibos/receipts_field.dart';

import 'helpers/receipt_fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUpAll(() async => initializeDateFormatting('es_BO'));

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
    dir = await Directory.systemTemp.createTemp('recibos_ui');
    repo = ReceiptRepository(
      db,
      cipher: FakeCipher(),
      baseDir: () async => dir,
    );
    final acc = await db
        .into(db.accounts)
        .insert(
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

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Espera (hasta 8 s) a que pase lo esperado: hay hilos y archivos reales.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 80 && !done(); i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    double textScale = 1.0,
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          receiptRepositoryProvider.overrideWithValue(repo),
          receiptPickerProvider.overrideWithValue((ImageSource s) async => photo),
        ],
        child: MaterialApp(
          theme: buildTheme(brightness),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: home,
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
      if (await dir.exists()) await dir.delete(recursive: true);
    });
  }

  /// Un formulario mínimo que guarda la lista de fotos pendientes.
  Widget host({int? id}) => Scaffold(
    body: StatefulBuilder(
      builder: (context, setState) {
        return _Host(id: id);
      },
    ),
  );

  testWidgets('Movimiento nuevo: agregar y quitar una foto antes de guardar', (
    tester,
  ) async {
    await pump(tester, host(), textScale: 1.6);
    expect(find.text('Agregar recibo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('recibo-agregar')));
    await tester.pumpAndSettle();
    expect(find.text('Tomar foto'), findsOneWidget);
    expect(find.text('Elegir de la galería'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('recibo-camara')));
    await settle(tester);
    expect(find.text('Quitar'), findsOneWidget);
    await tester.tap(find.text('Quitar'));
    await tester.pump();
    expect(find.text('Quitar'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Con 3 fotos el botón avisa y no deja agregar más', (
    tester,
  ) async {
    await pump(tester, host());
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('recibo-agregar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('recibo-galeria')));
      await settle(tester);
    }
    expect(find.text('Quitar'), findsNWidgets(3));
    expect(find.text('Ya tiene 3 recibos'), findsOneWidget);
    final button = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('recibo-agregar')),
    );
    expect(button.onPressed, isNull);
    await unmount(tester);
  });

  testWidgets('Al editar, la foto se guarda en cuanto se agrega', (tester) async {
    await pump(tester, host(id: txId));
    await tester.tap(find.byKey(const ValueKey('recibo-agregar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recibo-camara')));
    await until(tester, () => find.byType(Image).evaluate().isNotEmpty);
    final rows = await tester.runAsync(() => repo.list(txId));
    expect(rows, hasLength(1));
    expect(find.byType(Image), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Visor: foto buena con Compartir y Eliminar, a 160 % y oscuro', (
    tester,
  ) async {
    final a = (await tester.runAsync(() => repo.attach(txId, photo)))!;
    await pump(
      tester,
      ReceiptViewerScreen(attachment: a),
      textScale: 1.6,
      brightness: Brightness.dark,
    );
    await until(
      tester,
      () => find.byKey(const ValueKey('recibo-compartir')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const ValueKey('recibo-compartir')), findsOneWidget);
    expect(find.byKey(const ValueKey('recibo-eliminar')), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Visor: un archivo manipulado muestra un mensaje claro', (
    tester,
  ) async {
    final a = (await tester.runAsync(() => repo.attach(txId, photo)))!;
    await tester.runAsync(() async {
      final f = File(p.join(dir.path, a.relativePath));
      final bytes = await f.readAsBytes();
      bytes[bytes.length ~/ 2] ^= 0xff;
      await f.writeAsBytes(bytes);
    });
    await pump(tester, ReceiptViewerScreen(attachment: a));
    await until(
      tester,
      () => find.byKey(const ValueKey('recibo-error')).evaluate().isNotEmpty,
    );
    final msg = tester.widget<Text>(find.byKey(const ValueKey('recibo-error')));
    expect(msg.data, contains('dañado'));
    expect(find.text('Eliminar recibo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('Visor: eliminar pide confirmación y borra el recibo', (
    tester,
  ) async {
    final a = (await tester.runAsync(() => repo.attach(txId, photo)))!;
    await pump(tester, ReceiptViewerScreen(attachment: a));
    await until(
      tester,
      () => find.byKey(const ValueKey('recibo-eliminar')).evaluate().isNotEmpty,
    );
    await tester.tap(find.byKey(const ValueKey('recibo-eliminar')));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar este recibo?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(() => repo.count()), 1);
    await tester.tap(find.byKey(const ValueKey('recibo-eliminar')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await settle(tester);
    expect(await tester.runAsync(() => repo.count()), 0);
    await unmount(tester);
  });
}

class _Host extends ConsumerStatefulWidget {
  const _Host({this.id});
  final int? id;

  @override
  ConsumerState<_Host> createState() => _HostState();
}

class _HostState extends ConsumerState<_Host> {
  List<Uint8List> pending = const [];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ReceiptsField(
          transactionId: widget.id,
          pending: pending,
          onPendingChanged: (l) => setState(() => pending = l),
        ),
      ],
    );
  }
}
