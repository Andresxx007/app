import 'package:bitacora/app/locale.dart';
import 'package:bitacora/app/theme.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:bitacora/core/share/collection_message.dart';
import 'package:bitacora/core/share/text_share.dart';
import 'package:bitacora/features/compartir/collection_sheet.dart';
import 'package:bitacora/features/finanzas/data/loan_repository.dart';
import 'package:bitacora/features/finanzas/loan_providers.dart';
import 'package:bitacora/features/hoy/hoy_repository.dart';
import 'package:bitacora/features/hoy/hoy_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

class FakeSharer implements TextSharer {
  final shared = <String>[];

  @override
  Future<void> share(String text, {String? subject}) async => shared.add(text);
}

Loan loan({
  String direction = 'lent',
  String status = 'open',
  DateTime? due,
  int principal = 20000,
  String currency = 'BOB',
}) => Loan(
  id: 1,
  person: 'Ana',
  direction: direction,
  currency: currency,
  principal: principal,
  interestBps: 0,
  startDate: DateTime.utc(2026, 10, 12, 12),
  dueDate: due,
  status: status,
  note: null,
  sourceTransactionId: null,
);

LoanView view(Loan l, {int? remaining, DateTime? now}) {
  final at = now ?? DateTime(2026, 11, 25, 10);
  final rem = remaining ?? l.principal;
  return LoanView(
    loan: l,
    payments: const [],
    remaining: rem,
    paid: l.principal - rem,
    owed: l.principal,
    health: loanHealth(l, rem, at),
  );
}

void main() {
  setUpAll(() async => initializeDateFormatting('es_BO'));

  group('texto de cobro', () {
    test('usa el texto de la sección 6 con los datos del préstamo', () {
      expect(
        collectionMessage(
          person: 'Ana',
          cents: 20000,
          currency: 'BOB',
          date: DateTime(2026, 10, 12),
        ),
        'Hola Ana, te escribo para recordarte los Bs 200,00 que quedaron '
        'pendientes del 12 de octubre de 2026. ¿Cuándo puedes hacerme la '
        'transferencia? Gracias.',
      );
    });

    test('con miles y dólares', () {
      expect(
        collectionMessage(
          person: ' Luis ',
          cents: 315000,
          currency: 'BOB',
          date: DateTime(2026, 1, 3),
        ),
        contains('los Bs 3.150,00 que quedaron pendientes del 3 de enero'),
      );
      final usd = collectionMessage(
        person: 'Luis',
        cents: 5000,
        currency: 'USD',
        date: DateTime(2026, 1, 3),
      );
      expect(usd, contains('USD 50,00'));
      expect(usd.contains('\u00a0'), isFalse);
    });
  });

  group('cuándo se ofrece', () {
    final today = DateTime(2026, 11, 25, 10);
    test('prestado y vencido o por vencer: sí', () {
      expect(
        canRemindLoan(view(loan(due: DateTime.utc(2026, 11, 20)), now: today)),
        isTrue,
      );
      expect(
        canRemindLoan(view(loan(due: DateTime.utc(2026, 11, 28)), now: today)),
        isTrue,
      );
    });
    test('al día, sin fecha, debido por mí, cerrado o saldado: no', () {
      expect(
        canRemindLoan(view(loan(due: DateTime.utc(2027, 3, 1)), now: today)),
        isFalse,
      );
      expect(canRemindLoan(view(loan(), now: today)), isFalse);
      expect(
        canRemindLoan(
          view(
            loan(direction: 'borrowed', due: DateTime.utc(2026, 11, 20)),
            now: today,
          ),
        ),
        isFalse,
      );
      expect(
        canRemindLoan(
          view(loan(status: 'closed', due: DateTime.utc(2026, 11, 20))),
        ),
        isFalse,
      );
      expect(
        canRemindLoan(
          view(loan(due: DateTime.utc(2026, 11, 20)), remaining: 0),
        ),
        isFalse,
      );
    });
  });

  group('hoja de cobro', () {
    late FakeSharer sharer;
    setUp(() => sharer = FakeSharer());

    Future<void> pump(
      WidgetTester tester,
      Widget body, {
      double textScale = 1.0,
      Brightness brightness = Brightness.light,
      List overrides = const [],
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            textSharerProvider.overrideWithValue(sharer),
            ...overrides,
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
            home: Scaffold(body: body),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('abre el texto, se puede editar y solo se comparte al tocar', (
      tester,
    ) async {
      final v = view(loan(due: DateTime.utc(2026, 11, 20)));
      await pump(tester, RemindLoanButton(view: v), textScale: 1.6);
      await tester.tap(find.byKey(const ValueKey('recordar-whatsapp')));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('cobro-texto')),
      );
      expect(field.controller!.text, startsWith('Hola Ana, te escribo'));
      expect(field.controller!.text, contains('Bs 200,00'));
      expect(sharer.shared, isEmpty); // nada se envía solo

      await tester.enterText(
        find.byKey(const ValueKey('cobro-texto')),
        'Hola Ana, ¿me ayudas con los 200?',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('cobro-compartir')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cobro-compartir')));
      await tester.pumpAndSettle();
      expect(sharer.shared, ['Hola Ana, ¿me ayudas con los 200?']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('en oscuro y sin texto no comparte', (tester) async {
      final v = view(loan(due: DateTime.utc(2026, 11, 20)));
      await pump(
        tester,
        RemindLoanButton(view: v),
        brightness: Brightness.dark,
      );
      await tester.tap(find.byKey(const ValueKey('recordar-whatsapp')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('cobro-texto')), '   ');
      await tester.tap(find.byKey(const ValueKey('cobro-compartir')));
      await tester.pumpAndSettle();
      expect(sharer.shared, isEmpty);
    });

    HoyDue due(HoyDueKind kind, {required bool overdue}) => HoyDue(
      kind: kind,
      date: DateTime(2026, 11, 20),
      title: 'Ana',
      cents: 20000,
      currency: 'BOB',
      refId: 1,
      overdue: overdue,
    );

    testWidgets('en «Hoy» el cobro vencido tiene «Recordar»', (tester) async {
      final v = view(loan(due: DateTime.utc(2026, 11, 20)));
      await pump(
        tester,
        HoyDueRow(
          due: due(HoyDueKind.loanLent, overdue: true),
          today: DateTime(2026, 11, 25),
        ),
        overrides: [
          loanDetailProvider(1).overrideWith((ref) => Stream.value(v)),
        ],
      );
      expect(find.byKey(const ValueKey('hoy-recordar')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('hoy-recordar')));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cobro-texto')), findsOneWidget);
      expect(sharer.shared, isEmpty);
    });

    testWidgets('en «Hoy» lo que aún no venció o lo que debo no lo ofrece', (
      tester,
    ) async {
      await pump(
        tester,
        Column(
          children: [
            HoyDueRow(
              due: due(HoyDueKind.loanLent, overdue: false),
              today: DateTime(2026, 11, 19),
            ),
            HoyDueRow(
              due: due(HoyDueKind.loanBorrowed, overdue: true),
              today: DateTime(2026, 11, 25),
            ),
          ],
        ),
      );
      expect(find.byKey(const ValueKey('hoy-recordar')), findsNothing);
    });
  });
}
