import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/database/system_categories.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/data_transfer/data/backup_service.dart';
import 'package:where_is_my_stuff/features/data_transfer/data/csv_export.dart';
import 'package:where_is_my_stuff/features/data_transfer/data/csv_import.dart';
import 'package:where_is_my_stuff/features/items/data/catalog_provider.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';
import 'package:where_is_my_stuff/features/reminders/data/reminder_repository.dart';

import '../helpers/test_db.dart';

void main() {
  group('CSV export', () {
    late AppDatabase db;
    setUp(() => db = newTestDb());
    tearDown(() => db.close());

    test('sensitive fields are off by default and required fields always present', () {
      expect(ExportField.defaults.contains(ExportField.purchasePrice), isFalse);
      expect(ExportField.defaults.contains(ExportField.serialNumber), isFalse);
      final f = effectiveFields({ExportField.notes});
      expect(f.take(3), [ExportField.name, ExportField.category, ExportField.location]);
      expect(f, contains(ExportField.notes));
    });

    test('rows include paths and values are safely quoted', () async {
      final ctx = testContext(db);
      final loc = LocationRepository(ctx);
      final home = await loc.createHome(name: 'Home');
      final room = await loc.createRoom(homeId: home, name: 'Bedroom');
      final spot = await loc.createSpot(roomId: room, name: 'Wardrobe');
      await ItemRepository(ctx, ImageService()).save(ItemDraft(
        name: 'Passport, blue',
        notes: 'Say "hi"\nline 2',
        serialNumber: 'SECRET',
        purchasePrice: 99,
        categoryId: SystemCategories.documents.id,
        place: ItemPlace(spotId: spot),
      ));
      final catalog = await loadCatalog(db, testUserId);
      final csvText = exportCsv(catalog.active, ExportField.defaults);
      expect(csvText, isNot(contains('SECRET')));
      expect(csvText, isNot(contains('99.00')));
      final parsed = Csv().decode(csvText);
      expect(parsed.first, contains('Name'));
      final row = parsed[1];
      expect(row[0], 'Passport, blue');
      expect(row[1], 'Documents');
      expect(row[2], 'Bedroom > Wardrobe');
      expect(row, contains('Say "hi"\nline 2'));
      final withSensitive = exportCsv(catalog.active, {...ExportField.defaults, ExportField.serialNumber});
      expect(withSensitive, contains('SECRET'));
    });
  });

  group('Backup & restore', () {
    late AppDatabase source;
    late AppDatabase target;
    late Directory tmp;
    setUp(() async {
      source = newTestDb();
      target = newTestDb();
      tmp = await Directory.systemTemp.createTemp('wims_backup_');
    });
    tearDown(() async {
      await source.close();
      await target.close();
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    test('round trip via ZIP restores rows and files; merge never overwrites', () async {
      final ctx = testContext(source);
      final loc = LocationRepository(ctx);
      final home = await loc.createHome(name: 'Flat');
      final room = await loc.createRoom(homeId: home, name: 'Study');
      final img = File('${tmp.path}/p.jpg')..writeAsBytesSync([1, 2, 3, 4]);
      final itemId = await ItemRepository(ctx, ImageService()).save(ItemDraft(
        name: 'Laptop',
        place: ItemPlace(roomId: room),
        newImages: [NewImage(localPath: img.path)],
      ));
      await ReminderRepository(ctx).save(type: 'custom', title: 'Backup laptop', remindAt: DateTime.utc(2026, 6, 1));

      final zip = await createBackupZip(source, userId: testUserId);
      final contents = parseBackupZip(zip);
      expect(contents.counts['items'], 1);
      expect(contents.counts['item_images'], 1);
      expect(contents.files, hasLength(1));

      // Target already has a different version of the same item.
      final tctx = testContext(target, userId: 'other-user');
      final existing = Map<String, Object?>.from((await source.customSelect('SELECT * FROM items').get()).single.data)
        ..['name'] = 'Laptop (local edit)'
        ..['owner_id'] = 'other-user';
      final cols = existing.keys.toList();
      await target.customStatement(
          'INSERT INTO items (${cols.join(',')}) VALUES (${List.filled(cols.length, '?').join(',')})', cols.map((c) => existing[c]).toList());

      final merge = await restoreBackup(tctx, contents, replace: false, filesDir: '${tmp.path}/restored');
      expect(merge.skipped, greaterThanOrEqualTo(1));
      final it = await (target.select(target.items)..where((t) => t.id.equals(itemId))).getSingle();
      expect(it.name, 'Laptop (local edit)');
      final rooms = await target.select(target.rooms).get();
      expect(rooms.single.name, 'Study');
      final images = await target.select(target.itemImages).get();
      expect(File(images.single.localPath!).readAsBytesSync(), [1, 2, 3, 4]);
      // Rows are re-owned to the restoring user and queued for sync.
      expect((await target.select(target.homes).get()).single.ownerId, 'other-user');
      final outbox = await target.select(target.syncOutbox).get();
      expect(outbox.any((o) => o.entity == 'item_images' && o.op == 'upload'), isTrue);

      final replace = await restoreBackup(tctx, contents, replace: true, filesDir: '${tmp.path}/restored2');
      expect(replace.replaced, greaterThan(0));
      final it2 = await (target.select(target.items)..where((t) => t.id.equals(itemId))).getSingle();
      expect(it2.name, 'Laptop');
      // Nothing extra deleted.
      expect(await target.select(target.reminders).get(), hasLength(1));
    });

    test('invalid backups are rejected', () {
      expect(() => parseBackupZip([1, 2, 3]), throwsA(isA<Exception>()));
      expect(() => parseBackupJson(jsonEncode({'format': 'other'}), {}), throwsA(isA<Exception>()));
      expect(() => parseBackupJson(jsonEncode({'format': backupFormat, 'version': 99, 'tables': {}}), {}), throwsA(isA<Exception>()));
    });
  });

  group('CSV import', () {
    test('parses rows with validation errors', () {
      final rows = parseImportCsv('Name,Quantity,Location,Tags,Category\n'
          'Torch,2,Garage > Tool box,"tools; emergency",Tools\n'
          ',1,,,\n'
          'Rope,abc,,,\n');
      expect(rows, hasLength(3));
      expect(rows[0].isValid, isTrue);
      expect(rows[0].quantity, 2);
      expect(rows[0].location, ['Garage', 'Tool box']);
      expect(rows[0].tags, ['tools', 'emergency']);
      expect(rows[1].errors, contains('Name is missing'));
      expect(rows[2].isValid, isFalse);
      expect(() => parseImportCsv('foo,bar\n1,2'), throwsFormatException);
    });

    test('imports items, matching and creating locations', () async {
      final db = newTestDb();
      addTearDown(db.close);
      final ctx = testContext(db);
      final loc = LocationRepository(ctx);
      final home = await loc.createHome(name: 'Home');
      final garage = await loc.createRoom(homeId: home, name: 'Garage');
      final rows = parseImportCsv('${importTemplateCsv()}\nHammer,Tools,garage,1,,\nBad,,,0,,\n');
      final result = await runImport(
        rows,
        catalog: await loadCatalog(db, testUserId),
        items: ItemRepository(ctx, ImageService()),
        locations: loc,
        createMissing: true,
        reloadIndex: () async => (await loadCatalog(db, testUserId)).locations,
      );
      expect(result.imported, 3);
      expect(result.skipped, 1);
      expect(result.createdLocations, greaterThanOrEqualTo(4)); // Bedroom, Wardrobe, Top drawer, Living room, TV cabinet
      final catalog = await loadCatalog(db, testUserId);
      final hammer = catalog.active.firstWhere((v) => v.name == 'Hammer');
      expect(hammer.item.roomId, garage);
      final passport = catalog.active.firstWhere((v) => v.name == 'Passport');
      expect(passport.path, ['Bedroom', 'Wardrobe', 'Top drawer']);
      expect(passport.category?.name, 'Documents');
      expect(passport.tags.map((t) => t.name), containsAll(['travel', 'important']));
    });
  });
}
