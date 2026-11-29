import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/history_writer.dart';
import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/services/image_service.dart';
import '../../../core/sync/sync_tables.dart';
import '../../../core/utils/ids.dart';
import '../../../core/utils/text_match.dart';
import '../../locations/domain/location_index.dart';
import '../domain/catalog.dart';
import '../domain/item_draft.dart';

class ItemRepository {
  ItemRepository(this.ctx, this.images);
  final WriteContext ctx;
  final ImageService images;
  AppDatabase get db => ctx.db;

  Future<LocationIndex> _index() async {
    final homes = await (db.select(db.homes)..where((t) => t.deletedAt.isNull())).get();
    final rooms = await (db.select(db.rooms)..where((t) => t.deletedAt.isNull())).get();
    final spots = await (db.select(db.storageLocations)..where((t) => t.deletedAt.isNull())).get();
    return LocationIndex(homes: homes, rooms: rooms, spots: spots);
  }

  String _path(LocationIndex idx, ItemPlace p) => p.isAssigned ? idx.pathFor(p).join(' → ') : 'Unassigned';

  ItemPlace _placeOf(Item i) => ItemPlace(homeId: i.homeId, roomId: i.roomId, spotId: i.storageLocationId);

  Future<Item?> byId(String id) => (db.select(db.items)..where((t) => t.id.equals(id))).getSingleOrNull();

  // ------------------------------------------------------------------ save

  /// Creates or updates an item. Returns the item id.
  Future<String> save(ItemDraft d) async {
    final err = d.validate();
    if (err != null) throw AppException(err);
    final idx = await _index();
    final place = _normalizePlace(idx, d.place);
    final now = nowUtc();
    final id = d.id ?? newId();
    final existing = d.id == null ? null : await byId(d.id!);
    if (d.id != null && existing == null) throw const AppException('This item no longer exists.');
    await ctx.ensureCanWriteHome(place.homeId);
    await ctx.ensureCanWriteHome(existing?.homeId);

    String? clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

    final companion = ItemsCompanion(
      id: Value(id),
      ownerId: Value(existing?.ownerId ?? ctx.userId),
      homeId: Value(place.homeId),
      roomId: Value(place.roomId),
      storageLocationId: Value(place.spotId),
      categoryId: Value(d.categoryId),
      name: Value(d.name.trim()),
      description: Value(clean(d.description)),
      quantity: Value(d.quantity),
      condition: Value(d.condition),
      purchaseDate: Value(d.purchaseDate),
      purchasePrice: Value(d.purchasePrice),
      currency: Value(clean(d.currency)),
      serialNumber: Value(clean(d.serialNumber)),
      warrantyExpiresOn: Value(d.warrantyExpiresOn),
      expiresOn: Value(d.expiresOn),
      notes: Value(clean(d.notes)),
      createdBy: Value(existing?.createdBy ?? ctx.userId),
      updatedBy: Value(ctx.userId),
      createdAt: Value(existing?.createdAt ?? now),
      updatedAt: Value(now),
      clientUpdatedAt: Value(now),
    );

    await db.transaction(() async {
      if (existing == null) {
        await db.into(db.items).insert(companion);
        await recordHistory(ctx,
            itemId: id, itemName: d.name.trim(), homeId: place.homeId, event: HistoryEvents.created, toPath: _path(idx, place));
      } else {
        await (db.update(db.items)..where((t) => t.id.equals(id))).write(companion);
        final changes = _diff(existing, d);
        final oldPlace = _placeOf(existing);
        if (oldPlace != place) {
          await recordHistory(ctx,
              itemId: id,
              itemName: d.name.trim(),
              homeId: place.homeId ?? existing.homeId,
              event: HistoryEvents.moved,
              fromPath: _path(idx, oldPlace),
              toPath: _path(idx, place));
        }
        if (changes.isNotEmpty) {
          await recordHistory(ctx,
              itemId: id, itemName: d.name.trim(), homeId: place.homeId, event: HistoryEvents.updated, changes: changes);
        }
      }
      await ctx.enqueue('items', id);
      await _setTags(id, d.tags, now);
      await _setFavorite(id, d.favorite, now, record: existing != null, itemName: d.name.trim(), homeId: place.homeId);
      for (final rid in d.removedImageIds) {
        await _removeImage(rid, now);
      }
      await _addImages(id, place.homeId, d.newImages, now);
    });
    return id;
  }

