import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../utils/ids.dart';

/// Records that a row must be pushed. Call inside the same transaction as the
/// write so a crash can never lose a change. Re-queuing the same row resets its
/// retry counter (the latest state is always what gets pushed).
///
/// Notifies Drift watchers of `sync_outbox`, which is what starts an upload a
/// moment after every change (see SyncController).
Future<void> enqueueSync(AppDatabase db, String entity, String rowId, {String op = 'upsert'}) {
  return db.customInsert(
    'INSERT INTO sync_outbox (entity, row_id, op, attempts, next_attempt_at, last_error, created_at) '
    'VALUES (?, ?, ?, 0, NULL, NULL, ?) '
    'ON CONFLICT (entity, row_id, op) DO UPDATE SET attempts = 0, next_attempt_at = NULL, last_error = NULL',
    variables: [Variable(entity), Variable(rowId), Variable(op), Variable(nowUtc().toIso8601String())],
    updates: {db.syncOutbox},
  );
}

/// Number of changes waiting to be synchronized.
Stream<int> watchPendingCount(AppDatabase db) {
  final count = db.syncOutbox.id.count();
  return (db.selectOnly(db.syncOutbox)..addColumns([count])).map((r) => r.read(count) ?? 0).watchSingle();
}

/// Row ids that still have unsynchronized local changes for [entity].
Future<Set<String>> pendingRowIds(AppDatabase db, String entity) async {
  final rows = await (db.select(db.syncOutbox)..where((o) => o.entity.equals(entity))).get();
  return rows.map((r) => r.rowId).toSet();
}
