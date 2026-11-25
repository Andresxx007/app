import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/money.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/finanzas/cuenta_detail_screen.dart';
import 'package:bitacora/features/finanzas/data/budget_purchase_repository.dart';
import 'package:bitacora/features/finanzas/movimientos_list_screen.dart';
import 'package:bitacora/features/finanzas/resumen_screen.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Efectos de poner toda la app en español de Bolivia (`app/locale.dart`):
/// formatos de fecha, montos y selectores de fecha que antes fallaban.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Sin teléfono no hay almacenamiento seguro: canal vacío.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    // Igual que main.dart.
    await initializeDateFormatting('es_BO');
  });

  late AppDatabase db;
  late int accountId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    accountId = await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Efectivo',
            currency: 'BOB',
            type: 'cash',
            initialBalance: const Value(123456),
          ),
        );
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            accountId: accountId,
            kind: 'expense',
            amount: 150050,
            date: DateTime.now().toUtc(),
          ),
        );
  });

  Future<void> pumpApp(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          locale: appLocale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: screen,
        ),
      ),
    );
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> pickFirstOfMonth(WidgetTester tester, String chip) async {
    await tester.ensureVisible(find.text(chip));
    await tester.pumpAndSettle();
    await tester.tap(find.text(chip));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget,
        reason: 'el selector de fecha debe abrir sin error');
    await tester.tap(find.text('1').first);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(RegExp(r'^aceptar$', caseSensitive: false)));
    await tester.pumpAndSettle();
  }

  group('selectores de fecha', () {
    testWidgets('filtro «Desde» y «Hasta» de Movimientos abren y filtran', (tester) async {
      await pumpApp(tester, const MovimientosListScreen());
      await pickFirstOfMonth(tester, 'Desde');
      expect(find.textContaining('Desde 1 '), findsOneWidget);
      await pickFirstOfMonth(tester, 'Hasta');
      expect(find.textContaining('Hasta 1 '), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('filtro «Desde» y «Hasta» de Detalle de cuenta abren y filtran', (tester) async {
      await pumpApp(tester, CuentaDetailScreen(accountId: accountId));
      await tester.scrollUntilVisible(
        find.text('Desde'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await pickFirstOfMonth(tester, 'Desde');
      expect(find.textContaining('Desde 1 '), findsOneWidget);
      await pickFirstOfMonth(tester, 'Hasta');
      expect(find.textContaining('Hasta 1 '), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('filtro «Desde» y «Hasta» de Resumen abren y filtran', (tester) async {
      await pumpApp(tester, const ResumenScreen());
      await tester.scrollUntilVisible(
        find.text('Desde'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await pickFirstOfMonth(tester, 'Desde');
      expect(find.textContaining('Desde 1 '), findsOneWidget);
      await pickFirstOfMonth(tester, 'Hasta');
      expect(find.textContaining('Hasta 1 '), findsOneWidget);
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });

    testWidgets('el selector sale en español', (tester) async {
      await pumpApp(tester, const MovimientosListScreen());
      await tester.ensureVisible(find.text('Desde'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desde'));
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp('cancelar', caseSensitive: false)), findsOneWidget);
      expect(find.textContaining(RegExp('cancel', caseSensitive: false)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.textContaining(RegExp('cancelar', caseSensitive: false)));
      await tester.pumpAndSettle();
      await unmount(tester);
    });
  });

  group('formatos no cambian con el idioma de la app', () {
    testWidgets('Intl.defaultLocale sigue sin tocarse (nombres de respaldo y mes)', (tester) async {
      final before = Intl.defaultLocale;
      await pumpApp(tester, const MovimientosListScreen());
      expect(Intl.defaultLocale, before);
      // Estos patrones se usan para nombres de archivo y claves de mes: deben
      // salir siempre con dígitos latinos y sin depender del idioma.
      final d = DateTime(2026, 11, 5, 9, 7);
      expect(DateFormat('yyyy-MM-dd_HHmm').format(d), '2026-11-05_0907');
      expect(BudgetPurchaseRepository.monthKey(d), '2026-11');
      await unmount(tester);
    });

    test('fechas con es_BO ya inicializado no lanzan error', () {
      final d = DateTime(2026, 11, 24, 15, 30);
      expect(DateFormat("EEEE d 'de' MMMM", 'es_BO').format(d).toLowerCase(),
          'martes 24 de noviembre');
      expect(DateFormat('d MMM', 'es_BO').format(d), isNotEmpty);
      expect(DateFormat('MMMM yyyy', 'es_BO').format(d), isNotEmpty);
      expect(DateFormat.Hm('es_BO').format(d), '15:30');
    });

    test('montos: coma decimal y punto de miles', () {
      expect(Money.format(123456, 'BOB').replaceAll('\u00a0', ' ').trim(), '1.234,56 Bs');
      expect(Money.format(150050, 'USD').replaceAll('\u00a0', ' ').trim(), '1.500,50 USD');
      expect(Money.format(5, 'BOB').replaceAll('\u00a0', ' ').trim(), '0,05 Bs');
      expect(Money.formatRate(69600), '6,96');
    });

    test('formatDecimal: porcentajes y valores de gráficos con coma', () {
      expect(Money.formatDecimal(1234.5), '1.234,50');
      expect(Money.formatDecimal(12.5, digits: 1), '12,5');
      expect(Money.formatDecimal(-3.25, digits: 1).replaceAll('\u2212', '-'), anyOf('-3,3', '-3,2'));
      expect(Money.formatDecimal(5, digits: 0), '5');
      expect(Money.formatDecimal(2.5), '2,50');
    });

    testWidgets('montos en pantalla salen con coma y punto de miles', (tester) async {
      await pumpApp(tester, CuentaDetailScreen(accountId: accountId));
      // Saldo inicial 1.234,56 − gasto 1.500,50 = −265,94.
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
          .join('\n')
          .replaceAll('\u00a0', ' ');
      expect(texts, contains('1.500,50'));
      expect(RegExp(r'\d\.\d{2}\b(?!\d)').hasMatch(texts.replaceAll(RegExp(r'\d{1,3}(\.\d{3})+,\d{2}'), '')),
          isFalse,
          reason: 'no debe haber montos con punto decimal');
      expect(tester.takeException(), isNull);
      await unmount(tester);
    });
  });
}
