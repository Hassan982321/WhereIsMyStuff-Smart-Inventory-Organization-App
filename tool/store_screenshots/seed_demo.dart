// Demo inventory used ONLY for generating store/README screenshots.
// Not part of the shipped app.
import 'package:drift/drift.dart' show Value;
import 'package:where_is_my_stuff/core/data/write_context.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/database/system_categories.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/core/utils/ids.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';
import 'package:where_is_my_stuff/features/qr/data/qr_repository.dart';

Future<Map<String, String>> seedDemo(AppDatabase db, String userId) async {
  final ctx = WriteContext(db: db, userId: userId, actorName: 'Ayesha', syncEnabled: false);
  final loc = LocationRepository(ctx);
  final items = ItemRepository(ctx, ImageService());
  final ids = <String, String>{};

  final home = await loc.createHome(name: 'Home', address: 'Lahore');
  final bed = await loc.createRoom(homeId: home, name: 'Bedroom', icon: 'bed', color: 0xFF3E6FB0);
  final kitchen = await loc.createRoom(homeId: home, name: 'Kitchen', icon: 'kitchen', color: 0xFFD98545);
  final garage = await loc.createRoom(homeId: home, name: 'Garage', icon: 'garage', color: 0xFF7A6A58);
  final study = await loc.createRoom(homeId: home, name: 'Study', icon: 'office', color: 0xFF6A5ACD);
  await loc.createRoom(homeId: home, name: 'Living room', icon: 'living', color: 0xFF34865C);
  final wardrobe = await loc.createSpot(roomId: bed, name: 'Wardrobe', kind: 'wardrobe');
  final topDrawer = await loc.createSpot(roomId: bed, parentId: wardrobe, name: 'Top drawer', kind: 'drawer', capacity: 12);
  final shelf = await loc.createSpot(roomId: bed, parentId: wardrobe, name: 'Upper shelf', kind: 'shelf');
  final cabinet = await loc.createSpot(roomId: kitchen, name: 'Cabinet 1', kind: 'cupboard');
  final medBox = await loc.createSpot(roomId: kitchen, name: 'Medicine box', kind: 'box', capacity: 10);
  final toolbox = await loc.createSpot(roomId: garage, name: 'Tool box', kind: 'box', capacity: 20);
  final boxA = await loc.createSpot(roomId: garage, name: 'Box A — winter', kind: 'box', capacity: 15, movingStatus: 'packed', destination: 'Bedroom', fragile: false);
  final desk = await loc.createSpot(roomId: study, name: 'Desk drawer', kind: 'drawer');
  ids['home'] = home;
  ids['bedroom'] = bed;
  ids['garage'] = garage;
  ids['wardrobe'] = wardrobe;
  ids['boxA'] = boxA;

  final now = DateTime.now().toUtc();
  Future<String> add(String name, String cat, ItemPlace p, {String? desc, List<String> tags = const [], bool fav = false, DateTime? warranty, DateTime? expiry, double? price, String? serial, int qty = 1}) =>
      items.save(ItemDraft(
        name: name,
        categoryId: cat,
        place: p,
        description: desc,
        tags: tags,
        favorite: fav,
        warrantyExpiresOn: warranty,
        expiresOn: expiry,
        purchasePrice: price,
        currency: price == null ? null : 'PKR',
        purchaseDate: price == null ? null : now.subtract(const Duration(days: 300)),
        serialNumber: serial,
        quantity: qty,
      ));

  ItemPlace s(String spot) => ItemPlace(homeId: home, roomId: null, spotId: spot);
  ids['passport'] = await add('Passport', SystemCategories.documents.id, s(topDrawer), desc: 'Green passport, renewed 2024', tags: ['travel', 'important'], fav: true);
  await add('Birth certificate', SystemCategories.documents.id, s(topDrawer), tags: ['important'], fav: true);
  await add('Gold necklace', SystemCategories.jewellery.id, s(topDrawer), tags: ['valuable'], fav: true);
  await add('Winter jacket', SystemCategories.clothing.id, s(shelf), tags: ['winter']);
  await add('Wool scarves', SystemCategories.clothing.id, s(boxA), tags: ['winter'], qty: 3);
  await add('Snow boots', SystemCategories.clothing.id, s(boxA), tags: ['winter']);
  ids['charger'] = await add('USB-C laptop charger', SystemCategories.electronics.id, s(desk), tags: ['cable'], fav: true, warranty: now.add(const Duration(days: 18)), price: 8500, serial: 'CHG-65W-2231');
  await add('Noise-cancelling headphones', SystemCategories.electronics.id, s(desk), warranty: now.add(const Duration(days: 220)), price: 42000);
  await add('Power drill', SystemCategories.tools.id, s(toolbox), warranty: now.add(const Duration(days: 400)));
  await add('Measuring tape', SystemCategories.tools.id, s(toolbox));
  await add('Paracetamol', SystemCategories.medicine.id, s(medBox), expiry: now.add(const Duration(days: 12)), qty: 2);
  await add('First-aid kit', SystemCategories.medicine.id, s(medBox));
  await add('Pressure cooker', SystemCategories.kitchen.id, s(cabinet));
  await add('Travel adapter', SystemCategories.travel.id, s(desk), tags: ['travel']);
  await add('Spare house keys', SystemCategories.household.id, const ItemPlace.none());

  // Some activity so dashboards look alive.
  for (final id in [ids['passport']!, ids['charger']!, ids['passport']!, ids['charger']!, ids['passport']!]) {
    await items.recordView(id);
  }
  await db.into(db.loans).insert(LoansCompanion.insert(
        id: newId(),
        ownerId: userId,
        itemId: ids['charger']!,
        borrowerName: 'Bilal',
        lentOn: now.subtract(const Duration(days: 9)),
        dueOn: Value(now.add(const Duration(days: 2))),
        createdAt: now,
        updatedAt: now,
        clientUpdatedAt: now,
      ));
  await db.into(db.reminders).insert(RemindersCompanion.insert(
        id: newId(),
        userId: userId,
        itemId: Value(ids['passport']),
        type: const Value('document'),
        title: 'Renew passport',
        remindAt: now.add(const Duration(days: 5)),
        createdAt: now,
        updatedAt: now,
        clientUpdatedAt: now,
      ));
  await db.into(db.documents).insert(DocumentsCompanion.insert(
        id: newId(),
        ownerId: userId,
        title: 'Passport',
        docType: const Value('passport'),
        numberHint: const Value('4821'),
        expiresOn: Value(now.add(const Duration(days: 40))),
        createdAt: now,
        updatedAt: now,
        clientUpdatedAt: now,
      ));
  await db.into(db.documents).insert(DocumentsCompanion.insert(
        id: newId(),
        ownerId: userId,
        title: 'Laptop receipt',
        docType: const Value('receipt'),
        createdAt: now,
        updatedAt: now,
        clientUpdatedAt: now,
      ));
  await QrRepository(ctx).tokenFor(targetType: 'location', targetId: boxA, homeId: home);
  return ids;
}
