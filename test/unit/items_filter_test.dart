import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/system_categories.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/items/data/catalog_provider.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/items/presentation/state/items_filter.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';

import '../helpers/test_db.dart';

void main() {
  test('filters, searches and sorts the catalog', () async {
    final db = newTestDb();
    addTearDown(db.close);
    final ctx = testContext(db);
    final items = ItemRepository(ctx, ImageService());
    final loc = LocationRepository(ctx);
    final home = await loc.createHome(name: 'Home');
    final garage = await loc.createRoom(homeId: home, name: 'Garage');
    final box = await loc.createSpot(roomId: garage, name: 'Tool box', kind: 'box');

    await items.save(ItemDraft(name: 'Hammer', categoryId: SystemCategories.tools.id, place: ItemPlace(homeId: home, roomId: garage, spotId: box)));
    await items.save(ItemDraft(name: 'Winter jacket', categoryId: SystemCategories.clothing.id, tags: ['winter'], favorite: true));
    await items.save(ItemDraft(name: 'Adapter', categoryId: SystemCategories.electronics.id, place: ItemPlace(homeId: home, roomId: garage)));

    final c = await loadCatalog(db, testUserId);
    List<String> names(ItemsFilter f) => applyItemsFilter(c, f).map((v) => v.name).toList();

    expect(names(const ItemsFilter(sort: ItemSort.nameAsc)), ['Adapter', 'Hammer', 'Winter jacket']);
    expect(names(const ItemsFilter(sort: ItemSort.nameDesc)).first, 'Winter jacket');
    expect(names(const ItemsFilter(quick: QuickFilter.favorites)), ['Winter jacket']);
    expect(names(const ItemsFilter(quick: QuickFilter.unassigned)), ['Winter jacket']);
    expect(names(const ItemsFilter(query: 'winter')), ['Winter jacket']);
    expect(names(const ItemsFilter(query: 'tool box')), ['Hammer']);
    expect(names(ItemsFilter(categoryIds: {SystemCategories.tools.id})), ['Hammer']);
    expect(names(ItemsFilter(place: ItemPlace(homeId: home, roomId: garage), sort: ItemSort.nameAsc)), ['Adapter', 'Hammer']);
    expect(names(ItemsFilter(place: ItemPlace(homeId: home, roomId: garage, spotId: box))), ['Hammer']);
    expect(const ItemsFilter(favoritesOnly: true, dateRange: DateRangeFilter.last7).activeCount, 2);
  });
}
