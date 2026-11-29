/// Bandeja «Por confirmar» (1.6b): ingesta de la cola cifrada, propuestas,
/// aceptar/descartar y reglas aprendidas. Todo local; sin red.
///
/// El texto original de la notificación NO se guarda: solo se conserva lo que
/// el extractor entendió (monto, moneda, dirección, contraparte) y un hash para
/// no proponer dos veces lo mismo.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/finanzas/data/finance_repository.dart';
import '../db/database.dart';
import 'capture_channel.dart';
import 'capture_models.dart';
import 'payment_extractor.dart';

/// Cuenta elegida para cada app marcada (se guarda en preferencias, no en la
/// base). Desactivar la captura la borra.
class CaptureAccountPrefs {
  const CaptureAccountPrefs();

  static const _prefix = 'capture_account_';

  Future<int?> accountFor(String package) async {
    final p = await SharedPreferences.getInstance();
    return p.getInt('$_prefix$package');
  }

  Future<void> set(String package, int? accountId) async {
    final p = await SharedPreferences.getInstance();
    if (accountId == null) {
      await p.remove('$_prefix$package');
    } else {
      await p.setInt('$_prefix$package', accountId);
    }
  }

  Future<Map<String, int>> all() async {
    final p = await SharedPreferences.getInstance();
    return {
      for (final k in p.getKeys())
        if (k.startsWith(_prefix) && p.getInt(k) != null)
          k.substring(_prefix.length): p.getInt(k)!,
    };
  }

  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    for (final k in p.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await p.remove(k);
    }
  }
}

/// Hash de «paquete + texto normalizado + minuto»: nunca el texto.
String captureDedupeKey({
  required String package,
  required String title,
  required String text,
  required DateTime time,
}) {
  final normalized = foldText('$title $text').replaceAll(RegExp(r'\s+'), ' ').trim();
  final minute = time.millisecondsSinceEpoch ~/ 60000;
  return sha256.convert(utf8.encode('$package|$normalized|$minute')).toString();
}

class CaptureInbox {
  CaptureInbox(
    this._db,
    this._channel, {
    CaptureAccountPrefs prefs = const CaptureAccountPrefs(),
    DateTime Function()? clock,
  })  : _prefs = prefs,
        _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final CaptureChannel _channel;
  final CaptureAccountPrefs _prefs;
  final DateTime Function() _clock;
  var _busy = false;

  // ---- Ingesta -----------------------------------------------------------

  /// Toma la cola cifrada, crea propuestas y la vacía. Devuelve cuántas
  /// propuestas nuevas salieron. Lo que no es un pago claro se descarta sin
  /// guardar nada.
  Future<int> ingest() async {
    if (_busy) return 0;
    _busy = true;
    try {
      final items = await _channel.peekQueue();
      if (items.isEmpty) return 0;
      var created = 0;
      final done = <String>[];
      for (final n in items) {
        try {
          final p = PaymentExtractor.extract(
            package: n.package,
            title: n.title,
            body: n.text,
          );
          if (p != null) {
            if (await _propose(n, p)) created++;
          }
          done.add(n.id);
        } catch (_) {
          // Una que falla (base ocupada, dato raro) se queda en la cola para
          // el próximo intento y no frena a las demás.
        }
      }
      await _channel.ackQueue(done);
      return created;
    } finally {
      _busy = false;
    }
  }

  Future<bool> _propose(QueuedNotification n, CapturedPayment p) async {
    final key = captureDedupeKey(
      package: n.package,
      title: n.title,
      text: n.text,
      time: n.time,
    );
    final exists = await (_db.select(_db.pendingEntries)
          ..where((e) => e.dedupeKey.equals(key)))
        .getSingleOrNull();
    if (exists != null) return false;

    final kind = p.isIncoming ? 'income' : 'expense';
    int? accountId = await _prefs.accountFor(n.package);
    int? categoryId;
    final name = p.counterparty;
    if (name != null) {
      final rule = await _ruleFor(name);
      if (rule != null) {
        accountId = rule.accountId ?? accountId;
        categoryId = await _validCategory(rule.categoryId, kind);
      }
    }
    accountId = await _validAccount(accountId);

    await _db.into(_db.pendingEntries).insert(
          PendingEntriesCompanion.insert(
            source: 'notification',
            kind: kind,
            amount: p.amountCents,
            currency: p.currency,
            occurredAt: n.time.millisecondsSinceEpoch > 0 ? n.time : _clock(),
            dedupeKey: key,
            createdAt: _clock(),
            counterparty: Value(name),
            accountId: Value(accountId),
            categoryId: Value(categoryId),
          ),
        );
    return true;
  }

