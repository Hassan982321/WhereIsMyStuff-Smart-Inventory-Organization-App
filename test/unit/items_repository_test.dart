import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/data/history_writer.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/database/system_categories.dart';
import 'package:where_is_my_stuff/core/errors/failure.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/items/data/catalog_provider.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ItemRepository items;
  late LocationRepository locations;
  late ItemPlace drawer;
  late ItemPlace garage;

  setUp(() async {
    db = newTestDb();
    final ctx = testContext(db);
    items = ItemRepository(ctx, ImageService());
    locations = LocationRepository(ctx);
    final home = await locations.createHome(name: 'Home');
    final bedroom = await locations.createRoom(homeId: home, name: 'Bedroom');
    final wardrobe = await locations.createSpot(roomId: bedroom, name: 'Wardrobe', kind: 'wardrobe');
    final top = await locations.createSpot(roomId: bedroom, parentId: wardrobe, name: 'Top Drawer', kind: 'drawer');
    final garageRoom = await locations.createRoom(homeId: home, name: 'Garage');
    drawer = ItemPlace(homeId: home, roomId: bedroom, spotId: top);
    garage = ItemPlace(homeId: home, roomId: garageRoom);
  });

  tearDown(() => db.close());

  Future<List<HistoryEntry>> history(String id) =>
      (db.select(db.itemHistory)..where((t) => t.itemId.equals(id))).get();

  test('create stores item, records history and queues sync', () async {
    final id = await items.save(ItemDraft(name: 'Passport', categoryId: SystemCategories.documents.id, place: drawer, tags: ['travel', 'Travel', 'docs']));
    final catalog = await loadCatalog(db, testUserId);
    final v = catalog.byId[id]!;
    expect(v.pathText, 'Bedroom → Wardrobe → Top Drawer');
    expect(v.tags.map((t) => t.name.toLowerCase()).toSet(), {'travel', 'docs'}); // case-insensitive dedupe
    final h = await history(id);
    expect(h.single.event, HistoryEvents.created);
    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.any((o) => o.entity == 'items' && o.rowId == id), isTrue);
  });

  test('validation rejects empty names', () async {
    expect(() => items.save(ItemDraft(name: '  ')), throwsA(isA<AppException>()));
  });

  test('editing records field changes and moves separately', () async {
    final id = await items.save(ItemDraft(name: 'Charger', place: drawer));
    await items.save(ItemDraft(id: id, name: 'Phone charger', quantity: 2, place: garage));
    final events = (await history(id)).map((e) => e.event).toList();
    expect(events, containsAll([HistoryEvents.created, HistoryEvents.moved, HistoryEvents.updated]));
    final moved = (await history(id)).firstWhere((e) => e.event == HistoryEvents.moved);
    expect(moved.fromPath, 'Bedroom → Wardrobe → Top Drawer');
    expect(moved.toPath, 'Garage');
  });

  test('bulk move and unassign', () async {
    final a = await items.save(ItemDraft(name: 'Hammer', place: drawer));
    final b = await items.save(ItemDraft(name: 'Saw', place: drawer));
    await items.move([a, b], garage);
    var c = await loadCatalog(db, testUserId);
    expect(c.itemsInRoom(garage.roomId!).length, 2);
    await items.move([a], const ItemPlace.none());
    c = await loadCatalog(db, testUserId);
    expect(c.unassigned.map((v) => v.id), [a]);
  });

  test('favorites toggle per user', () async {
    final id = await items.save(ItemDraft(name: 'Keys', place: drawer, favorite: true));
    expect((await loadCatalog(db, testUserId)).byId[id]!.isFavorite, isTrue);
    await items.setFavorite(id, false);
    expect((await loadCatalog(db, testUserId)).byId[id]!.isFavorite, isFalse);
    expect((await loadCatalog(db, 'someone-else')).favorites, isEmpty);
  });

  test('missing and found (optionally at a new place)', () async {
    final id = await items.save(ItemDraft(name: 'Watch', place: drawer));
    await items.markMissing(id);
    var v = (await loadCatalog(db, testUserId)).byId[id]!;
    expect(v.isMissing, isTrue);
    expect(v.item.missingSince, isNotNull);
    await items.markFound(id, at: garage);
    v = (await loadCatalog(db, testUserId)).byId[id]!;
    expect(v.isMissing, isFalse);
    expect(v.item.roomId, garage.roomId);
  });

  test('archive hides from active, soft delete / restore / purge', () async {
    final id = await items.save(ItemDraft(name: 'Old phone', place: drawer));
    await items.setArchived([id], true);
    var c = await loadCatalog(db, testUserId);
    expect(c.active.where((v) => v.id == id), isEmpty);
    expect(c.archived.single.id, id);

    await items.softDelete([id]);
    c = await loadCatalog(db, testUserId);
    expect(c.byId[id], isNull);
    expect(c.deleted.single.id, id);

    await items.restore([id]);
    c = await loadCatalog(db, testUserId);
    expect(c.byId[id], isNotNull);

    await items.purge([id]);
    expect(await items.byId(id), isNull);
    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.where((o) => o.rowId == id).map((o) => o.op), ['delete']);
  });

  test('duplicate detection by similar name, category and serial', () async {
    await items.save(ItemDraft(name: 'Laptop charger', categoryId: SystemCategories.electronics.id, place: drawer, serialNumber: 'SN-123'));
    final c = await loadCatalog(db, testUserId);
    expect(findPossibleDuplicates(c, name: 'laptop chargers', categoryId: SystemCategories.electronics.id), hasLength(1));
    expect(findPossibleDuplicates(c, name: 'Something else', serialNumber: 'sn-123'), hasLength(1));
    expect(findPossibleDuplicates(c, name: 'Toothbrush'), isEmpty);
  });

  test('tags are replaced on edit and links removed', () async {
    final id = await items.save(ItemDraft(name: 'Jacket', place: drawer, tags: ['winter', 'blue']));
    await items.save(ItemDraft(id: id, name: 'Jacket', place: drawer, tags: ['winter']));
    final v = (await loadCatalog(db, testUserId)).byId[id]!;
    expect(v.tags.map((t) => t.name), ['winter']);
  });
}
