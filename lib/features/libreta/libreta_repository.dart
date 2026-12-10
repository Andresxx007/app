import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/money/money.dart';
import '../../core/money/tx_kinds.dart';
import '../finanzas/data/finance_repository.dart';

/// Listas y fiados (1.11).
class LibretaRepository {
  LibretaRepository(this._db);

  final AppDatabase _db;

  // —— Cuenta interna para cargos (no aparece en pickers) ——

  Future<int> _systemTabAccountId(String currency) async {
    final existing = await (_db.select(_db.accounts)
          ..where(
            (a) =>
                a.bankCode.equals(AppDatabase.systemTabBankCode) &
                a.currency.equals(currency),
          ))
        .getSingleOrNull();
    if (existing != null) return existing.id;
    return _db.into(_db.accounts).insert(
          AccountsCompanion.insert(
            name: 'Fiados (pendiente)',
            type: 'cash',
            currency: currency,
            bankCode: const Value(AppDatabase.systemTabBankCode),
            archived: const Value(true),
          ),
        );
  }

  // —— Listas ——

  Stream<List<ShoppingList>> watchLists({bool? templatesOnly}) {
    final q = _db.select(_db.shoppingLists);
    if (templatesOnly != null) {
      q.where((l) => l.isTemplate.equals(templatesOnly));
    }
    q.orderBy([(l) => OrderingTerm.desc(l.createdAt)]);
    return q.watch();
  }

  Future<int> createList({
    required String name,
    bool showPrices = false,
    bool isTemplate = false,
    int? categoryId,
    int? spaceId,
    DateTime Function()? clock,
  }) {
    final n = name.trim().isEmpty ? 'Lista sin nombre' : name.trim();
    return _db.into(_db.shoppingLists).insert(
          ShoppingListsCompanion.insert(
            name: n,
            showPrices: Value(showPrices),
            isTemplate: Value(isTemplate),
            categoryId: Value(categoryId),
            spaceId: Value(spaceId),
            createdAt: (clock ?? DateTime.now)().toUtc(),
          ),
        );
  }

  Future<void> renameList(int id, String name) async {
    final n = name.trim().isEmpty ? 'Lista sin nombre' : name.trim();
    await (_db.update(_db.shoppingLists)..where((l) => l.id.equals(id)))
        .write(ShoppingListsCompanion(name: Value(n)));
  }

  Future<void> setShowPrices(int id, bool show) {
    return (_db.update(_db.shoppingLists)..where((l) => l.id.equals(id)))
        .write(ShoppingListsCompanion(showPrices: Value(show)));
  }

  Future<void> deleteList(int id) {
    return (_db.delete(_db.shoppingLists)..where((l) => l.id.equals(id))).go();
  }

  Stream<List<ListItem>> watchItems(int listId) {
    return (_db.select(_db.listItems)
          ..where((i) => i.listId.equals(listId))
          ..orderBy([
            (i) => OrderingTerm.asc(i.checked),
            (i) => OrderingTerm.asc(i.sortOrder),
            (i) => OrderingTerm.asc(i.id),
          ]))
        .watch();
  }

  Future<int> addItem({
    required int listId,
    required String text,
    double? qty,
    String? unit,
    int? estPriceCents,
  }) async {
    final t = text.trim();
    if (t.isEmpty) throw ArgumentError('Escribe qué quieres anotar');
    final max = await (_db.selectOnly(_db.listItems)
          ..addColumns([_db.listItems.sortOrder.max()])
          ..where(_db.listItems.listId.equals(listId)))
        .getSingle();
    final next = (max.read(_db.listItems.sortOrder.max()) ?? -1) + 1;
    return _db.into(_db.listItems).insert(
          ListItemsCompanion.insert(
            listId: listId,
            label: t,
            qty: Value(qty),
            unit: Value(unit),
            estPriceCents: Value(estPriceCents),
            sortOrder: Value(next),
          ),
        );
  }

  Future<void> toggleItem(int itemId, bool checked) {
    return (_db.update(_db.listItems)..where((i) => i.id.equals(itemId)))
        .write(ListItemsCompanion(checked: Value(checked)));
  }

  Future<void> deleteItem(int itemId) {
    return (_db.delete(_db.listItems)..where((i) => i.id.equals(itemId))).go();
  }

  Future<void> setItemEstPrice(int itemId, int? estPriceCents) {
    return (_db.update(_db.listItems)..where((i) => i.id.equals(itemId)))
        .write(ListItemsCompanion(estPriceCents: Value(estPriceCents)));
  }