  ItemPlace _normalizePlace(LocationIndex idx, ItemPlace p) {
    if (p.spotId != null) {
      final s = idx.spotById[p.spotId];
      if (s == null) throw const AppException('The selected location no longer exists.');
      return ItemPlace(homeId: s.homeId, roomId: s.roomId, spotId: s.id);
    }
    if (p.roomId != null) {
      final r = idx.roomById[p.roomId];
      if (r == null) throw const AppException('The selected room no longer exists.');
      return ItemPlace(homeId: r.homeId, roomId: r.id);
    }
    if (p.homeId != null && idx.homeById[p.homeId] == null) {
      throw const AppException('The selected home no longer exists.');
    }
    return p;
  }

  Map<String, List<Object?>> _diff(Item old, ItemDraft d) {
    final c = <String, List<Object?>>{};
    void cmp(String key, Object? a, Object? b) {
      final x = a is String && a.isEmpty ? null : a;
      final y = b is String && b.trim().isEmpty ? null : (b is String ? b.trim() : b);
      if (x != y) c[key] = [x, y];
    }

    cmp('name', old.name, d.name);
    cmp('description', old.description, d.description);
    cmp('category', old.categoryId, d.categoryId);
    cmp('quantity', old.quantity, d.quantity);
    cmp('condition', old.condition, d.condition);
    cmp('purchase_date', old.purchaseDate, d.purchaseDate);
    cmp('purchase_price', old.purchasePrice, d.purchasePrice);
    cmp('serial_number', old.serialNumber, d.serialNumber);
    cmp('warranty_expires_on', old.warrantyExpiresOn, d.warrantyExpiresOn);
    cmp('expires_on', old.expiresOn, d.expiresOn);
    cmp('notes', old.notes, d.notes);
    return c;
  }

  // ------------------------------------------------------------------ tags

