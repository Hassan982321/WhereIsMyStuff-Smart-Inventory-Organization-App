import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/database/system_categories.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/items/data/catalog_provider.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/catalog.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';

import '../helpers/test_db.dart';

/// A small, realistic inventory built through the real repositories.
class SearchFixture {
  SearchFixture._(this.db, this.items, this.locations);

  final AppDatabase db;
  final ItemRepository items;
  final LocationRepository locations;
  late String bedroom, garage, kitchen, wardrobe, topDrawer, toolBox;
  final ids = <String, String>{};

  static Future<SearchFixture> create() async {
    final db = newTestDb();
    final ctx = testContext(db, sync: false);
    final f = SearchFixture._(db, ItemRepository(ctx, ImageService()), LocationRepository(ctx));
    await f._seed();
    return f;
  }

  Future<String> add(String name, {String? spot, String? room, String? category, int quantity = 1, double? price, DateTime? warranty, bool fav = false}) async {
    final id = await items.save(ItemDraft(
      name: name,
      categoryId: category,
      place: ItemPlace(roomId: room, spotId: spot),
      quantity: quantity,
      purchasePrice: price,
      currency: price == null ? null : 'USD',
      warrantyExpiresOn: warranty,
      favorite: fav,
    ));
    ids[name] = id;
    return id;
  }

  Future<void> _seed() async {
    final home = await locations.createHome(name: 'My Home');
    bedroom = await locations.createRoom(homeId: home, name: 'Bedroom');
    garage = await locations.createRoom(homeId: home, name: 'Garage');
    kitchen = await locations.createRoom(homeId: home, name: 'Kitchen');
    wardrobe = await locations.createSpot(roomId: bedroom, name: 'Wardrobe', kind: 'wardrobe');
    topDrawer = await locations.createSpot(roomId: bedroom, parentId: wardrobe, name: 'Top Drawer', kind: 'drawer');
    toolBox = await locations.createSpot(roomId: garage, name: 'Tool Box', kind: 'box', capacity: 1);

    await add('Passport', spot: topDrawer, category: SystemCategories.documents.id);
    await add('Phone charger', spot: wardrobe, category: SystemCategories.electronics.id, price: 20);
    await add('Laptop charger', room: kitchen, category: SystemCategories.electronics.id, price: 60);
    await add('USB cable', room: garage, category: SystemCategories.electronics.id, quantity: 3);
    await add('HDMI cable', room: garage, category: SystemCategories.electronics.id);
    await add('Hammer', spot: toolBox, category: SystemCategories.tools.id);
    await add('Screwdriver set', spot: toolBox, category: SystemCategories.tools.id, warranty: DateTime.now().add(const Duration(days: 20)).toUtc());
    await add('Winter jacket', spot: wardrobe, category: SystemCategories.clothing.id, fav: true);
    await add('Scissors', category: SystemCategories.tools.id);
  }

  Future<Catalog> catalog() => loadCatalog(db, testUserId);
}
