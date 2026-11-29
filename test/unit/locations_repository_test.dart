import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/errors/failure.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';

import '../helpers/test_db.dart';

void main() {
  late LocationRepository repo;
  late ItemRepository items;
  late AppDatabase db;

  setUp(() {
    db = newTestDb();
    final ctx = testContext(db);
    repo = LocationRepository(ctx);
    items = ItemRepository(ctx, ImageService());
  });
  tearDown(() => db.close());

  Future<LocationIndex> index() async {
    final homes = await (db.select(db.homes)..where((t) => t.deletedAt.isNull())).get();
    final rooms = await (db.select(db.rooms)..where((t) => t.deletedAt.isNull())).get();
    final spots = await (db.select(db.storageLocations)..where((t) => t.deletedAt.isNull())).get();
    return LocationIndex(homes: homes, rooms: rooms, spots: spots);
  }

  test('home and room names are unique (case-insensitive) and validated', () async {
    final home = await repo.createHome(name: 'Family Home');
    expect(() => repo.createHome(name: 'family home'), throwsA(isA<AppException>()));
    expect(() => repo.createHome(name: '   '), throwsA(isA<AppException>()));
    await repo.createRoom(homeId: home, name: 'Bedroom');
    expect(() => repo.createRoom(homeId: home, name: 'BEDROOM'), throwsA(isA<AppException>()));
    final other = await repo.createHome(name: 'Office');
    await repo.createRoom(homeId: other, name: 'Bedroom'); // same name in another home is fine
  });

  test('renaming checks uniqueness among siblings', () async {
    final home = await repo.createHome(name: 'Home');
    final a = await repo.createRoom(homeId: home, name: 'Kitchen');
    await repo.createRoom(homeId: home, name: 'Garage');
    expect(() => repo.updateRoom(a, name: 'garage'), throwsA(isA<AppException>()));
    await repo.updateRoom(a, name: 'Big Kitchen');
    expect((await index()).roomById[a]!.name, 'Big Kitchen');
  });

  test('nested containers build the full path', () async {
    final home = await repo.ensureDefaultHome();
    final room = await repo.createRoom(homeId: home, name: 'Bedroom');
    final wardrobe = await repo.createSpot(roomId: room, name: 'Wardrobe', kind: 'wardrobe');
    final drawer = await repo.createSpot(roomId: room, parentId: wardrobe, name: 'Top Drawer', kind: 'drawer');
    final idx = await index();
    expect(idx.pathFor(idx.placeOfSpot(drawer)), ['Bedroom', 'Wardrobe', 'Top Drawer']);
    expect(idx.descendantsOf(wardrobe), {wardrobe, drawer});
    expect(() => repo.createSpot(roomId: room, parentId: wardrobe, name: 'top drawer'), throwsA(isA<AppException>()));
    expect(() => repo.createSpot(roomId: room, name: 'Box', capacity: 0), throwsA(isA<AppException>()));
  });

  test('moveSpot prevents cycles and moves nested items with it', () async {
    final home = await repo.ensureDefaultHome();
    final bedroom = await repo.createRoom(homeId: home, name: 'Bedroom');
    final garage = await repo.createRoom(homeId: home, name: 'Garage');
    final box = await repo.createSpot(roomId: bedroom, name: 'Box', kind: 'box');
    final inner = await repo.createSpot(roomId: bedroom, parentId: box, name: 'Pouch', kind: 'bag');
    final itemId = await items.save(ItemDraft(name: 'Charger', place: ItemPlace(spotId: inner)));

    expect(() => repo.moveSpot(box, roomId: bedroom, parentId: inner), throwsA(isA<AppException>()));

    await repo.moveSpot(box, roomId: garage);
    final idx = await index();
    expect(idx.spotById[inner]!.roomId, garage);
    final item = await items.byId(itemId);
    expect(item!.roomId, garage);
    expect(item.storageLocationId, inner);
  });

  test('deleting a container with MoveItemsTo keeps every item', () async {
    final home = await repo.ensureDefaultHome();
    final room = await repo.createRoom(homeId: home, name: 'Kitchen');
    final cabinet = await repo.createSpot(roomId: room, name: 'Cabinet');
    final shelf = await repo.createSpot(roomId: room, parentId: cabinet, name: 'Shelf');
    final pantry = await repo.createSpot(roomId: room, name: 'Pantry');
    final a = await items.save(ItemDraft(name: 'Tea', place: ItemPlace(spotId: cabinet)));
    final b = await items.save(ItemDraft(name: 'Rice', place: ItemPlace(spotId: shelf)));

    final impact = await repo.impactOf(spotId: cabinet);
    expect(impact.items, 2);
    expect(impact.containers, 1);

    expect(
      () => repo.delete(spotId: cabinet, resolution: MoveItemsTo(ItemPlace(homeId: home, roomId: room, spotId: shelf))),
      throwsA(isA<AppException>()),
    );

    await repo.delete(spotId: cabinet, resolution: MoveItemsTo(ItemPlace(homeId: home, roomId: room, spotId: pantry)));
    expect((await items.byId(a))!.storageLocationId, pantry);
    expect((await items.byId(b))!.storageLocationId, pantry);
    expect((await items.byId(a))!.deletedAt, isNull);
    final idx = await index();
    expect(idx.spotById.containsKey(cabinet), isFalse);
    expect(idx.spotById.containsKey(shelf), isFalse);
  });

  test('deleting a room with LeaveItemsUnassigned keeps items unassigned', () async {
    final home = await repo.ensureDefaultHome();
    final room = await repo.createRoom(homeId: home, name: 'Garage');
    final box = await repo.createSpot(roomId: room, name: 'Tool box', kind: 'box');
    final id = await items.save(ItemDraft(name: 'Hammer', place: ItemPlace(spotId: box)));

    await repo.delete(roomId: room, resolution: const LeaveItemsUnassigned());
    final item = await items.byId(id);
    expect(item, isNotNull);
    expect(item!.deletedAt, isNull);
    expect(item.homeId, isNull);
    expect(item.roomId, isNull);
    expect(item.storageLocationId, isNull);
    final history = await (db.select(db.itemHistory)..where((t) => t.itemId.equals(id))).get();
    expect(history.any((h) => h.event == 'moved' && h.toPath == 'Unassigned'), isTrue);
  });

  test('reorder persists sort order and queues sync', () async {
    final home = await repo.ensureDefaultHome();
    final a = await repo.createRoom(homeId: home, name: 'A');
    final b = await repo.createRoom(homeId: home, name: 'B');
    await repo.reorder('rooms', [b, a]);
    final idx = await index();
    expect(idx.roomsOf(home).map((r) => r.id).toList(), [b, a]);
    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.where((o) => o.entity == 'rooms').length, 2);
  });

  test('moving status can be set and cleared', () async {
    final home = await repo.ensureDefaultHome();
    final room = await repo.createRoom(homeId: home, name: 'Hall');
    final box = await repo.createSpot(roomId: room, name: 'Box 01', kind: 'box', movingStatus: 'packing', destination: 'New kitchen');
    await repo.setMovingStatus(box, 'packed', fragile: true);
    var s = (await index()).spotById[box]!;
    expect(s.movingStatus, 'packed');
    expect(s.fragile, isTrue);
    expect(s.destination, 'New kitchen');
    await repo.setMovingStatus(box, null);
    s = (await index()).spotById[box]!;
    expect(s.movingStatus, isNull);
  });
}
