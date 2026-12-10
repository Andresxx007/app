import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/money/quick_entry_parser.dart';
import 'package:bitacora/core/providers.dart';
import 'package:bitacora/features/finanzas/dictado/dictation_logic.dart';
import 'package:bitacora/features/finanzas/dictado/dictation_sheet.dart';
import 'package:bitacora/features/notas/notes_providers.dart';
import 'package:bitacora/features/notas/voice_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  const cash = DictationAccount(id: 1, name: 'Efectivo', type: 'cash', currency: 'BOB');
  const bank = DictationAccount(id: 2, name: 'BNB ahorro', type: 'bank', currency: 'BOB');
  const usd = DictationAccount(id: 3, name: 'Dólares', type: 'cash', currency: 'USD');
  const all = [cash, bank, usd];

  group('idioma del dictado', () {
    test('es_BO, luego es_MX, luego es_ES', () {
      expect(pickMoneyLocale(['en_US', 'es_ES', 'es_MX']), 'es_MX');
      expect(pickMoneyLocale(['es_ES', 'es-BO']), 'es-BO');
      expect(pickMoneyLocale(['es_ES', 'en_US']), 'es_ES');
    });

    test('sin ninguno de los tres: nulo (se avisa que no está disponible)', () {
      expect(pickMoneyLocale(['es_AR', 'en_US']), isNull);
      expect(pickMoneyLocale(const []), isNull);
    });
  });

  group('cuenta', () {
    test('«con efectivo» y «con QR»', () {
      expect(
        resolveDictationAccount(accounts: all, currency: 'BOB', hint: 'efectivo'),
        1,
      );
      expect(
        resolveDictationAccount(accounts: all, currency: 'BOB', hint: 'qr', lastUsedId: 1),
        2,
      );
    });

    test('sin pista: la última usada; sin historial: la primera en esa moneda', () {
      expect(resolveDictationAccount(accounts: all, currency: 'BOB', lastUsedId: 2), 2);
      expect(resolveDictationAccount(accounts: all, currency: 'USD'), 3);
      expect(resolveDictationAccount(accounts: const [], currency: 'BOB'), isNull);
    });
  });

  test('ayer y anteayer mueven la fecha', () {
    final now = DateTime(2026, 11, 25, 10);
    expect(dictationDate(now, 1), DateTime(2026, 11, 24, 10));
    expect(dictationDate(now, 2), DateTime(2026, 11, 23, 10));
  });

  test('categoría por nombre', () {
    const cats = [(10, 'Alquiler'), (11, 'Comida'), (12, 'Transporte')];
    expect(matchDictationCategory('alquiler', cats), 10);
    expect(matchDictationCategory('comida rapida', cats), 11);
    expect(matchDictationCategory('cine', cats), isNull);
  });

  test('matchTabByHint encuentra el fiado', () {
    const tabs = [(1, 'Doña Rosa'), (2, 'Carnicería'), (3, 'Mecánico')];
    expect(matchTabByHint('tienda de doña Rosa', tabs), 1);
    expect(matchTabByHint('carniceria', tabs), 2);
    expect(matchTabByHint('nada', tabs), isNull);
  });

  group('categoría por lo que se dijo', () {
    const base = [
      (1, 'Alimentación'),
      (2, 'Transporte'),
      (3, 'Servicios'),
      (4, 'Salud'),
      (5, 'Ocio'),
      (6, 'Educación'),
    ];

    test('palabras habituales eligen la categoría', () {
      expect(
        matchDictationCategory('taxi', base, transcript: 'gasté 15 en taxi'),
        2,
      );
      expect(
        matchDictationCategory('almuerzo', base, transcript: 'almuerzo 25'),
        1,
      );
      expect(
        matchDictationCategory(null, base, transcript: 'pagué la luz 120'),
        3,
      );
      expect(
        matchDictationCategory('farmacia', base, transcript: 'farmacia 40'),
        4,
      );
      expect(
        matchDictationCategory(null, base, transcript: '30 de pasajes'),
        2,
      );
    });

    test('solo elige si tienes una categoría con ese nombre', () {
      expect(
        matchDictationCategory(
          'taxi',
          const [(1, 'Comida')],
          transcript: 'gasté 15 en taxi',
        ),
        isNull,
      );
    });

    test('el nombre de tu categoría en la frase gana a las palabras habituales',
        () {
      expect(
        matchDictationCategory(
          null,
          const [(1, 'Alimentación'), (9, 'Mascotas')],
          transcript: 'comida para las mascotas 50',
        ),
        9,
      );
    });

    test('la que usaste antes con ese concepto manda', () {
      expect(
        matchDictationCategory(
          'taxi',
          base,
          transcript: 'gasté 15 en taxi',
          historyId: 5,
        ),
        5,
      );
      // Si esa categoría ya no existe, sigue con lo dicho.
      expect(
        matchDictationCategory(
          'taxi',
          base,
          transcript: 'gasté 15 en taxi',
          historyId: 99,
        ),
        2,
      );
    });

    test('nada que delate una categoría → sin categoría', () {
      expect(
        matchDictationCategory('cosas', base, transcript: 'gasté 10 en cosas'),
        isNull,
      );
    });
  });

  group('compra de dólares', () {
    test('«compré 100 dólares a 11,80» abre la transferencia llenada', () {
      final e = QuickEntryParser.parse('compré 100 dólares a 11,80');
      final p = dollarPurchasePrefill(entry: e, accounts: all, savedRateE4: 0, lastUsedId: 2);
      expect(p, isNotNull);
      expect(p!.fromId, 2);
      expect(p.toId, 3);
      expect(p.amountTo, 10000);
      expect(p.amountFrom, 118000);
      expect(p.rateE4, 118000);
    });

    test('sin tipo dicho usa el guardado, y no lo marca como dicho', () {
      final e = QuickEntryParser.parse('compré 100 dólares');
      final p = dollarPurchasePrefill(entry: e, accounts: all, savedRateE4: 69600);
      expect(p!.amountFrom, 69600);
      expect(p.rateE4, isNull);
    });

    test('sin cuenta en dólares: no hay transferencia', () {
      final e = QuickEntryParser.parse('compré 100 dólares a 11,80');
      expect(
        dollarPurchasePrefill(entry: e, accounts: const [cash, bank], savedRateE4: 0),
        isNull,
      );
    });
  });

  group('guardar desde la tarjeta', () {
    test('misma moneda: el monto tal cual', () {
      final r = prepareDictationSave(
        amountText: '1.500,50',
        currency: 'BOB',
        accountCurrency: 'BOB',
        rateText: '',
        concept: 'Alquiler',
        savedRateE4: 0,
        savedFxKind: 'official',
      );
      expect(r.save!.amount, 150050);
      expect(r.save!.note, 'Alquiler');
      expect(r.save!.fxRateE4, isNull);
    });

    test('USD en cuenta de bolivianos: convierte y lo anota', () {
      final r = prepareDictationSave(
        amountText: '20',
        currency: 'USD',
        accountCurrency: 'BOB',
        rateText: '11,80',
        concept: 'Cena',
        savedRateE4: 69600,
        savedFxKind: 'official',
      );
      expect(r.save!.amount, 23600);
      expect(r.save!.note, 'Cena · 20,00 USD a 11,80');
      expect(r.save!.fxRateE4, 118000);
      expect(r.save!.fxKind, 'manual');
    });

    test('sin monto o sin tipo de cambio: no guarda', () {
      expect(
        prepareDictationSave(
          amountText: '',
          currency: 'BOB',
          accountCurrency: 'BOB',
          rateText: '',
          concept: '',
          savedRateE4: 0,
          savedFxKind: 'official',
        ).error,
        'Escribe el monto.',
      );
      expect(
        prepareDictationSave(
          amountText: '20',
          currency: 'USD',
          accountCurrency: 'BOB',
          rateText: '',
          concept: '',
          savedRateE4: 0,
          savedFxKind: 'official',
        ).save,
        isNull,
      );
    });
  });

  test('préstamos abren el formulario llenado', () {
    final p = LoanPrefill.fromEntry(QuickEntryParser.parse('presté 300 a María'))!;
    expect(p.direction, 'lent');
    expect(p.person, 'Maria');
    expect(p.amountCents, 30000);
    expect(LoanPrefill.fromEntry(QuickEntryParser.parse('gasté 20 en pan')), isNull);
  });

  group('hoja de escucha', () {
    Future<String?> open(WidgetTester tester, VoiceService voice) async {
      String? result = 'sin cerrar';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [voiceServiceProvider.overrideWithValue(voice)],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            locale: appLocale,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async => result = await listenMoneyPhrase(context),
                  child: const Text('dictar'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('dictar'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('sin es_BO, es_MX ni es_ES: lo dice y no escucha', (tester) async {
      await open(tester, _FakeVoice(locales: ['en_US', 'es_AR']));
      expect(find.text(dictationNoSpanish), findsOneWidget);
      expect(find.text('Listo'), findsNothing);
      expect(find.text('Intentar de nuevo'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('escucha en es_MX y devuelve la frase al callar', (tester) async {
      final voice = _FakeVoice(locales: ['es_ES', 'es_MX'], heard: 'gasté 20 en pan');
      String? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [voiceServiceProvider.overrideWithValue(voice)],
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async => result = await listenMoneyPhrase(context),
                  child: const Text('dictar'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('dictar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(voice.usedLocale, 'es_MX');
      expect(voice.once, isTrue);
      expect(find.text('Te escucho…'), findsOneWidget);
      expect(find.text('gasté 20 en pan'), findsOneWidget);
      expect(tester.takeException(), isNull);
      voice.finishSpeaking();
      await tester.pumpAndSettle();
      expect(result, 'gasté 20 en pan');
    });

    testWidgets('si no oyó nada ofrece intentar de nuevo', (tester) async {
      final voice = _FakeVoice(locales: ['es_BO']);
      await open(tester, voice);
      voice.finishSpeaking();
      await tester.pumpAndSettle();
      expect(find.text('Intentar de nuevo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('tarjeta de confirmación', () {
    late AppDatabase db;
    late int cashId;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = AppDatabase(NativeDatabase.memory());
      cashId = await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              name: 'Efectivo',
              currency: 'BOB',
              type: 'cash',
              initialBalance: const Value(500000),
            ),
          );
    });

    tearDown(() => db.close());

    // Cada paso de drift necesita tiempo real y luego un pump para entregarse.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> openCard(WidgetTester tester, String phrase) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showDictationCard(
                    context,
                    entry: QuickEntryParser.parse(phrase),
                    transcript: phrase,
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp.router(
            routerConfig: router,
            theme: buildTheme(Brightness.light),
            locale: appLocale,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await settle(tester);
      await settle(tester);
    }

    Future<int> txCount() async => (await db.select(db.transactions).get()).length;

    Future<void> tapVisible(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pump();
      await tester.tap(find.text(label));
      await settle(tester);
    }

    testWidgets('«3 almuerzos de 25»: monto vacío, pide corregir y no guarda solo',
        (tester) async {
      await openCard(tester, '3 almuerzos de 25');
      expect(find.text(dictationAmbiguous), findsOneWidget);
      final amount = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const ValueKey('dictation-amount')),
          matching: find.byType(TextField),
        ),
      );
      expect(amount.controller!.text, isEmpty);

      await tapVisible(tester, 'Guardar');
      expect(find.text('Escribe el monto.'), findsOneWidget);
      expect(await tester.runAsync(txCount), 0);

      await tester.enterText(find.byKey(const ValueKey('dictation-amount')), '75');
      await tapVisible(tester, 'Guardar');
      final rows = await tester.runAsync(() => db.select(db.transactions).get());
      expect(rows, hasLength(1));
      expect(rows!.single.amount, 7500);
      expect(rows.single.accountId, cashId);
      expect(rows.single.kind, 'expense');
    });

    testWidgets('«Descartar» no guarda nada', (tester) async {
      await openCard(tester, 'gasté 20 en el mercado con efectivo');
      expect(find.text('Revisa antes de guardar'), findsOneWidget);
      await tapVisible(tester, 'Descartar');
      expect(find.text('Revisa antes de guardar'), findsNothing);
      expect(await tester.runAsync(txCount), 0);
    });

    testWidgets('frase completa: guarda con concepto y fecha de ayer', (tester) async {
      await openCard(tester, 'gasté 20 en el mercado ayer');
      await tapVisible(tester, 'Guardar');
      final rows = await tester.runAsync(() => db.select(db.transactions).get());
      expect(rows, hasLength(1));
      expect(rows!.single.amount, 2000);
      expect(rows.single.note, 'Mercado');
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      expect(rows.single.date.toLocal().day, yesterday.day);
    });

    Future<int> categoryId(String name) async {
      final row = await (db.select(db.categories)
            ..where((c) => c.name.equals(name)))
          .getSingle();
      return row.id;
    }

    testWidgets('«gasté 15 en taxi» elige Transporte y lo guarda', (tester) async {
      await openCard(tester, 'gasté 15 en taxi');
      expect(find.text('Transporte'), findsOneWidget);
      expect(
        find.text('Elegida por lo que dijiste. Puedes cambiarla.'),
        findsOneWidget,
      );
      await tapVisible(tester, 'Guardar');
      final rows = await tester.runAsync(() => db.select(db.transactions).get());
      expect(rows!.single.categoryId, await tester.runAsync(() => categoryId('Transporte')));
    });

    testWidgets('usa la categoría que diste antes a ese concepto', (tester) async {
      final salud = (await tester.runAsync(() => categoryId('Salud')))!;
      await tester.runAsync(
        () => db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                accountId: cashId,
                kind: 'expense',
                amount: 1000,
                date: DateTime.now().toUtc(),
                categoryId: Value(salud),
                note: const Value('Don pepe'),
              ),
            ),
      );
      await openCard(tester, 'gasté 10 en don pepe');
      expect(find.text('Salud'), findsOneWidget);
      await tapVisible(tester, 'Guardar');
      final rows = await tester.runAsync(
        () => (db.select(db.transactions)..where((t) => t.amount.equals(1000)))
            .get(),
      );
      expect(rows, hasLength(2));
      expect(rows!.every((r) => r.categoryId == salud), isTrue);
    });

    testWidgets('sin pistas: «Sin categoría» y se puede elegir a mano',
        (tester) async {
      await openCard(tester, 'gasté 10 en cosas');
      expect(find.text('Sin categoría'), findsOneWidget);
      await tester.ensureVisible(find.text('Sin categoría'));
      await tester.tap(find.text('Sin categoría'));
      await settle(tester);
      await tester.tap(find.text('Ocio').last);
      await settle(tester);
      await tapVisible(tester, 'Guardar');
      final rows = await tester.runAsync(() => db.select(db.transactions).get());
      expect(rows!.single.categoryId, await tester.runAsync(() => categoryId('Ocio')));
    });
  });
}

/// Reconocimiento de voz falso: sin micrófono ni plugin.
class _FakeVoice extends VoiceService {
  _FakeVoice({required this.locales, this.heard = ''});

  final List<String> locales;
  final String heard;
  String? usedLocale;
  bool once = false;
  bool _listening = false;
  void Function(String status)? _status;

  @override
  Future<bool> ensureReady() async => true;

  @override
  Future<List<String>> localeIds() async => locales;

  @override
  bool get isListening => _listening;

  @override
  Future<void> start({
    String seed = '',
    required void Function(String text) onText,
    void Function(double level)? onLevel,
    void Function(String status)? onStatus,
    String? localeId,
    bool once = false,
  }) async {
    usedLocale = localeId;
    this.once = once;
    _listening = true;
    _status = onStatus;
    if (heard.isNotEmpty) onText(heard);
  }

  void finishSpeaking() {
    _listening = false;
    _status?.call('done');
  }

  @override
  Future<String> stop() async {
    _listening = false;
    return heard;
  }

  @override
  Future<void> cancel() async => _listening = false;
}
