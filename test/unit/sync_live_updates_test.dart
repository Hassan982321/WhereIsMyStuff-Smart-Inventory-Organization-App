import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:where_is_my_stuff/core/auth/app_session.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/core/sync/sync_engine.dart';
import 'package:where_is_my_stuff/features/items/data/catalog_provider.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/catalog.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';

import '../helpers/test_db.dart';
import 'sync_engine_test.dart' show FakeRemote;

/// 1.0.4: data must appear on screen right after login, and changes from one
/// device must reach another — all without restarting the app.
///
/// "Screens" here are the exact stream the Home / Items / Locations screens
/// use (`watchCatalog`), so a test passes only if the UI would redraw.
void main() {
  const owner = testUserId;
  const member = '22222222-2222-4222-8222-222222222222';

  late FakeRemote cloud;
  final dbs = <AppDatabase>[];
  final subs = <StreamSubscription<Object?>>[];

  setUp(() => cloud = FakeRemote());
  tearDown(() async {
    for (final s in subs) {
      unawaited(s.cancel());
    }
    subs.clear();
    for (final d in dbs) {
      await d.close();
    }
    dbs.clear();
  });

  AppDatabase phone() {
    final d = newTestDb();
    dbs.add(d);
    return d;
  }

  /// Follows the screens' data stream and returns the latest catalog.
  Future<Catalog Function()> watchScreens(AppDatabase db, String uid) async {
    Catalog? latest;
    subs.add(watchCatalog(db, uid).listen((c) => latest = c));
    await pumpEventQueue();
    return () => latest!;
  }

  Future<void> settleStreams() => pumpEventQueue(times: 50);

  ItemView item(Catalog c, String id) => c.byId[id]!;

  test('login with existing cloud data: Home shows rooms and items at once, no restart', () async {
    // Data saved earlier from another phone.
    final old = phone();
    final ctx = testContext(old);
    final home = await LocationRepository(ctx).createHome(name: 'Flat');
    final room = await LocationRepository(ctx).createRoom(homeId: home, name: 'Kitchen');
    final spot = await LocationRepository(ctx).createSpot(roomId: room, name: 'Top shelf');
    final id = await ItemRepository(ctx, ImageService())
        .save(ItemDraft(name: 'Kettle', place: ItemPlace(homeId: home, roomId: room, spotId: spot)));
    await SyncEngine(old, cloud, userId: owner).pushAll();

    // Fresh install: empty database, Home is already on screen and listening.
    final fresh = phone();
    final screen = await watchScreens(fresh, owner);
    expect(screen().all, isEmpty);

    // The first sync after login downloads everything...
    final report = await SyncEngine(fresh, cloud, userId: owner).run();
    expect(report.pulled, greaterThan(0));
    await settleStreams();

    // ...and the screen updates by itself. Before 1.0.4 it stayed empty until
    // the app was restarted, because downloaded rows did not notify the UI.
    expect(screen().byId.containsKey(id), isTrue, reason: 'item visible without restart');
    expect(item(screen(), id).item.roomId, room);
    expect(screen().locations.homes.map((h) => h.id), contains(home));
    expect(screen().locations.roomById.containsKey(room), isTrue);
  });

  test('logout, then login with a different account: only that account’s data is shown', () async {
    const a = AppSession(status: SessionStatus.signedIn, userId: owner);
    const b = AppSession(status: SessionStatus.signedIn, userId: member);
    expect(a.databaseName, isNot(b.databaseName), reason: 'one local database per account');

    final cloudA = FakeRemote();
    final cloudB = FakeRemote(); // what RLS lets account B see
    final pa = phone();
    final itemA = await ItemRepository(testContext(pa), ImageService()).save(ItemDraft(name: 'A’s passport'));
    await SyncEngine(pa, cloudA, userId: owner).pushAll();
    final pb = phone();
    final itemB = await ItemRepository(testContext(pb, userId: member), ImageService()).save(ItemDraft(name: 'B’s laptop'));
    await SyncEngine(pb, cloudB, userId: member).pushAll();

    // Same phone: B logs in after A logged out → B's database, B's data only.
    final phoneDbB = phone();
    final screen = await watchScreens(phoneDbB, member);
    await SyncEngine(phoneDbB, cloudB, userId: member).run();
    await settleStreams();
    expect(screen().byId.keys, contains(itemB));
    expect(screen().byId.keys, isNot(contains(itemA)));
  });

  test('item toggle (Missing) updates the screen immediately and starts an upload', () async {
    final db = phone();
    final repo = ItemRepository(testContext(db), ImageService());
    final id = await repo.save(ItemDraft(name: 'Drill'));
    final screen = await watchScreens(db, owner);

    // The automatic upload listens to the outbox; it must hear the change.
    var outboxSignals = 0;
    subs.add(db.tableUpdates(TableUpdateQuery.onTable(db.syncOutbox)).listen((_) => outboxSignals++));

    await repo.markMissing(id);
    await settleStreams();
    expect(item(screen(), id).isMissing, isTrue, reason: 'UI shows the new state at once');
    expect(outboxSignals, greaterThan(0), reason: 'upload is triggered right after the change');
    expect(await SyncEngine(db, cloud).hasDueChanges(), isTrue);

    await SyncEngine(db, cloud).pushAll();
    expect(cloud.tables['items']![id]!['status'], 'missing', reason: 'saved to the cloud');
    expect(await SyncEngine(db, cloud).hasDueChanges(), isFalse);
  });

  test('shared household: a change on one device appears on the other without restarting', () async {
    // Owner's phone creates a shared item; member's phone has it already.
    final ownerPhone = phone();
    final memberPhone = phone();
    final id = await ItemRepository(testContext(ownerPhone), ImageService()).save(ItemDraft(name: 'Ladder'));
    await SyncEngine(ownerPhone, cloud, userId: owner).run();
    await SyncEngine(memberPhone, cloud, userId: member).run();
    final memberScreen = await watchScreens(memberPhone, member);
    final ownerScreen = await watchScreens(ownerPhone, owner);
    expect(item(memberScreen(), id).isMissing, isFalse);

    // Member marks it missing (UI instant), it uploads...
    await ItemRepository(testContext(memberPhone, userId: member), ImageService()).markMissing(id);
    await SyncEngine(memberPhone, cloud, userId: member).run();
    // ...Realtime tells the owner's phone, which downloads it.
    await SyncEngine(ownerPhone, cloud, userId: owner).run();
    await settleStreams();
    expect(item(ownerScreen(), id).isMissing, isTrue, reason: 'owner sees it without restart');

    // And back the other way.
    await ItemRepository(testContext(ownerPhone), ImageService()).markFound(id);
    await SyncEngine(ownerPhone, cloud, userId: owner).run();
    await SyncEngine(memberPhone, cloud, userId: member).run();
    await settleStreams();
    expect(item(memberScreen(), id).isMissing, isFalse);
  });

  test('offline toggle is kept and syncs when the connection returns', () async {
    final db = phone();
    final repo = ItemRepository(testContext(db), ImageService());
    final id = await repo.save(ItemDraft(name: 'Tent'));
    await SyncEngine(db, cloud).pushAll();

    cloud.failWith = const SocketException('offline');
    await repo.markMissing(id);
    final r = await SyncEngine(db, cloud).pushAll();
    expect(r.failed, greaterThan(0));
    expect((await db.select(db.items).get()).single.status, 'missing', reason: 'local change kept offline');
    expect(cloud.tables['items']![id]!['status'], 'active');

    cloud.failWith = null; // back online: the connectivity listener runs Sync (retries now)
    await SyncEngine(db, cloud).retryAllNow();
    await SyncEngine(db, cloud).pushAll();
    expect(cloud.tables['items']![id]!['status'], 'missing');
  });

  test('a refused update is not silently lost; Discard restores the cloud version', () async {
    final db = phone();
    final repo = ItemRepository(testContext(db), ImageService());
    final id = await repo.save(ItemDraft(name: 'Camera'));
    await SyncEngine(db, cloud).pushAll();

    cloud.failWith = const PostgrestException(message: 'denied', code: '42501');
    await repo.markMissing(id);
    final r = await SyncEngine(db, cloud).pushAll();
    expect(r.failed, 1);
    expect(r.firstError, contains('[42501]'), reason: 'the real error is reported');
    final parked = (await db.select(db.syncOutbox).get()).firstWhere((e) => e.entity == 'items');
    expect(parked.attempts, SyncEngine.maxAttempts);
    expect((await db.select(db.items).get()).single.status, 'missing', reason: 'not silently reverted');

    // User chooses Discard: the cloud version comes back.
    cloud.failWith = null;
    final screen = await watchScreens(db, owner);
    final engine = SyncEngine(db, cloud);
    expect(await engine.discardRefused(), greaterThan(0));
    await engine.run();
    await settleStreams();
    expect(item(screen(), id).isMissing, isFalse);
    expect(cloud.tables['items']![id]!['status'], 'active');
  });

  test('a stale download never overwrites a newer change', () async {
    final db = phone();
    final repo = ItemRepository(testContext(db), ImageService());
    final id = await repo.save(ItemDraft(name: 'Bike'));
    await SyncEngine(db, cloud).pushAll();
    final old = Map<String, dynamic>.of(cloud.tables['items']![id]!);

    await repo.markMissing(id);
    await SyncEngine(db, cloud).pushAll(); // uploaded: nothing pending any more

    // A late response carrying the older copy (newer server timestamp, older edit).
    cloud.tables['items']![id] = {...old, 'updated_at': DateTime.now().toUtc().add(const Duration(seconds: 5)).toIso8601String()};
    await SyncEngine(db, cloud).pullAll();
    expect((await db.select(db.items).get()).single.status, 'missing');
  });

  test('rows owned by another member are uploaded as UPDATE, own rows as upsert', () {
    expect(SupabaseSyncRemote.useUpdateFor({'id': 'x', 'owner_id': owner}, member), isTrue);
    expect(SupabaseSyncRemote.useUpdateFor({'id': 'x', 'owner_id': member}, member), isFalse);
    expect(SupabaseSyncRemote.useUpdateFor({'id': 'x', 'home_id': 'h'}, member), isFalse, reason: 'rooms: no owner column');
    expect(SupabaseSyncRemote.useUpdateFor({'id': 'x', 'owner_id': owner}, null), isFalse);
  });
}
