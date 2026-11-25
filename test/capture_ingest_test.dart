import 'package:bitacora/core/capture/capture_inbox.dart';
import 'package:bitacora/core/capture/capture_models.dart';
import 'package:bitacora/core/db/database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'payment_extractor_test.dart' show loadSamples;
import 'support/fake_capture_channel.dart';

QueuedNotification note(
  String id,
  String text, {
  String title = 'Aviso',
  String package = 'com.banco.app',
  DateTime? time,
}) =>
    QueuedNotification(
      id: id,
      package: package,
      title: title,
      text: text,
      time: time ?? DateTime(2026, 11, 25, 10, 0, 5),
    );

void main() {
  late AppDatabase db;
  late FakeCaptureChannel channel;
  late CaptureInbox inbox;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    channel = FakeCaptureChannel(enabled: true, permission: true);
    inbox = CaptureInbox(db, channel);
  });

  tearDown(() async => db.close());

  Future<List<PendingEntry>> rows() => db.select(db.pendingEntries).get();

  test('procesa TODAS las muestras reales y vacía la cola', () async {
    final samples = loadSamples();
    var i = 0;
    for (final s in samples) {
      channel.queue.add(
        note('n${i++}', s.text, title: s.title, time: DateTime(2026, 11, 25, 10, i)),
      );
    }
    final created = await inbox.ingest();
    expect(created, samples.length);
    expect((await rows()).length, samples.length);
    expect(channel.queue, isEmpty);
    expect(channel.acked.length, samples.length);
    final r = (await rows()).first;
    expect(r.source, 'notification');
    expect(r.status, 'pending');
  });

  test('una notificación repetida no duplica (mismo minuto)', () async {
    channel.queue
      ..add(note('a', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.'))
      ..add(note('b', '  recibiste  BS 1,00 en la cuenta que termina en *0000. ',
          time: DateTime(2026, 11, 25, 10, 0, 40)));
    expect(await inbox.ingest(), 1);
    // Y si llega otra vez en una ingesta posterior:
    channel.queue.add(note('c', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.'));
    expect(await inbox.ingest(), 0);
    expect((await rows()).length, 1);
    expect(channel.queue, isEmpty);
  });

  test('el mismo texto en otro minuto sí es otro pago', () async {
    channel.queue
      ..add(note('a', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.'))
      ..add(note('b', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.',
          time: DateTime(2026, 11, 25, 10, 7)));
    expect(await inbox.ingest(), 2);
  });

  test('lo que no es un pago claro no crea propuesta, pero sale de la cola',
      () async {
    channel.queue
      ..add(note('a', 'Tu código de verificación es 483920'))
      ..add(note('b', 'Bs 50.00 en tu cuenta')); // sin dirección
    expect(await inbox.ingest(), 0);
    expect(await rows(), isEmpty);
    expect(channel.queue, isEmpty);
  });

  test('el texto original no queda en la base', () async {
    const secret = 'Recibiste un abono de PERSONA SECRETA por 1.00 bolivianos.';
    channel.queue.add(note('a', secret, title: 'Abono Recibido'));
    await inbox.ingest();
    final raw = await db.customSelect('SELECT * FROM pending_entries').get();
    final dump = raw.map((r) => r.data.values.join('|')).join('\n').toLowerCase();
    expect(dump.contains('recibiste'), isFalse);
    expect(dump.contains('abono recibido'), isFalse);
    expect(dump.contains('bolivianos'), isFalse);
    // Lo único legible es lo que el extractor entendió.
    expect(raw.single.data['counterparty'], 'PERSONA SECRETA');
    expect(raw.single.data['amount'], 100);
    // El dedupeKey es un hash, no texto.
    expect(raw.single.data['dedupe_key'], matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('con la captura apagada no procesa nada', () async {
    channel.enabled = false;
    channel.queue.add(note('a', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.'));
    expect(await inbox.ingest(), 0);
    expect(await rows(), isEmpty);
  });

  test('las propuestas llevan monto en centavos, moneda y dirección', () async {
    channel.queue.add(note('a', 'Recibiste Bs. 1.000,50 de ANA PEREZ.'));
    channel.queue.add(note('b', 'Pagaste Bs 15.50 a TIENDA DON PEPE',
        time: DateTime(2026, 11, 25, 11)));
    await inbox.ingest();
    final all = await rows();
    final inc = all.firstWhere((r) => r.kind == 'income');
    final exp = all.firstWhere((r) => r.kind == 'expense');
    expect(inc.amount, 100050);
    expect(inc.currency, 'BOB');
    expect(exp.amount, 1550);
    expect(exp.counterparty, 'TIENDA DON PEPE');
  });

  test('aprende: tras aceptar, el mismo comercio llega con categoría y cuenta',
      () async {
    final acc = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Banco', type: 'bank', currency: 'BOB'),
        );
    final cat = await db.into(db.categories).insert(
          CategoriesCompanion.insert(name: 'Comida', kind: 'expense'),
        );
    channel.queue.add(note('a', 'Pagaste Bs 15.50 a TIENDA DON PEPE'));
    await inbox.ingest();
    final first = (await rows()).single;
    expect(first.accountId, isNull);
    final txId = await inbox.accept(first.id, accountId: acc, categoryId: cat);
    final tx = await (db.select(db.transactions)..where((t) => t.id.equals(txId)))
        .getSingle();
    expect(tx.amount, 1550);
    expect(tx.kind, 'expense');
    expect(tx.accountId, acc);
    expect(tx.categoryId, cat);
    expect(tx.note, 'TIENDA DON PEPE');

    // Otro día, nombre con las palabras en otro orden.
    channel.queue.add(note('b', 'Pagaste Bs 20.00 a DON PEPE TIENDA',
        time: DateTime(2026, 11, 26, 9)));
    await inbox.ingest();
    final second = (await rows()).firstWhere((r) => r.status == 'pending');
    expect(second.accountId, acc);
    expect(second.categoryId, cat);
  });

  test('una regla con categoría de otro tipo no se aplica', () async {
    final acc = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Banco', type: 'bank', currency: 'BOB'),
        );
    final income = await db.into(db.categories).insert(
          CategoriesCompanion.insert(name: 'Sueldo', kind: 'income'),
        );
    await db.into(db.merchantRules).insert(
          MerchantRulesCompanion.insert(
            normalizedName: 'pepe tienda',
            categoryId: Value(income),
            accountId: Value(acc),
          ),
        );
    channel.queue.add(note('a', 'Pagaste Bs 15.50 a TIENDA PEPE'));
    await inbox.ingest();
    final r = (await rows()).single;
    expect(r.categoryId, isNull); // «Sueldo» no sirve para un gasto
    expect(r.accountId, acc);
  });

  test('descartar no crea ningún movimiento', () async {
    channel.queue.add(note('a', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.'));
    await inbox.ingest();
    final r = (await rows()).single;
    await inbox.dismiss(r.id);
    expect((await rows()).single.status, 'dismissed');
    expect(await db.select(db.transactions).get(), isEmpty);
    // Y una notificación igual no vuelve a proponerse.
    channel.queue.add(note('b', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.'));
    expect(await inbox.ingest(), 0);
  });

  test('no se puede aceptar dos veces ni con monto cero', () async {
    final acc = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Banco', type: 'bank', currency: 'BOB'),
        );
    channel.queue.add(note('a', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.'));
    await inbox.ingest();
    final r = (await rows()).single;
    await expectLater(inbox.accept(r.id, accountId: acc, amountCents: 0),
        throwsArgumentError);
    await inbox.accept(r.id, accountId: acc);
    await expectLater(inbox.accept(r.id, accountId: acc), throwsStateError);
    expect((await db.select(db.transactions).get()).length, 1);
  });

  test('aceptar con monto y cuenta editados', () async {
    final a1 = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Uno', type: 'bank', currency: 'BOB'),
        );
    final a2 = await db.into(db.accounts).insert(
          AccountsCompanion.insert(name: 'Dos', type: 'cash', currency: 'BOB'),
        );
    channel.queue.add(note('a', 'Recibiste Bs 1,00 en la cuenta que termina en *0000.'));
    await inbox.ingest();
    final r = (await rows()).single;
    final id = await inbox.accept(r.id,
        accountId: a2, amountCents: 2500, note: 'Venta de pan');
    final tx = await (db.select(db.transactions)..where((t) => t.id.equals(id)))
        .getSingle();
    expect(tx.amount, 2500);
    expect(tx.accountId, a2);
    expect(tx.accountId, isNot(a1));
    expect(tx.note, 'Venta de pan');
  });
}