  Future<MerchantRule?> _ruleFor(String name) {
    final norm = normalizeMerchant(name);
    if (norm.isEmpty) return Future.value(null);
    return (_db.select(_db.merchantRules)
          ..where((r) => r.normalizedName.equals(norm)))
        .getSingleOrNull();
  }

  Future<int?> _validCategory(int? id, String kind) async {
    if (id == null) return null;
    final c = await (_db.select(_db.categories)..where((c) => c.id.equals(id)))
        .getSingleOrNull();
    if (c == null || c.archived || c.kind != kind) return null;
    return id;
  }

  Future<int?> _validAccount(int? id) async {
    if (id == null) return null;
    final a = await (_db.select(_db.accounts)..where((a) => a.id.equals(id)))
        .getSingleOrNull();
    return (a == null || a.archived) ? null : id;
  }

  // ---- Lectura -----------------------------------------------------------

  Stream<List<PendingEntry>> watchPending() {
    return (_db.select(_db.pendingEntries)
          ..where((e) => e.status.equals('pending') & e.source.equals('notification'))
          ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
        .watch();
  }

  // ---- Decidir -----------------------------------------------------------

  /// Crea el movimiento y aprende el comercio. [accountId] es obligatorio:
  /// sin cuenta no hay dónde anotarlo.
  Future<int> accept(
    int entryId, {
    required int accountId,
    int? amountCents,
    int? categoryId,
    String? kind,
    String? note,
    DateTime? date,
  }) async {
    return _db.transaction(() async {
      final e = await (_db.select(_db.pendingEntries)
            ..where((x) => x.id.equals(entryId)))
          .getSingleOrNull();
      if (e == null || e.status != 'pending') {
        throw StateError('Esa propuesta ya no está pendiente.');
      }
      final cents = amountCents ?? e.amount;
      if (cents <= 0) throw ArgumentError('El monto debe ser mayor a 0');
      final k = kind ?? e.kind;
      final concept = (note ?? e.counterparty)?.trim();
      final txId = await FinanceRepository(_db).addTransaction(
        accountId: accountId,
        kind: k,
        amount: cents,
        date: date ?? e.occurredAt,
        categoryId: categoryId,
        note: (concept == null || concept.isEmpty) ? null : concept,
      );
      await (_db.update(_db.pendingEntries)..where((x) => x.id.equals(entryId)))
          .write(const PendingEntriesCompanion(status: Value('accepted')));
      await _learn(e.counterparty, categoryId, accountId);
      return txId;
    });
  }

  Future<void> dismiss(int entryId) {
    return (_db.update(_db.pendingEntries)..where((x) => x.id.equals(entryId)))
        .write(const PendingEntriesCompanion(status: Value('dismissed')));
  }

  /// Comercio → categoría y cuenta, para la próxima vez.
  Future<void> _learn(String? counterparty, int? categoryId, int accountId) async {
    if (counterparty == null) return;
    final norm = normalizeMerchant(counterparty);
    if (norm.isEmpty) return;
    final rule = await (_db.select(_db.merchantRules)
          ..where((r) => r.normalizedName.equals(norm)))
        .getSingleOrNull();
    if (rule == null) {
      await _db.into(_db.merchantRules).insert(
            MerchantRulesCompanion.insert(
              normalizedName: norm,
              categoryId: Value(categoryId),
              accountId: Value(accountId),
            ),
          );
    } else {
      await (_db.update(_db.merchantRules)..where((r) => r.id.equals(rule.id)))
          .write(
        MerchantRulesCompanion(
          categoryId: categoryId == null ? const Value.absent() : Value(categoryId),
          accountId: Value(accountId),
          hits: Value(rule.hits + 1),
        ),
      );
    }
  }

  /// Cambia la cuenta de una propuesta (la tarjeta la muestra al instante).
  Future<void> setAccount(int entryId, int? accountId) {
    return (_db.update(_db.pendingEntries)..where((x) => x.id.equals(entryId)))
        .write(PendingEntriesCompanion(accountId: Value(accountId)));
  }

  // ---- Apagar ------------------------------------------------------------

  /// Al desactivar la captura: borra las cuentas por app. (La cola y las marcas
  /// las borra el lado nativo.)
  Future<void> clearAppAccounts() => _prefs.clear();
}
