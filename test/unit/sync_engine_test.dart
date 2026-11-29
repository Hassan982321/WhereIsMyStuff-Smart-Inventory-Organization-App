import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/sync/sync_engine.dart';
import 'package:where_is_my_stuff/core/sync/sync_tables.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';

import '../helpers/test_db.dart';

/// In-memory stand-in for Supabase.
class FakeRemote implements SyncRemote {
  final tables = <String, Map<String, Map<String, dynamic>>>{};
  final uploads = <String>[];
  Object? failWith;
  int upsertCalls = 0;

  /// Tables whose download fails (simulates one broken table).
  final failFetchFor = <String>{};

  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {
    upsertCalls++;
    if (failWith != null) throw failWith!;
    final t = tables.putIfAbsent(table, () => {});
    final existing = t[row['id']];
    // Mirror the server's last-write-wins guard.
    if (existing != null &&
        DateTime.parse('${row['client_updated_at']}').isBefore(DateTime.parse('${existing['client_updated_at']}'))) {
      return;
    }
    t[row['id'] as String] = {...row, 'updated_at': DateTime.now().toUtc().toIso8601String()};
  }

  @override
  Future<void> delete(String table, String id) async => tables[table]?.remove(id);

  @override
  Future<List<Map<String, dynamic>>> fetchChanged(String table, DateTime since, int offset, int limit) async {
    if (failFetchFor.contains(table)) throw const PostgrestException(message: 'boom', code: 'XX000');
    final rows = (tables[table]?.values ?? const <Map<String, dynamic>>[])
        .where((r) => !DateTime.parse('${r['updated_at']}').isBefore(since))
        .toList()
      ..sort((a, b) => '${a['updated_at']}'.compareTo('${b['updated_at']}'));
    return rows.skip(offset).take(limit).toList();
  }

  @override
  Future<void> uploadFile(String bucket, String path, File file, String contentType) async => uploads.add('$bucket/$path');

  @override
  Future<Set<String>> fetchVisibleIds(String table) async => (tables[table]?.keys ?? const <String>[]).toSet();
}

