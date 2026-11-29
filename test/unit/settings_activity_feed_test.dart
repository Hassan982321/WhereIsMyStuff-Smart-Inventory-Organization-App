import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/data/history_writer.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/features/household/data/activity_feed.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  final t0 = DateTime.utc(2026, 11, 1, 10);

  Future<void> home(String id, {String? household}) => db.into(db.homes).insert(HomesCompanion.insert(
        id: id,
        ownerId: testUserId,
        householdId: Value(household),
        name: id,
        createdAt: t0,
        updatedAt: t0,
        clientUpdatedAt: t0,
      ));

  Future<void> entry(String id, {required String actor, required String event, String? homeId, required int minutes}) =>
      db.into(db.itemHistory).insert(ItemHistoryCompanion.insert(
            id: id,
            itemId: 'item-$id',
            homeId: Value(homeId),
            actorId: Value(actor),
            actorName: Value(actor == testUserId ? 'Me' : 'Ali'),
            itemName: const Value('Passport'),
            event: event,
            occurredAt: t0.add(Duration(minutes: minutes)),
            createdAt: t0,
            updatedAt: t0,
            clientUpdatedAt: t0,
          ));

  setUp(() async {
    db = newTestDb();
    await home('private');
    await home('shared', household: 'hh1');
    await entry('a', actor: testUserId, event: HistoryEvents.created, homeId: 'private', minutes: 1);
    await entry('b', actor: 'ali', event: HistoryEvents.moved, homeId: 'shared', minutes: 2);
    await entry('c', actor: testUserId, event: HistoryEvents.updated, homeId: 'shared', minutes: 3);
  });
  tearDown(() => db.close());

  test('newest first', () async {
    final rows = await watchActivity(db, const ActivityFilter()).first;
    expect(rows.map((e) => e.id), ['c', 'b', 'a']);
  });

  test('filter by actor', () async {
    final rows = await watchActivity(db, const ActivityFilter(actorId: 'ali')).first;
    expect(rows.map((e) => e.id), ['b']);
  });

  test('shared homes only excludes private homes', () async {
    final rows = await watchActivity(db, const ActivityFilter(sharedHomesOnly: true)).first;
    expect(rows.map((e) => e.id), ['c', 'b']);
  });

  test('sentences describe events', () async {
    final rows = await watchActivity(db, const ActivityFilter()).first;
    expect(activitySentence(rows.last), 'added Passport');
    expect(activitySentence(rows[1]), 'moved Passport');
  });
}