  Future<void> updateItem({
    required int itemId,
    required String label,
    double? qty,
    String? unit,
    int? estPriceCents,
    bool clearPrice = false,
  }) {
    final t = label.trim();
    if (t.isEmpty) throw ArgumentError('Escribe qué quieres anotar');
    return (_db.update(_db.listItems)..where((i) => i.id.equals(itemId)))
        .write(
          ListItemsCompanion(
            label: Value(t),
            qty: Value(qty),
            unit: Value(unit),
            estPriceCents: clearPrice
                ? const Value(null)
                : (estPriceCents == null
                    ? const Value.absent()
                    : Value(estPriceCents)),
          ),
        );
  }

  Future<void> markListAsTemplate(int listId, bool isTemplate) {
    return (_db.update(_db.shoppingLists)..where((l) => l.id.equals(listId)))
        .write(ShoppingListsCompanion(isTemplate: Value(isTemplate)));
  }

  /// Copia una plantilla (o lista) a una lista nueva abierta, sin marcas.
  Future<int> reuseAsNewList(int sourceListId, {DateTime Function()? clock}) async {
    final src = await (_db.select(_db.shoppingLists)
          ..where((l) => l.id.equals(sourceListId)))
        .getSingle();
    final items = await (_db.select(_db.listItems)
          ..where((i) => i.listId.equals(sourceListId)))
        .get();
    return _db.transaction(() async {
      final id = await createList(
        name: src.name,
        showPrices: src.showPrices,
        categoryId: src.categoryId,
        spaceId: src.spaceId,
        clock: clock,
      );
      for (final it in items) {
        await _db.into(_db.listItems).insert(
              ListItemsCompanion.insert(
                listId: id,
                label: it.label,
                qty: Value(it.qty),
                unit: Value(it.unit),
                estPriceCents: Value(it.estPriceCents),
                sortOrder: Value(it.sortOrder),
              ),
            );
      }
      return id;
    });
  }

  Future<void> markListDone(int listId) {
    return (_db.update(_db.shoppingLists)..where((l) => l.id.equals(listId)))
        .write(const ShoppingListsCompanion(status: Value('done')));
  }

  // —— Fiados ——

  Stream<List<OpenTab>> watchTabs({bool includeArchived = false}) {
    final q = _db.select(_db.openTabs)
      ..where((t) => t.direction.equals('owe'));
    if (!includeArchived) q.where((t) => t.archived.equals(false));
    q.orderBy([(t) => OrderingTerm.asc(t.name)]);
    return q.watch();
  }

