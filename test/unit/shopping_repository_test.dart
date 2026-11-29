import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/database/system_categories.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';
import 'package:where_is_my_stuff/features/shopping/data/shopping_repository.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ShoppingRepository repo;
  late ItemRepository items;
  late LocationRepository locations;

  setUp(() {
    db = newTestDb();
    final ctx = testContext(db);
    items = ItemRepository(ctx, ImageService());
    locations = LocationRepository(ctx);
    repo = ShoppingRepository(ctx, items);
  });
  tearDown(() => db.close());

  test('save validates and queues', () async {
    expect(() => repo.save(title: ''), throwsA(isA<Exception>()));
    expect(() => repo.save(title: 'Milk', quantity: 0), throwsA(isA<Exception>()));
    final id = await repo.save(title: 'Batteries', quantity: 4, reason: 'missing');
    final s = (await repo.byId(id))!;
    expect(s.quantity, 4);
    expect(s.reason, 'missing');
    expect((await db.select(db.syncOutbox).get()).any((o) => o.entity == 'shopping_items' && o.rowId == id), isTrue);
  });

  test('purchasing into inventory creates and links an item', () async {
    final homeId = await locations.createHome(name: 'Home');
    final roomId = await locations.createRoom(homeId: homeId, name: 'Kitchen');
    final id = await repo.save(title: 'Kettle', categoryId: SystemCategories.kitchen.id, quantity: 1);
    final itemId = await repo.purchaseIntoInventory((await repo.byId(id))!, ItemPlace(homeId: homeId, roomId: roomId));
    final s = (await repo.byId(id))!;
    expect(s.purchasedAt, isNotNull);
    expect(s.linkedItemId, itemId);
    final item = (await items.byId(itemId))!;
    expect(item.name, 'Kettle');
    expect(item.roomId, roomId);
    expect(item.categoryId, SystemCategories.kitchen.id);
  });

  test('link to existing, undo, and clear purchased', () async {
    final existing = await items.save(ItemDraft(name: 'Umbrella'));
    final a = await repo.save(title: 'Umbrella');
    final b = await repo.save(title: 'Socks');
    await repo.markPurchased(a, linkedItemId: existing);
    expect((await repo.byId(a))!.linkedItemId, existing);
    await repo.undoPurchased(a);
    expect((await repo.byId(a))!.purchasedAt, isNull);
    expect((await repo.byId(a))!.linkedItemId, isNull);
    await repo.markPurchased(a);
    await repo.markPurchased(b);
    expect(await repo.clearPurchased(), 2);
    expect(await repo.watchAll().first, isEmpty);
  });
}