  Future<void> _setTags(String itemId, List<String> names, DateTime now) async {
    final wanted = <String, String>{};
    for (final n in names) {
      final t = n.trim();
      if (t.isEmpty) continue;
      wanted[t.toLowerCase()] = t.length > 30 ? t.substring(0, 30) : t;
    }
    final allTags = await (db.select(db.tags)..where((t) => t.deletedAt.isNull())).get();
    final tagIds = <String>{};
    for (final entry in wanted.entries) {
      final tag = allTags.firstWhereOrNull((t) => t.name.toLowerCase() == entry.key);
      if (tag == null) {
        final id = newId();
        await db.into(db.tags).insert(TagsCompanion.insert(
              id: id,
              ownerId: ctx.userId,
              name: entry.value,
              createdAt: now,
              updatedAt: now,
              clientUpdatedAt: now,
            ));
        await ctx.enqueue('tags', id);
        tagIds.add(id);
      } else {
        tagIds.add(tag.id);
      }
    }
    final current = await (db.select(db.itemTags)..where((t) => t.itemId.equals(itemId) & t.deletedAt.isNull())).get();
    for (final link in current) {
      if (!tagIds.remove(link.tagId)) {
        await (db.update(db.itemTags)..where((t) => t.id.equals(link.id)))
            .write(ItemTagsCompanion(deletedAt: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
        await ctx.enqueue('item_tags', link.id);
      }
    }
    for (final tagId in tagIds) {
      final id = newId();
      await db.into(db.itemTags).insert(ItemTagsCompanion.insert(
            id: id,
            itemId: itemId,
            tagId: tagId,
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('item_tags', id);
    }
  }

  // ------------------------------------------------------------------ images

  Future<void> _addImages(String itemId, String? homeId, List<NewImage> list, DateTime now) async {
    if (list.isEmpty) return;
    final existing = await (db.select(db.itemImages)..where((t) => t.itemId.equals(itemId) & t.deletedAt.isNull())).get();
    var order = existing.length;
    for (final img in list) {
      final id = newId();
      await db.into(db.itemImages).insert(ItemImagesCompanion.insert(
            id: id,
            itemId: itemId,
            ownerId: ctx.userId,
            homeId: Value(homeId),
            kind: Value(img.kind),
            storagePath: Value('$itemId/$id.jpg'),
            localPath: Value(img.localPath),
            width: Value(img.width),
            height: Value(img.height),
            bytes: Value(img.bytes),
            sortOrder: Value(order++),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('item_images', id);
      await ctx.enqueue('item_images', id, op: 'upload');
    }
  }

  Future<void> _removeImage(String imageId, DateTime now) async {
    await (db.update(db.itemImages)..where((t) => t.id.equals(imageId)))
        .write(ItemImagesCompanion(deletedAt: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
    await ctx.enqueue('item_images', imageId);
  }

  Future<void> addImages(String itemId, List<NewImage> list) async {
    await ctx.ensureCanWriteRows('items', [itemId]);
    final item = await byId(itemId);
    if (item == null) return;
    final now = nowUtc();
    await db.transaction(() async {
      await _addImages(itemId, item.homeId, list, now);
      await recordHistory(ctx, itemId: itemId, itemName: item.name, homeId: item.homeId, event: HistoryEvents.photoAdded);
    });
  }

  Future<void> removeImage(String imageId) async {
    await ctx.ensureCanWriteRows('item_images', [imageId]);
    await db.transaction(() => _removeImage(imageId, nowUtc()));
  }

  /// Makes [imageId] the cover photo (sort order 0).
  Future<void> setCover(String itemId, String imageId) async {
    await ctx.ensureCanWriteRows('items', [itemId]);
    final imgs = await (db.select(db.itemImages)
          ..where((t) => t.itemId.equals(itemId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final ordered = [...imgs.where((i) => i.id == imageId), ...imgs.where((i) => i.id != imageId)];
    final now = nowUtc();
    await db.transaction(() async {
      for (var i = 0; i < ordered.length; i++) {
        await (db.update(db.itemImages)..where((t) => t.id.equals(ordered[i].id)))
            .write(ItemImagesCompanion(sortOrder: Value(i), updatedAt: Value(now), clientUpdatedAt: Value(now)));
        await ctx.enqueue('item_images', ordered[i].id);
      }
    });
  }

  // ------------------------------------------------------------------ favorites

  Future<void> _setFavorite(String itemId, bool fav, DateTime now,
      {required bool record, required String itemName, String? homeId}) async {
    final row = await (db.select(db.favorites)..where((t) => t.itemId.equals(itemId) & t.userId.equals(ctx.userId)))
        .getSingleOrNull();
    final isFav = row != null && row.deletedAt == null;
    if (isFav == fav) return;
    if (row == null) {
      final id = newId();
      await db.into(db.favorites).insert(FavoritesCompanion.insert(
            id: id,
            userId: ctx.userId,
            itemId: itemId,
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('favorites', id);
    } else {
      await (db.update(db.favorites)..where((t) => t.id.equals(row.id))).write(FavoritesCompanion(
        deletedAt: Value(fav ? null : now),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('favorites', row.id);
    }
    if (record) {
      await recordHistory(ctx,
          itemId: itemId, itemName: itemName, homeId: homeId, event: fav ? HistoryEvents.favorited : HistoryEvents.unfavorited);
    }
  }

  Future<void> setFavorite(String itemId, bool fav) async {
    final item = await byId(itemId);
    if (item == null) return;
    await db.transaction(
        () => _setFavorite(itemId, fav, nowUtc(), record: true, itemName: item.name, homeId: item.homeId));
  }

  Future<void> setFavoriteMany(Iterable<String> ids, bool fav) async {
    for (final id in ids) {
      await setFavorite(id, fav);
    }
  }

  // ------------------------------------------------------------------ move

  Future<void> move(Iterable<String> itemIds, ItemPlace target) async {
    final idx = await _index();
    final place = target.isAssigned ? _normalizePlace(idx, target) : const ItemPlace.none();
    await ctx.ensureCanWriteHome(place.homeId);
    await ctx.ensureCanWriteRows('items', itemIds);
    final now = nowUtc();
    await db.transaction(() async {
      for (final id in itemIds) {
        final it = await byId(id);
        if (it == null) continue;
        final from = _placeOf(it);
        if (from == place) continue;
        await (db.update(db.items)..where((t) => t.id.equals(id))).write(ItemsCompanion(
          homeId: Value(place.homeId),
          roomId: Value(place.roomId),
          storageLocationId: Value(place.spotId),
          updatedBy: Value(ctx.userId),
          updatedAt: Value(now),
          clientUpdatedAt: Value(now),
        ));
        await ctx.enqueue('items', id);
        await _syncImageHome(id, place.homeId, now);
        await recordHistory(ctx,
            itemId: id,
            itemName: it.name,
            homeId: place.homeId ?? it.homeId,
            event: HistoryEvents.moved,
            fromPath: _path(idx, from),
            toPath: _path(idx, place));
      }
    });
  }

  Future<void> _syncImageHome(String itemId, String? homeId, DateTime now) async {
    final imgs = await (db.select(db.itemImages)..where((t) => t.itemId.equals(itemId))).get();
    for (final i in imgs) {
      if (i.homeId == homeId) continue;
      await (db.update(db.itemImages)..where((t) => t.id.equals(i.id)))
          .write(ItemImagesCompanion(homeId: Value(homeId), updatedAt: Value(now), clientUpdatedAt: Value(now)));
      await ctx.enqueue('item_images', i.id);
    }
  }

  // ------------------------------------------------------------------ status

  Future<void> markMissing(String id) => _status(id, missing: true);

  /// Marks a missing item as found, optionally at a new place.
  Future<void> markFound(String id, {ItemPlace? at}) async {
    await _status(id, missing: false);
    if (at != null) await move([id], at);
  }

  Future<void> _status(String id, {required bool missing}) async {
    await ctx.ensureCanWriteRows('items', [id]);
    final it = await byId(id);
    if (it == null) return;
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.items)..where((t) => t.id.equals(id))).write(ItemsCompanion(
        status: Value(missing ? 'missing' : 'active'),
        missingSince: Value(missing ? now : null),
        updatedBy: Value(ctx.userId),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('items', id);
      await recordHistory(ctx,
          itemId: id, itemName: it.name, homeId: it.homeId, event: missing ? HistoryEvents.markedMissing : HistoryEvents.found);
    });
  }

  Future<void> setArchived(Iterable<String> ids, bool archived) async {
    await ctx.ensureCanWriteRows('items', ids);
    final now = nowUtc();
    await db.transaction(() async {
      for (final id in ids) {
        final it = await byId(id);
        if (it == null) continue;
        await (db.update(db.items)..where((t) => t.id.equals(id))).write(ItemsCompanion(
          archivedAt: Value(archived ? now : null),
          updatedBy: Value(ctx.userId),
          updatedAt: Value(now),
          clientUpdatedAt: Value(now),
        ));
        await ctx.enqueue('items', id);
        await recordHistory(ctx,
            itemId: id, itemName: it.name, homeId: it.homeId, event: archived ? HistoryEvents.archived : HistoryEvents.restored);
      }
    });
  }

  /// Moves items to "Recently deleted" (recoverable for 30 days).
  Future<void> softDelete(Iterable<String> ids) async {
    await ctx.ensureCanWriteRows('items', ids);
    final now = nowUtc();
    await db.transaction(() async {
      for (final id in ids) {
        final it = await byId(id);
        if (it == null) continue;
        await (db.update(db.items)..where((t) => t.id.equals(id))).write(ItemsCompanion(
          deletedAt: Value(now),
          updatedBy: Value(ctx.userId),
          updatedAt: Value(now),
          clientUpdatedAt: Value(now),
        ));
        await ctx.enqueue('items', id);
        await recordHistory(ctx, itemId: id, itemName: it.name, homeId: it.homeId, event: HistoryEvents.deleted);
      }
    });
  }

  Future<void> restore(Iterable<String> ids) async {
    await ctx.ensureCanWriteRows('items', ids);
    final now = nowUtc();
    await db.transaction(() async {
      for (final id in ids) {
        final it = await byId(id);
        if (it == null) continue;
        await (db.update(db.items)..where((t) => t.id.equals(id))).write(ItemsCompanion(
          deletedAt: const Value(null),
          updatedBy: Value(ctx.userId),
          updatedAt: Value(now),
          clientUpdatedAt: Value(now),
        ));
        await ctx.enqueue('items', id);
        await recordHistory(ctx, itemId: id, itemName: it.name, homeId: it.homeId, event: HistoryEvents.restored);
      }
    });
  }

  /// Permanently deletes items, their photos and links (local + server).
  Future<void> purge(Iterable<String> ids) async {
    final list = ids.toList();
    final imgs = await (db.select(db.itemImages)..where((t) => t.itemId.isIn(list))).get();
    await db.transaction(() async {
      for (final id in list) {
        await (db.delete(db.itemImages)..where((t) => t.itemId.equals(id))).go();
        await (db.delete(db.itemTags)..where((t) => t.itemId.equals(id))).go();
        await (db.delete(db.favorites)..where((t) => t.itemId.equals(id))).go();
        await (db.delete(db.items)..where((t) => t.id.equals(id))).go();
        await db.customStatement("DELETE FROM sync_outbox WHERE row_id = ? AND op <> 'delete'", [id]);
        await ctx.enqueue('items', id, op: 'delete');
      }
      for (final i in imgs) {
        await db.customStatement('DELETE FROM sync_outbox WHERE row_id = ?', [i.id]);
      }
    });
    for (final i in imgs) {
      await images.deleteFile(i.localPath);
    }
  }

  Future<void> recordView(String id) async {
    await db.customStatement(
      'INSERT INTO item_views (item_id, view_count, last_viewed_at) VALUES (?, 1, ?) '
      'ON CONFLICT (item_id) DO UPDATE SET view_count = view_count + 1, last_viewed_at = excluded.last_viewed_at',
      [id, nowUtc().toIso8601String()],
    );
    db.notifyUpdates({TableUpdate.onTable(db.itemViews)});
  }

  /// Creates a copy of an item (without photos) and returns the new id.
  Future<String> duplicate(ItemView v) => save(ItemDraft(
        name: '${v.name} (copy)',
        description: v.item.description,
        categoryId: v.item.categoryId,
        place: v.place,
        quantity: v.item.quantity,
        condition: v.item.condition,
        notes: v.item.notes,
        tags: v.tags.map((t) => t.name).toList(),
      ));
}

/// Finds existing items that may be the same thing (shown before saving).
/// Never merges or deletes anything.
List<ItemView> findPossibleDuplicates(
  Catalog catalog, {
  required String name,
  String? categoryId,
  String? serialNumber,
  String? excludeId,
}) {
  final serial = serialNumber?.trim().toLowerCase();
  final n = normalizeText(name);
  if (n.isEmpty) return const [];
  final out = <ItemView>[];
  for (final v in catalog.all) {
    if (v.id == excludeId) continue;
    if (serial != null && serial.isNotEmpty && v.item.serialNumber?.toLowerCase() == serial) {
      out.add(v);
      continue;
    }
    final sim = similarity(n, v.name);
    final sameCategory = categoryId != null && v.item.categoryId == categoryId;
    if (sim >= 0.92 || (sameCategory && sim >= 0.75)) out.add(v);
  }
  return out;
}

final itemRepositoryProvider =
    Provider<ItemRepository>((ref) => ItemRepository(ref.watch(writeContextProvider), ref.watch(imageServiceProvider)));

/// Storage bucket for item photos (used by the image widget for signed URLs).
const itemImagesBucket = StorageBuckets.itemImages;