  Future<OpenTab?> getTab(int id) {
    return (_db.select(_db.openTabs)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  Future<int> createTab({
    required String name,
    required String currency,
    int closingDay = 0,
    int? limitCents,
    int? categoryId,
    int? spaceId,
  }) {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError('Ponle nombre a la cuenta');
    return _db.into(_db.openTabs).insert(
          OpenTabsCompanion.insert(
            name: n,
            currency: currency,
            closingDay: Value(closingDay.clamp(0, 31)),
            limitCents: Value(limitCents),
            categoryId: Value(categoryId),
            spaceId: Value(spaceId),
          ),
        );
  }

  Future<void> updateTab({
    required int id,
    String? name,
    int? closingDay,
    int? limitCents,
    bool clearLimit = false,
  }) async {
    await (_db.update(_db.openTabs)..where((t) => t.id.equals(id))).write(
          OpenTabsCompanion(
            name: name == null ? const Value.absent() : Value(name.trim()),
            closingDay: closingDay == null
                ? const Value.absent()
                : Value(closingDay.clamp(0, 31)),
            limitCents: clearLimit
                ? const Value(null)
                : (limitCents == null
                    ? const Value.absent()
                    : Value(limitCents)),
          ),
        );
  }

  /// Borra el fiado y los movimientos/ligados (cargos y pagos).
  Future<void> deleteTab(int tabId) {
    return _db.transaction(() async {
      final entries = await (_db.select(_db.tabEntries)
            ..where((e) => e.tabId.equals(tabId)))
          .get();
      for (final e in entries) {
        final txId = e.transactionId;
        if (txId != null) {
          await (_db.delete(_db.transactions)..where((t) => t.id.equals(txId)))
              .go();
        }
      }
      await (_db.delete(_db.openTabs)..where((t) => t.id.equals(tabId))).go();
    });
  }

  Future<TabEntry?> getEntry(int entryId) {
    return (_db.select(_db.tabEntries)..where((e) => e.id.equals(entryId)))
        .getSingleOrNull();
  }

  /// Edita una anotación del fiado (texto y/o monto) y su movimiento ligado.
  Future<void> updateEntry({
    required int entryId,
    String? description,
    int? amountCents,
    DateTime? date,
  }) async {
    final e = await getEntry(entryId);
    if (e == null) throw StateError('Esa anotación ya no está.');
    if (amountCents != null && amountCents <= 0) {
      throw ArgumentError('El monto debe ser mayor a 0');
    }
    return _db.transaction(() async {
      final nextAmount = amountCents ?? e.amountCents;
      final nextDesc = description?.trim() ?? e.description;
      final nextDate = date?.toUtc() ?? e.date;
      await (_db.update(_db.tabEntries)..where((r) => r.id.equals(entryId)))
          .write(
            TabEntriesCompanion(
              description: Value(nextDesc),
              amountCents: Value(nextAmount),
              date: Value(nextDate),
            ),
          );
      final txId = e.transactionId;
      if (txId != null) {
        final tab = await getTab(e.tabId);
        final note = nextDesc.isEmpty
            ? (e.kind == 'charge'
                ? 'Fiado: ${tab?.name ?? ''}'
                : 'Pago fiado: ${tab?.name ?? ''}')
            : nextDesc;
        await (_db.update(_db.transactions)..where((t) => t.id.equals(txId)))
            .write(
              TransactionsCompanion(
                amount: Value(nextAmount),
                date: Value(nextDate),
                note: Value(note),
              ),
            );
      }
    });
  }

  /// Borra una anotación del fiado y el movimiento ligado (si existe).
  Future<void> deleteEntry(int entryId) {
    return _db.transaction(() async {
      final e = await getEntry(entryId);
      if (e == null) return;
      final txId = e.transactionId;
      if (txId != null) {
        await (_db.delete(_db.transactions)..where((t) => t.id.equals(txId)))
            .go();
      }
      await (_db.delete(_db.tabEntries)..where((r) => r.id.equals(entryId)))
          .go();
    });
  }

  Future<int> tabBalanceCents(int tabId) async {
    final rows = await (_db.select(_db.tabEntries)
          ..where((e) => e.tabId.equals(tabId)))
        .get();
    var bal = 0;
    for (final e in rows) {
      bal += e.kind == 'charge' ? e.amountCents : -e.amountCents;
    }
    return bal;
  }

  Stream<List<TabEntry>> watchEntries(int tabId) {
    return (_db.select(_db.tabEntries)
          ..where((e) => e.tabId.equals(tabId))
          ..orderBy([
            (e) => OrderingTerm.desc(e.date),
            (e) => OrderingTerm.desc(e.id),
          ]))
        .watch();
  }

  /// Anota un cargo: crea `tab_charge` (cuenta en gasto, no mueve saldo) + fila.
  Future<int> addCharge({
    required int tabId,
    required int amountCents,
    required String description,
    required DateTime date,
    int? categoryId,
    int? spaceId,
  }) async {
    if (amountCents <= 0) {
      throw ArgumentError('El monto debe ser mayor a 0');
    }
    final tab = await getTab(tabId);
    if (tab == null) throw StateError('Esa cuenta de fiado ya no está.');
    final cat = categoryId ?? tab.categoryId;
    final hold = await _systemTabAccountId(tab.currency);
    return _db.transaction(() async {
      final txId = await FinanceRepository(_db).addTransaction(
        accountId: hold,
        kind: TxKinds.tabCharge,
        amount: amountCents,
        date: date,
        categoryId: cat,
        note: description.trim().isEmpty
            ? 'Fiado: ${tab.name}'
            : description.trim(),
        spaceId: spaceId ?? tab.spaceId,
      );
      return _db.into(_db.tabEntries).insert(
            TabEntriesCompanion.insert(
              tabId: tabId,
              kind: 'charge',
              date: date.toUtc(),
              description: description.trim(),
              amountCents: amountCents,
              categoryId: Value(cat),
              transactionId: Value(txId),
            ),
          );
    });
  }

  /// Paga (total o parcial): `tab_pay` baja el saldo de la cuenta elegida.
  Future<int> addPayment({
    required int tabId,
    required int amountCents,
    required int accountId,
    required DateTime date,
    String description = 'Pago de fiado',
  }) async {
    if (amountCents <= 0) {
      throw ArgumentError('El monto debe ser mayor a 0');
    }
    final tab = await getTab(tabId);
    if (tab == null) throw StateError('Esa cuenta de fiado ya no está.');
    final finance = FinanceRepository(_db);
    final account = await finance.getAccount(accountId);
    if (account == null || account.archived) {
      throw StateError('Elige una cuenta válida');
    }
    if (account.currency != tab.currency) {
      throw StateError('La cuenta debe estar en ${tab.currency}');
    }
    await finance.ensureSufficientBalance(
      accountId: accountId,
      amountCents: amountCents,
    );
    final owed = await tabBalanceCents(tabId);
    if (amountCents > owed) {
      throw StateError(
        'Solo debes ${Money.format(owed, tab.currency)}. '
        'Baja el monto del pago.',
      );
    }
    return _db.transaction(() async {
      final txId = await FinanceRepository(_db).addTransaction(
        accountId: accountId,
        kind: TxKinds.tabPay,
        amount: amountCents,
        date: date,
        note: description.trim().isEmpty
            ? 'Pago fiado: ${tab.name}'
            : description.trim(),
        spaceId: tab.spaceId,
      );
      return _db.into(_db.tabEntries).insert(
            TabEntriesCompanion.insert(
              tabId: tabId,
              kind: 'payment',
              date: date.toUtc(),
              description: description.trim(),
              amountCents: amountCents,
              transactionId: Value(txId),
            ),
          );
    });
  }

  /// Terminé la compra: pagada → gasto; fiada → cargo.
  Future<void> finishListPurchase({
    required int listId,
    required int totalCents,
    required bool paidNow,
    int? accountId,
    int? tabId,
    DateTime Function()? clock,
  }) async {
    if (totalCents <= 0) {
      throw ArgumentError('El total debe ser mayor a 0');
    }
    final list = await (_db.select(_db.shoppingLists)
          ..where((l) => l.id.equals(listId)))
        .getSingle();
    final now = (clock ?? DateTime.now)();
    if (paidNow) {
      if (accountId == null) {
        throw ArgumentError('Elige con qué cuenta pagaste');
      }
      final finance = FinanceRepository(_db);
      await finance.ensureSufficientBalance(
        accountId: accountId,
        amountCents: totalCents,
      );
      await finance.addTransaction(
        accountId: accountId,
        kind: TxKinds.expense,
        amount: totalCents,
        date: now,
        categoryId: list.categoryId,
        note: list.name,
        spaceId: list.spaceId,
      );
    } else {
      if (tabId == null) {
        throw ArgumentError('Elige en qué fiado anotarlo');
      }
      await addCharge(
        tabId: tabId,
        amountCents: totalCents,
        description: list.name,
        date: now,
        categoryId: list.categoryId,
        spaceId: list.spaceId,
      );
    }
    await markListDone(listId);
  }

  /// Suma de saldos de fiados activos (para Resumen).
  Future<Map<String, int>> pendingByCurrency() async {
    final tabs = await (_db.select(_db.openTabs)
          ..where(
            (t) => t.archived.equals(false) & t.direction.equals('owe'),
          ))
        .get();
    final out = <String, int>{};
    for (final t in tabs) {
      final bal = await tabBalanceCents(t.id);
      if (bal <= 0) continue;
      out[t.currency] = (out[t.currency] ?? 0) + bal;
    }
    return out;
  }

  /// Fiados con saldo cuyo día de cierre es hoy o mañana.
  Future<List<TabClosingInfo>> tabsClosingSoon({DateTime? now}) async {
    final local = (now ?? DateTime.now()).toLocal();
    final today = DateTime(local.year, local.month, local.day);
    final tomorrow = today.add(const Duration(days: 1));
    final tabs = await (_db.select(_db.openTabs)
          ..where(
            (t) => t.archived.equals(false) & t.direction.equals('owe'),
          ))
        .get();
    final out = <TabClosingInfo>[];
    for (final t in tabs) {
      final bal = await tabBalanceCents(t.id);
      if (bal <= 0) continue;
      final closeToday = _closingDate(t.closingDay, today);
      final closeTomorrow = _closingDate(t.closingDay, tomorrow);
      if (closeToday == today) {
        out.add(TabClosingInfo(tab: t, balanceCents: bal, closesToday: true));
      } else if (closeTomorrow == tomorrow) {
        out.add(TabClosingInfo(tab: t, balanceCents: bal, closesToday: false));
      }
    }
    out.sort((a, b) => a.tab.name.compareTo(b.tab.name));
    return out;
  }

  static DateTime _closingDate(int closingDay, DateTime day) {
    final last = DateTime(day.year, day.month + 1, 0).day;
    final d = closingDay == 0 ? last : closingDay.clamp(1, last);
    return DateTime(day.year, day.month, d);
  }
}

class TabClosingInfo {
  const TabClosingInfo({
    required this.tab,
    required this.balanceCents,
    required this.closesToday,
  });
  final OpenTab tab;
  final int balanceCents;
  final bool closesToday;
}
