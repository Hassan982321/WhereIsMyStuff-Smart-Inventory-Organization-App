import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/ids.dart';
import '../../items/data/item_repository.dart';
import '../../items/domain/item_draft.dart';
import '../../locations/domain/location_index.dart';

abstract final class ShoppingReasons {
  static const all = ['new', 'missing', 'damaged', 'replacement'];
  static String label(String r) => switch (r) {
        'missing' => 'Missing',
        'damaged' => 'Damaged',
        'replacement' => 'Replacement',
        _ => 'New',
      };
}

class ShoppingRepository {
  ShoppingRepository(this.ctx, this.items);
  final WriteContext ctx;
  final ItemRepository items;
  AppDatabase get db => ctx.db;

  Stream<List<ShoppingItem>> watchAll() => (db.select(db.shoppingItems)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
      .watch();

  Future<ShoppingItem?> byId(String id) => (db.select(db.shoppingItems)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<String> save({
    String? id,
    required String title,
    int quantity = 1,
    String reason = 'new',
    String? itemId,
    String? categoryId,
    String? notes,
  }) async {
    final t = title.trim();
    if (t.isEmpty) throw const AppException('Please enter what you need to buy.');
    if (quantity < 1) throw const AppException('Quantity must be at least 1.');
    final existing = id == null ? null : await byId(id);
    final now = nowUtc();
    final sid = id ?? newId();
    await db.transaction(() async {
      await db.into(db.shoppingItems).insertOnConflictUpdate(ShoppingItemsCompanion(
            id: Value(sid),
            ownerId: Value(existing?.ownerId ?? ctx.userId),
            title: Value(t),
            quantity: Value(quantity),
            reason: Value(reason),
            itemId: Value(itemId),
            categoryId: Value(categoryId),
            notes: Value(notes?.trim().isEmpty ?? true ? null : notes!.trim()),
            purchasedAt: Value(existing?.purchasedAt),
            linkedItemId: Value(existing?.linkedItemId),
            createdAt: Value(existing?.createdAt ?? now),
            updatedAt: Value(now),
            clientUpdatedAt: Value(now),
          ));
      await ctx.enqueue('shopping_items', sid);
    });
    return sid;
  }

  Future<void> markPurchased(String id, {String? linkedItemId}) async {
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.shoppingItems)..where((t) => t.id.equals(id))).write(ShoppingItemsCompanion(
        purchasedAt: Value(now),
        linkedItemId: linkedItemId == null ? const Value.absent() : Value(linkedItemId),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('shopping_items', id);
    });
  }

  /// Creates an inventory item from a shopping entry and links them.
  Future<String> purchaseIntoInventory(ShoppingItem s, ItemPlace place) async {
    final itemId = await items.save(ItemDraft(name: s.title, categoryId: s.categoryId, quantity: s.quantity, place: place));
    await markPurchased(s.id, linkedItemId: itemId);
    return itemId;
  }

  Future<void> undoPurchased(String id) async {
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.shoppingItems)..where((t) => t.id.equals(id))).write(ShoppingItemsCompanion(
        purchasedAt: const Value(null),
        linkedItemId: const Value(null),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('shopping_items', id);
    });
  }

  Future<void> delete(String id) async {
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.shoppingItems)..where((t) => t.id.equals(id)))
          .write(ShoppingItemsCompanion(deletedAt: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
      await ctx.enqueue('shopping_items', id);
    });
  }

  Future<int> clearPurchased() async {
    final rows = await (db.select(db.shoppingItems)..where((t) => t.deletedAt.isNull() & t.purchasedAt.isNotNull())).get();
    for (final r in rows) {
      await delete(r.id);
    }
    return rows.length;
  }
}

final shoppingRepositoryProvider = Provider<ShoppingRepository>(
    (ref) => ShoppingRepository(ref.watch(writeContextProvider), ref.watch(itemRepositoryProvider)));
final shoppingItemsProvider = StreamProvider<List<ShoppingItem>>((ref) => ref.watch(shoppingRepositoryProvider).watchAll());
