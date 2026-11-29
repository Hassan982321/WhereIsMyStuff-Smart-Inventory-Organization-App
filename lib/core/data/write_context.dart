import 'package:drift/drift.dart' show Variable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_controller.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../errors/failure.dart';
import '../sync/outbox.dart';

/// Who is writing, and whether changes should be queued for sync.
/// Every repository receives one so rows are stamped consistently.
class WriteContext {
  const WriteContext({
    required this.db,
    required this.userId,
    required this.actorName,
    required this.syncEnabled,
  });

  final AppDatabase db;
  final String userId;
  final String actorName;

  /// False in guest mode: nothing is queued (data stays on the device).
  final bool syncEnabled;

  Future<void> enqueue(String entity, String rowId, {String op = 'upsert'}) async {
    if (syncEnabled) await enqueueSync(db, entity, rowId, op: op);
  }

  static const viewerMessage =
      'You have view-only access to this shared home. Ask the household owner or an admin to make you a member.';

  /// True when I am a read-only viewer in my household (cached roster).
  Future<bool> _isViewer() async {
    if (!syncEnabled) return false;
    final r = await db
        .customSelect('SELECT role FROM household_cache WHERE user_id = ? LIMIT 1', variables: [Variable(userId)])
        .getSingleOrNull();
    return r?.data['role'] == 'viewer';
  }

  /// Viewers may not change anything in homes shared by others. The server
  /// enforces the same rule (RLS); checking here gives a clear message
  /// instead of a change that can never sync.
  Future<void> ensureCanWriteHome(String? homeId) async {
    if (homeId == null || !await _isViewer()) return;
    final h = await db.customSelect('SELECT owner_id FROM homes WHERE id = ?', variables: [Variable(homeId)]).getSingleOrNull();
    if (h != null && h.data['owner_id'] != userId) throw const AppException(viewerMessage);
  }

  /// Same check for rows that belong to a home ([table] must have `home_id`).
  Future<void> ensureCanWriteRows(String table, Iterable<String> ids) async {
    if (!await _isViewer()) return;
    for (final id in ids) {
      final r = await db.customSelect('SELECT home_id FROM $table WHERE id = ?', variables: [Variable(id)]).getSingleOrNull();
      await ensureCanWriteHome(r?.data['home_id'] as String?);
    }
  }
}

final writeContextProvider = Provider<WriteContext>((ref) {
  final session = ref.watch(sessionProvider);
  return WriteContext(
    db: ref.watch(databaseProvider),
    userId: session.ownerId,
    actorName: session.actorName,
    syncEnabled: session.isSignedIn,
  );
});
