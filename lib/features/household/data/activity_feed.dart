import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/history_writer.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';

/// Filter for the activity feed.
class ActivityFilter {
  const ActivityFilter({this.actorId, this.sharedHomesOnly = false, this.limit = 300});
  final String? actorId;
  final bool sharedHomesOnly;
  final int limit;

  @override
  bool operator ==(Object other) =>
      other is ActivityFilter && other.actorId == actorId && other.sharedHomesOnly == sharedHomesOnly && other.limit == limit;

  @override
  int get hashCode => Object.hash(actorId, sharedHomesOnly, limit);
}

/// Activity entries the user can see (only rows synced to this device —
/// the server's row level security decides what arrives).
Stream<List<HistoryEntry>> watchActivity(AppDatabase db, ActivityFilter f) {
  final q = db.select(db.itemHistory)..where((t) => t.deletedAt.isNull());
  if (f.actorId != null) q.where((t) => t.actorId.equals(f.actorId!));
  if (f.sharedHomesOnly) {
    final shared = db.selectOnly(db.homes)
      ..addColumns([db.homes.id])
      ..where(db.homes.householdId.isNotNull() & db.homes.deletedAt.isNull());
    q.where((t) => t.homeId.isInQuery(shared));
  }
  q
    ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
    ..limit(f.limit);
  return q.watch();
}

final activityProvider = StreamProvider.autoDispose.family<List<HistoryEntry>, ActivityFilter>(
  (ref, f) => watchActivity(ref.watch(databaseProvider), f),
);

/// Distinct actors that appear in the history (for filter chips).
final activityActorsProvider = StreamProvider.autoDispose<List<(String, String)>>((ref) {
  final db = ref.watch(databaseProvider);
  return db
      .customSelect(
        'SELECT actor_id, MAX(actor_name) AS name FROM item_history '
        'WHERE actor_id IS NOT NULL AND deleted_at IS NULL GROUP BY actor_id ORDER BY name',
        readsFrom: {db.itemHistory},
      )
      .watch()
      .map((rows) => rows.map((r) => (r.read<String>('actor_id'), r.readNullable<String>('name') ?? 'Someone')).toList());
});

/// Human sentence for an entry, e.g. "moved Passport".
String activitySentence(HistoryEntry e) {
  final item = e.itemName ?? 'an item';
  return switch (e.event) {
    HistoryEvents.created => 'added $item',
    HistoryEvents.updated => 'edited $item',
    HistoryEvents.moved => 'moved $item',
    HistoryEvents.favorited => 'favorited $item',
    HistoryEvents.unfavorited => 'unfavorited $item',
    HistoryEvents.markedMissing => 'marked $item as missing',
    HistoryEvents.found => 'found $item',
    HistoryEvents.archived => 'archived $item',
    HistoryEvents.restored => 'restored $item',
    HistoryEvents.deleted => 'deleted $item',
    HistoryEvents.lent => 'lent out $item',
    HistoryEvents.returned => 'got back $item',
    HistoryEvents.photoAdded => 'added a photo to $item',
    _ => 'updated $item',
  };
}
