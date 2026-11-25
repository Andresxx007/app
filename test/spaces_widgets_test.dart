import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/espacios/espacios_screen.dart';
import 'package:bitacora/features/espacios/space_field.dart';
import 'package:bitacora/features/espacios/space_filter_bar.dart';
import 'package:bitacora/features/espacios/space_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    double textScale = 1.0,
    Brightness brightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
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
          home: screen,
        ),
      ),
    );
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('Espacios: solo Personal, sin menú de opciones', (tester) async {
    await pump(tester, const EspaciosScreen());
    expect(find.text('Personal'), findsOneWidget);
    expect(find.text('Espacio por defecto · Sin movimientos'), findsOneWidget);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    await unmount(tester);
    await db.close();
  });

  testWidgets('Espacios: crea uno y no deja repetir el nombre', (tester) async {
    await pump(tester, const EspaciosScreen(), textScale: 1.6);
    await tester.tap(find.text('Nuevo espacio'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pris Studio');
    await tester.tap(find.text('Guardar'));
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pris Studio'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Nuevo espacio'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'pris studio');
    await tester.tap(find.text('Guardar'));
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ya tienes un espacio con ese nombre.'), findsOneWidget);
    await unmount(tester);
    await db.close();
  });

  testWidgets('Selector y filtro aparecen solo con más de un espacio', (
    tester,
  ) async {
    await pump(
      tester,
      Scaffold(
        body: Column(
          children: [
            const SpaceFilterBar(),
            SpaceField(value: 1, onChanged: (_) {}),
          ],
        ),
      ),
    );
    expect(find.byType(ChoiceChip), findsNothing);
    await unmount(tester);

    await tester.runAsync(() => SpaceRepository(db).create('Fortis'));
    await pump(
      tester,
      Scaffold(
        body: Column(
          children: [
            const SpaceFilterBar(),
            SpaceField(value: 1, onChanged: (_) {}),
          ],
        ),
      ),
      textScale: 1.6,
      brightness: Brightness.dark,
    );
    expect(find.text('Todo'), findsOneWidget);
    expect(find.text('Fortis'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await unmount(tester);
    await db.close();
  });

  testWidgets('Eliminar un espacio pide confirmación', (tester) async {
    await SpaceRepository(db).create('Vacío');
    await pump(tester, const EspaciosScreen());
    Future<void> openDeleteDialog() async {
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
    }

    await openDeleteDialog();
    expect(find.text('Eliminar «Vacío»'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Vacío'), findsOneWidget);

    await openDeleteDialog();
    await tester.tap(find.byKey(const ValueKey('espacio-confirmar-eliminar')));
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Espacio eliminado'), findsOneWidget);
    expect(find.text('Vacío'), findsNothing);
    await unmount(tester);
    await db.close();
  });
}