void main() {
  late AppDatabase db;
  late FakeRemote remote;
  late ItemRepository items;
  late LocationRepository locations;

  setUp(() {
    db = newTestDb();
    remote = FakeRemote();
    final ctx = testContext(db);
    items = ItemRepository(ctx, ImageService());
    locations = LocationRepository(ctx);
  });
  tearDown(() => db.close());

  Future<int> outboxCount() async => (await db.select(db.syncOutbox).get()).length;

  test('local writes are queued and pushed as upserts, then the outbox is empty', () async {
    final home = await locations.createHome(name: 'Home');
    final room = await locations.createRoom(homeId: home, name: 'Bedroom');
    await items.save(ItemDraft(name: 'Passport', place: ItemPlace(homeId: home, roomId: room)));
    expect(await outboxCount(), greaterThan(0));

    final report = await SyncEngine(db, remote).pushAll();
    expect(report.failed, 0);
    expect(await outboxCount(), 0);
    expect(remote.tables['homes']!.length, 1);
    expect(remote.tables['rooms']!.length, 1);
    expect(remote.tables['items']!.values.single['name'], 'Passport');
    expect(remote.tables['item_history']!.values.single['changes'], isNull);
  });

  test('pushing twice is idempotent (same ids, no duplicates)', () async {
    final id = await items.save(ItemDraft(name: 'Charger'));
    await SyncEngine(db, remote).pushAll();
    await items.save(ItemDraft(id: id, name: 'USB-C charger'));
    await SyncEngine(db, remote).pushAll();
    expect(remote.tables['items']!.length, 1);
    expect(remote.tables['items']![id]!['name'], 'USB-C charger');
  });

  test('network failures keep data locally and back off', () async {
    await items.save(ItemDraft(name: 'Drill'));
    remote.failWith = const SocketException('offline');
    final report = await SyncEngine(db, remote).pushAll();
    expect(report.failed, greaterThan(0));
    final entries = await db.select(db.syncOutbox).get();
    expect(entries, isNotEmpty);
    final item = entries.where((e) => e.entity == 'items');
    expect(item.every((e) => e.attempts == 1 && e.nextAttemptAt != null && e.lastError != null), isTrue);
    // The item's history entry is not sent before the item: it waits.
    final children = entries.where((e) => e.entity != 'items');
    expect(children.every((e) => e.attempts == 0 && e.lastError!.startsWith('Waiting for')), isTrue);
    expect((await db.select(db.items).get()).single.name, 'Drill');

    // Entries in back-off are not retried immediately.
    remote.failWith = null;
    final calls = remote.upsertCalls;
    await SyncEngine(db, remote).pushAll();
    expect(remote.upsertCalls, calls);
  });

  test('permission errors are parked instead of retried forever', () async {
    await items.save(ItemDraft(name: 'Shared thing'));
    remote.failWith = const PostgrestException(message: 'denied', code: '42501');
    await SyncEngine(db, remote).pushAll();
    final entries = await db.select(db.syncOutbox).get();
    expect(entries.where((e) => e.entity == 'items').every((e) => e.attempts >= SyncEngine.maxAttempts), isTrue);
  });

  test('pull inserts remote rows and converts booleans/json', () async {
    final now = DateTime.now().toUtc().toIso8601String();
    remote.tables['reminders'] = {
      'r1': {
        'id': 'r1', 'user_id': testUserId, 'item_id': null, 'type': 'custom', 'title': 'Call plumber', 'notes': null,
        'remind_at': now, 'repeat': 'none', 'lead_days': 0, 'is_done': true,
        'created_at': now, 'updated_at': now, 'client_updated_at': now, 'deleted_at': null,
      },
    };
    final report = await SyncEngine(db, remote).pullAll();
    expect(report.pulled, 1);
    final r = await db.select(db.reminders).getSingle();
    expect(r.title, 'Call plumber');
    expect(r.isDone, isTrue);
  });

  test('conflict: newer local edit wins over an older remote row', () async {
    final id = await items.save(ItemDraft(name: 'Local name'));
    final older = DateTime.now().toUtc().subtract(const Duration(hours: 1)).toIso8601String();
    remote.tables['items'] = {id: _remoteItem(id, 'Remote name', older)};
    await SyncEngine(db, remote).pullTable(syncTableNamed('items'));
    expect((await items.byId(id))!.name, 'Local name');
    await SyncEngine(db, remote).pushAll();
    expect(remote.tables['items']![id]!['name'], 'Local name');
  });

  test('conflict: newer remote row wins over an older pending local edit', () async {
    final id = await items.save(ItemDraft(name: 'Local name'));
    final newer = DateTime.now().toUtc().add(const Duration(hours: 1)).toIso8601String();
    remote.tables['items'] = {id: _remoteItem(id, 'Remote name', newer)};
    final r = await SyncEngine(db, remote).pullTable(syncTableNamed('items'));
    expect(r.conflictsResolved, 1);
    expect((await items.byId(id))!.name, 'Remote name');
    final pending = await (db.select(db.syncOutbox)..where((o) => o.entity.equals('items') & o.rowId.equals(id))).get();
    expect(pending, isEmpty);
  });

  test('remote tombstones soft-delete locally', () async {
    final id = await items.save(ItemDraft(name: 'Old lamp'));
    await SyncEngine(db, remote).pushAll();
    final later = DateTime.now().toUtc().add(const Duration(minutes: 5)).toIso8601String();
    remote.tables['items']![id] = {..._remoteItem(id, 'Old lamp', later), 'deleted_at': later};
    await SyncEngine(db, remote).pullTable(syncTableNamed('items'));
    expect((await items.byId(id))!.deletedAt, isNotNull);
  });

  test('local-only columns are never uploaded and files are uploaded after rows', () async {
    final dir = await Directory.systemTemp.createTemp('wims');
    final file = File('${dir.path}/p.jpg')..writeAsBytesSync([1, 2, 3]);
    await items.save(ItemDraft(name: 'Watch', newImages: [NewImage(localPath: file.path, bytes: 3)]));
    await SyncEngine(db, remote).pushAll();
    final img = remote.tables['item_images']!.values.single;
    expect(img.containsKey('local_path'), isFalse);
    expect(remote.uploads.single, startsWith('item-images/'));
    await dir.delete(recursive: true);
  });

  test('guest mode queues nothing', () async {
    final guestDb = newTestDb();
    addTearDown(guestDb.close);
    final repo = ItemRepository(testContext(guestDb, sync: false), ImageService());
    await repo.save(ItemDraft(name: 'Offline only'));
    expect(await guestDb.select(guestDb.syncOutbox).get(), isEmpty);
  });

  test('toRemoteRow strips local columns and converts bool/json', () {
    final row = SyncEngine.toRemoteRow(syncTableNamed('storage_locations'), {'id': 'x', 'fragile': 1});
    expect(row['fragile'], isTrue);
    final h = SyncEngine.toRemoteRow(syncTableNamed('item_history'), {'id': 'h', 'changes': '{"name":["a","b"]}'});
    expect(h['changes'], {'name': ['a', 'b']});
    final i = SyncEngine.toRemoteRow(syncTableNamed('item_images'), {'id': 'i', 'local_path': '/x'});
    expect(i.containsKey('local_path'), isFalse);
  });

  test('prune removes homes shared by others that are no longer visible', () async {
    final now = DateTime.now().toUtc().toIso8601String();
    const other = '22222222-2222-4222-8222-222222222222';
    await db.customStatement(
        'INSERT INTO homes (id, owner_id, name, icon, sort_order, created_at, updated_at, client_updated_at) VALUES (?, ?, ?, ?, 0, ?, ?, ?)',
        ['h-shared', other, 'Mum house', 'home', now, now, now]);
    await db.customStatement(
        'INSERT INTO items (id, owner_id, home_id, name, quantity, condition, status, created_at, updated_at, client_updated_at) VALUES (?, ?, ?, ?, 1, ?, ?, ?, ?, ?)',
        ['i-theirs', other, 'h-shared', 'Their lamp', 'good', 'active', now, now, now]);
    final mine = await locations.createHome(name: 'My flat');
    remote.tables['homes'] = {mine: {'id': mine}};
    final removed = await SyncEngine(db, remote).pruneInaccessibleHomes(testUserId);
    expect(removed, 1);
    expect(await items.byId('i-theirs'), isNull);
    expect((await db.select(db.homes).get()).map((h) => h.id), [mine]);
  });

  // ---------------------------------------------------------------- 1.0.2 regressions

  Future<void> makeDue() => db.customStatement('UPDATE sync_outbox SET next_attempt_at = NULL');

  test('temporary errors are never abandoned (data no longer stranded on one phone)', () async {
    await items.save(ItemDraft(name: 'Camera'));
    // e.g. tables not created yet on the server, or flaky network for hours.
    remote.failWith = const PostgrestException(message: 'relation does not exist', code: 'PGRST205');
    for (var i = 0; i < 15; i++) {
      await makeDue();
      await SyncEngine(db, remote).pushAll();
    }
    final entries = (await db.select(db.syncOutbox).get()).where((e) => e.entity == 'items').toList();
    expect(entries, isNotEmpty);
    expect(entries.every((e) => e.attempts < SyncEngine.maxAttempts), isTrue, reason: 'still eligible for retry');
    expect(entries.every((e) => e.nextAttemptAt!.difference(DateTime.now().toUtc()) <= SyncEngine.maxBackoff + const Duration(seconds: 5)), isTrue);

    remote.failWith = null;
    await makeDue();
    await SyncEngine(db, remote).pushAll();
    expect(remote.tables['items']!.values.single['name'], 'Camera');
    expect(await outboxCount(), 0);
  });

  test('a missing parent row (23503) is retried, not parked', () async {
    await items.save(ItemDraft(name: 'Lamp'));
    remote.failWith = const PostgrestException(message: 'violates foreign key', code: '23503');
    await SyncEngine(db, remote).pushAll();
    final entries = await db.select(db.syncOutbox).get();
    expect(entries.every((e) => e.attempts < SyncEngine.maxAttempts), isTrue);
    expect(SyncEngine.isPermanent(const PostgrestException(message: '', code: '23503')), isFalse);
    expect(SyncEngine.isPermanent(const PostgrestException(message: '', code: '42501')), isTrue);
    expect(SyncEngine.isPermanent(const SocketException('x')), isFalse);
  });

  test('retryParked revives parked changes (e.g. after the server was fixed)', () async {
    await items.save(ItemDraft(name: 'Ladder'));
    remote.failWith = const PostgrestException(message: 'denied', code: '42501');
    await SyncEngine(db, remote).pushAll();
    remote.failWith = null;
    await SyncEngine(db, remote).pushAll();
    expect(remote.tables['items'], isNull, reason: 'parked entries are skipped');

    final revived = await SyncEngine(db, remote).retryParked();
    expect(revived, greaterThan(0));
    await SyncEngine(db, remote).pushAll();
    expect(remote.tables['items']!.values.single['name'], 'Ladder');
  });

  test('one failing table no longer stops the others from downloading', () async {
    final now = DateTime.now().toUtc().toIso8601String();
    remote.tables['items'] = {'r1': _remoteItem('r1', 'Kettle', now)};
    remote.failFetchFor.add('homes');
    final report = await SyncEngine(db, remote).pullAll();
    expect(report.pullErrors.single, startsWith('Home: '));
    expect((await db.select(db.items).get()).single.name, 'Kettle');
  });

  test('a new phone / reinstall restores everything from the cloud', () async {
    final home = await locations.createHome(name: 'Flat');
    final room = await locations.createRoom(homeId: home, name: 'Kitchen');
    await items.save(ItemDraft(name: 'Blender', place: ItemPlace(homeId: home, roomId: room)));
    await SyncEngine(db, remote).run();

    final phone2 = newTestDb();
    addTearDown(phone2.close);
    final report = await SyncEngine(phone2, remote).run();
    expect(report.hasErrors, isFalse);
    expect((await phone2.select(phone2.homes).get()).single.name, 'Flat');
    expect((await phone2.select(phone2.rooms).get()).single.name, 'Kitchen');
    final restored = (await phone2.select(phone2.items).get()).single;
    expect(restored.name, 'Blender');
    expect(restored.roomId, room);

    // A change on phone 2 reaches phone 1.
    await ItemRepository(testContext(phone2), ImageService()).save(ItemDraft(id: restored.id, name: 'Blender (red)', place: ItemPlace(homeId: home, roomId: room)));
    await SyncEngine(phone2, remote).run();
    await SyncEngine(db, remote).run();
    expect((await db.select(db.items).get()).single.name, 'Blender (red)');
  });

  test('queueMissingUploads re-queues rows the cloud never received', () async {
    final home = await locations.createHome(name: 'Home');
    await items.save(ItemDraft(name: 'Already synced', place: ItemPlace(homeId: home)));
    await SyncEngine(db, remote).pushAll();
    await items.save(ItemDraft(name: 'Stranded'));
    // Simulate a change an older version abandoned: it is no longer in the outbox.
    await db.delete(db.syncOutbox).go();

    final queued = await SyncEngine(db, remote).queueMissingUploads(testUserId);
    expect(queued, greaterThanOrEqualTo(1));
    final queuedIds = (await db.select(db.syncOutbox).get()).map((e) => e.rowId).toSet();
    final stranded = (await db.select(db.items).get()).firstWhere((i) => i.name == 'Stranded');
    final synced = (await db.select(db.items).get()).firstWhere((i) => i.name == 'Already synced');
    expect(queuedIds, contains(stranded.id));
    expect(queuedIds, isNot(contains(synced.id)));

    await SyncEngine(db, remote).pushAll();
    expect(remote.tables['items']!.values.map((r) => r['name']), containsAll(['Already synced', 'Stranded']));
  });

  test('viewers cannot change shared homes; their own homes still work', () async {
    const ownerId = '22222222-2222-4222-8222-222222222222';
    final sharedHome = await LocationRepository(testContext(db, userId: ownerId)).createHome(name: 'Parents');
    await db.customStatement(
      "INSERT INTO household_cache (household_id, user_id, household_name, role) VALUES ('h1', ?, 'Family', 'viewer')",
      [testUserId],
    );
    expect(() => items.save(ItemDraft(name: 'Nope', place: ItemPlace(homeId: sharedHome))), throwsA(isA<Object>()));
    expect(() => locations.createRoom(homeId: sharedHome, name: 'Nope'), throwsA(isA<Object>()));

    final mine = await locations.createHome(name: 'Mine');
    await items.save(ItemDraft(name: 'My own', place: ItemPlace(homeId: mine)));
    expect((await db.select(db.items).get()).map((i) => i.name), ['My own']);
  });

  test('database helper exposes custom statements', () async {
    final rows = await db.customSelect('SELECT COUNT(*) AS c FROM categories').getSingle();
    expect(rows.read<int>('c'), 10);
    expect(const Variable<int>(1).value, 1);
  });

  // ---------------------------------------------------------------- 1.0.3 regressions

  test('a room waits for its home: it is never sent before the home reached the cloud', () async {
    final home = await locations.createHome(name: 'Home');
    await locations.createRoom(homeId: home, name: 'Kitchen');
    final remote2 = _FailTables({'homes'});
    final report = await SyncEngine(db, remote2, userId: testUserId).pushAll();
    expect(remote2.tables['rooms'], isNull, reason: 'room must not be attempted while its home is failing');
    expect(report.failed, 1);
    expect(report.waiting, greaterThan(0));
    expect(report.firstError, startsWith('Home: '));
    final room = (await db.select(db.syncOutbox).get()).firstWhere((e) => e.entity == 'rooms');
    expect(room.attempts, 0, reason: 'waiting is not a failure and never parks the room');
    expect(room.lastError, 'Waiting for its home to upload first');
  });

  test('Retry really retries: back-off and parked entries are sent at once, then the error is gone', () async {
    final home = await locations.createHome(name: 'Home');
    await locations.createRoom(homeId: home, name: 'Kitchen');
    // The server refused the home (the 1.0.2 RLS bug): home parked, room waiting.
    final broken = _FailTables({'homes'}, code: '42501');
    await SyncEngine(db, broken, userId: testUserId).pushAll();
    expect((await db.select(db.syncOutbox).get()).firstWhere((e) => e.entity == 'homes').attempts, SyncEngine.maxAttempts);

    // Server fixed (SQL 1.0.3). A plain sync skips the parked home...
    final fixed = FakeRemote();
    var report = await SyncEngine(db, fixed, userId: testUserId).pushAll();
    expect(fixed.tables['rooms'], isNull);
    // ...the Retry button sends everything, parents first, in one go.
    await SyncEngine(db, fixed, userId: testUserId).retryAllNow();
    report = await SyncEngine(db, fixed, userId: testUserId).pushAll();
    expect(report.failed, 0);
    expect(report.waiting, 0);
    expect(fixed.tables['homes']!.length, 1);
    expect(fixed.tables['rooms']!.values.single['name'], 'Kitchen');
    expect(await outboxCount(), 0);
  });

  test('a child refused because the cloud lacks its parent re-queues the parent, then both upload', () async {
    final home = await locations.createHome(name: 'Home');
    await locations.createRoom(homeId: home, name: 'Kitchen');
    // An older version dropped the home's queue entry: only the room is queued.
    await db.customStatement("DELETE FROM sync_outbox WHERE entity = 'homes'");
    final server = _ParentCheckingRemote();
    final report = await SyncEngine(db, server, userId: testUserId).pushAll();
    expect(server.tables['homes']!.containsKey(home), isTrue, reason: 'home was re-queued and uploaded');
    expect(server.tables['rooms']!.values.single['name'], 'Kitchen');
    expect(report.failed, 0);
    expect(await outboxCount(), 0);
  });

  test('retries never duplicate rows (same client id is upserted)', () async {
    final home = await locations.createHome(name: 'Home');
    await locations.createRoom(homeId: home, name: 'Kitchen');
    await SyncEngine(db, remote).pushAll();
    await db.customStatement("INSERT INTO sync_outbox (entity, row_id, op, attempts, created_at) "
        "SELECT 'rooms', id, 'upsert', 0, '2026-01-01' FROM rooms");
    await SyncEngine(db, remote).pushAll();
    expect(remote.tables['rooms']!.length, 1);
  });
}

