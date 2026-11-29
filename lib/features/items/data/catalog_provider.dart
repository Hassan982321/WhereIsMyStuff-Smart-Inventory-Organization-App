import 'dart:async';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session_controller.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../locations/domain/location_index.dart';
import '../domain/catalog.dart';

/// Loads a full [Catalog] snapshot from the database.
Future<Catalog> loadCatalog(AppDatabase db, String userId) async {
  final homes = await (db.select(db.homes)..where((t) => t.deletedAt.isNull())).get();
  final rooms = await (db.select(db.rooms)..where((t) => t.deletedAt.isNull())).get();
  final spots = await (db.select(db.storageLocations)..where((t) => t.deletedAt.isNull())).get();
  final index = LocationIndex(homes: homes, rooms: rooms, spots: spots);

  final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 30));
  final items = await db.select(db.items).get();
  final categories = await (db.select(db.categories)..where((t) => t.deletedAt.isNull())).get();
  final tags = await (db.select(db.tags)..where((t) => t.deletedAt.isNull())).get();
  final images = await (db.select(db.itemImages)..where((t) => t.deletedAt.isNull())).get();
  final itemTags = await (db.select(db.itemTags)..where((t) => t.deletedAt.isNull())).get();
  final favs = await (db.select(db.favorites)
        ..where((t) => t.deletedAt.isNull() & t.userId.equals(userId)))
      .get();
  final views = await db.select(db.itemViews).get();
  final loans = await (db.select(db.loans)..where((t) => t.deletedAt.isNull() & t.returnedOn.isNull())).get();

  final catById = {for (final c in categories) c.id: c};
  final tagById = {for (final t in tags) t.id: t};
  final imagesByItem = groupBy(images, (ItemImage i) => i.itemId);
  final tagsByItem = groupBy(itemTags, (ItemTag t) => t.itemId);
  final favSet = favs.map((f) => f.itemId).toSet();
  final viewById = {for (final v in views) v.itemId: v};
  final loanByItem = {for (final l in loans) l.itemId: l};

  ItemView view(Item i) => ItemView(
        item: i,
        path: index.pathFor(ItemPlace(homeId: i.homeId, roomId: i.roomId, spotId: i.storageLocationId)),
        category: i.categoryId == null ? null : catById[i.categoryId],
        images: (imagesByItem[i.id] ?? const <ItemImage>[]).sortedBy<num>((x) => x.sortOrder),
        tags: (tagsByItem[i.id] ?? const <ItemTag>[]).map((t) => tagById[t.tagId]).whereType<Tag>().toList(),
        isFavorite: favSet.contains(i.id),
        viewCount: viewById[i.id]?.viewCount ?? 0,
        lastViewedAt: viewById[i.id]?.lastViewedAt,
        activeLoan: loanByItem[i.id],
      );

  final alive = items.where((i) => i.deletedAt == null).map(view).toList();
  final deleted = items.where((i) => i.deletedAt != null && i.deletedAt!.isAfter(cutoff)).map(view).toList()
    ..sort((a, b) => b.item.deletedAt!.compareTo(a.item.deletedAt!));

  return Catalog(
    locations: index,
    all: alive,
    deleted: deleted,
    categories: categories.sortedBy((c) => c.name.toLowerCase()),
    tags: tags.sortedBy((t) => t.name.toLowerCase()),
  );
}

/// Emits a fresh catalog whenever any inventory table changes.
Stream<Catalog> watchCatalog(AppDatabase db, String userId) async* {
  yield await loadCatalog(db, userId);
  final updates = db.tableUpdates(TableUpdateQuery.onAllTables([
    db.homes,
    db.rooms,
    db.storageLocations,
    db.items,
    db.categories,
    db.tags,
    db.itemImages,
    db.itemTags,
    db.favorites,
    db.itemViews,
    db.loans,
  ]));
  await for (final _ in updates) {
    yield await loadCatalog(db, userId);
  }
}

final catalogProvider = StreamProvider<Catalog>((ref) {
  final db = ref.watch(databaseProvider);
  final userId = ref.watch(sessionProvider.select((s) => s.ownerId));
  return watchCatalog(db, userId);
});

/// Convenience: the latest catalog or an empty one while loading.
final catalogValueProvider = Provider<Catalog>((ref) => ref.watch(catalogProvider).value ?? Catalog.empty);

final itemViewProvider = Provider.family<ItemView?, String>((ref, id) {
  final c = ref.watch(catalogValueProvider);
  return c.byId[id] ?? c.deleted.firstWhereOrNull((v) => v.id == id);
});

final locationIndexProvider = Provider<LocationIndex>((ref) => ref.watch(catalogValueProvider).locations);