/// Fails uploads to the given tables (e.g. the server refusing new homes).
class _FailTables extends FakeRemote {
  _FailTables(this.failing, {this.code = '08006'});
  final Set<String> failing;
  final String code;

  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {
    if (failing.contains(table)) throw PostgrestException(message: 'refused', code: code);
    return super.upsert(table, row);
  }
}

/// Like the real server: a room is refused (RLS) unless its home exists.
class _ParentCheckingRemote extends FakeRemote {
  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {
    if (table == 'rooms' && !(tables['homes']?.containsKey(row['home_id']) ?? false)) {
      throw const PostgrestException(message: 'new row violates row-level security policy', code: '42501');
    }
    return super.upsert(table, row);
  }
}

Map<String, dynamic> _remoteItem(String id, String name, String clientUpdatedAt) => {
      'id': id, 'owner_id': testUserId, 'home_id': null, 'room_id': null, 'storage_location_id': null,
      'category_id': null, 'name': name, 'description': null, 'quantity': 1, 'condition': 'good',
      'purchase_date': null, 'purchase_price': null, 'currency': null, 'serial_number': null,
      'warranty_expires_on': null, 'expires_on': null, 'notes': null, 'status': 'active', 'missing_since': null,
      'archived_at': null, 'created_by': testUserId, 'updated_by': testUserId, 'created_at': clientUpdatedAt,
      'updated_at': DateTime.now().toUtc().toIso8601String(), 'client_updated_at': clientUpdatedAt, 'deleted_at': null,
    };
