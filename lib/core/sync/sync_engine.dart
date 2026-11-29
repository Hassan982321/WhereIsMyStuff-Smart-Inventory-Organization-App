import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide TableUpdate;

import '../database/app_database.dart';
import '../errors/failure.dart';
import '../utils/ids.dart';
import 'sync_tables.dart';

/// Abstraction over the remote side so the engine can be unit tested.
abstract interface class SyncRemote {
  Future<void> upsert(String table, Map<String, Object?> row);
  Future<void> delete(String table, String id);
  Future<List<Map<String, dynamic>>> fetchChanged(String table, DateTime since, int offset, int limit);
  Future<void> uploadFile(String bucket, String path, File file, String contentType);

  /// Ids of every row of [table] the current user can see (RLS-filtered).
  Future<Set<String>> fetchVisibleIds(String table);
}

class SupabaseSyncRemote implements SyncRemote {
  SupabaseSyncRemote(this.client);
  final SupabaseClient client;

  /// Rows I own (or that have no owner column) are sent as an upsert, which
  /// creates them the first time. A row owned by someone else (a household
  /// member's shared item) is sent as a plain UPDATE: PostgreSQL checks the
  /// INSERT policy (owner_id = me) even when an upsert only updates, so before
  /// 1.0.4 every member's change to another member's item was refused.
  /// The UPDATE is still checked by RLS (members yes, viewers no).
  @override
  Future<void> upsert(String table, Map<String, Object?> row) async {
    if (!useUpdateFor(row, client.auth.currentUser?.id)) {
      await client.from(table).upsert(row);
      return;
    }
    final changes = Map<String, Object?>.of(row)..remove('id');
    final accepted = await client.from(table).update(changes).eq('id', row['id'] as Object).select('id');
    if (accepted.isEmpty) {
      throw const PostgrestException(
        message: 'This shared record could not be changed: no permission, or it was deleted',
        code: '42501',
      );
    }
  }

  /// True when [row] belongs to another user and must be updated, not upserted.
  static bool useUpdateFor(Map<String, Object?> row, String? me) {
    final owner = row['owner_id'];
    return me != null && owner is String && owner.isNotEmpty && owner != me;
  }

  @override
  Future<void> delete(String table, String id) => client.from(table).delete().eq('id', id);

  @override
  Future<List<Map<String, dynamic>>> fetchChanged(String table, DateTime since, int offset, int limit) async {
    final rows = await client
        .from(table)
        .select()
        .gte('updated_at', since.toUtc().toIso8601String())
        .order('updated_at')
        .order('id')
        .range(offset, offset + limit - 1);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<Set<String>> fetchVisibleIds(String table) async {
    // PostgREST caps responses (1000 rows by default), so read in pages.
    const page = 1000;
    final ids = <String>{};
    for (var from = 0; ; from += page) {
      final rows = await client.from(table).select('id').order('id').range(from, from + page - 1);
      for (final r in rows) {
        ids.add(r['id'] as String);
      }
      if (rows.length < page) break;
    }
    return ids;
  }

  @override
  Future<void> uploadFile(String bucket, String path, File file, String contentType) async {
    await client.storage
        .from(bucket)
        .upload(path, file, fileOptions: FileOptions(upsert: true, contentType: contentType));
  }
}

class SyncReport {
  const SyncReport({
    this.pushed = 0,
    this.pulled = 0,
    this.failed = 0,
    this.conflictsResolved = 0,
    this.pullErrors = const [],
    this.waiting = 0,
    this.firstError,
  });
  final int pushed;
  final int pulled;
  final int failed;
  final int conflictsResolved;

  /// Downloads that failed this run, e.g. "Room: [reason]" (the others still synced).
  final List<String> pullErrors;

  /// Changes held back because their parent has not reached the cloud yet.
  final int waiting;

  /// The first upload error of this run, e.g. "Room: [server message]".
  final String? firstError;

  bool get hasErrors => failed > 0 || pullErrors.isNotEmpty;

  @override
  String toString() =>
      'pushed=$pushed pulled=$pulled failed=$failed waiting=$waiting conflicts=$conflictsResolved pullErrors=$pullErrors';
}

/// Offline-first synchronization:
///
/// 1. **Push** — every outbox entry sends the row's *current* local state as an
///    upsert by client UUID (idempotent; retries never duplicate). Files are
///    uploaded after their row. Temporary failures (no network, expired
///    session, table not created yet, parent row not uploaded yet) back off
///    exponentially but are **never abandoned**. Permanent errors
///    (permission/validation) are parked and retried automatically on the
///    next app start, sign-in or manual "Sync now" ([retryParked]).
/// 2. **Pull** — per table, rows with `updated_at >= cursor - 30 s` are fetched
///    in pages (the overlap absorbs commit-order skew) and upserted locally.
/// 3. **Conflicts** — record-level last-write-wins on `client_updated_at`: a
///    pulled row replaces a row with pending local changes only when it is
///    newer; otherwise the local version is pushed next time and wins. The
///    server has the same guard (`lww_guard` trigger).
///
/// Local data is never deleted because a sync step failed.
class SyncEngine {
  SyncEngine(this.db, this.remote, {this.userId});

  final AppDatabase db;
  final SyncRemote remote;

  /// Signed-in user; lets the engine re-queue lost parent rows they own.
  final String? userId;

  static const pageSize = 500;
  static const overlap = Duration(seconds: 30);

  /// Entries with this many attempts are *parked* (permanent error). Temporary
  /// errors never reach it, so they keep retrying.
  static const maxAttempts = 8;
  static const maxBackoff = Duration(minutes: 15);

  /// Whether [err] will fail again no matter how often it is retried.
  /// A missing parent row (23503) is temporary: the parent may still be queued.
  static bool isPermanent(Object err) {
    if (err is! PostgrestException) return false;
    final code = err.code ?? '';
    if (code == '23503') return false;
    return code == '42501' || code.startsWith('22') || code.startsWith('23');
  }

  /// Makes parked entries eligible again (e.g. after the server was fixed or
  /// the user regained access). Returns how many were revived.
  Future<int> retryParked() {
    return db.customUpdate(
      'UPDATE sync_outbox SET attempts = 0, next_attempt_at = NULL WHERE attempts >= ?',
      variables: [const Variable(maxAttempts)],
      updates: {db.syncOutbox},
    );
  }

  Future<SyncReport> run() async {
    final push = await pushAll();
    final pull = await pullAll();
    return SyncReport(
      pushed: push.pushed,
      failed: push.failed,
      waiting: push.waiting,
      firstError: push.firstError,
      pulled: pull.pulled,
      conflictsResolved: pull.conflictsResolved,
      pullErrors: pull.pullErrors,
    );
  }

  // ------------------------------------------------------------------ push

  Future<SyncReport> pushAll() async {
    final order = {for (var i = 0; i < syncTables.length; i++) syncTables[i].name: i};
    int rank(OutboxEntry e) =>
        (order[e.entity] ?? 99) * 3 +
        (e.op == 'upload'
            ? 1
            : e.op == 'delete'
            ? 2
            : 0);

    var pushed = 0;
    var waiting = 0;
    final errors = <int, String>{}; // outbox id -> message, for entries still failing
    final done = <int>{};

    // Several passes: a child skipped because its parent was still queued is
    // sent in the same sync once the parent made it.
    for (var pass = 0; pass < 3; pass++) {
      final now = nowUtc();
      final all = await db.select(db.syncOutbox).get();
      // Every row that still has an upsert waiting (including parked or
      // backed-off ones): children of these rows must not be sent yet.
      final unresolved = {
        for (final e in all)
          if (e.op == 'upsert') '${e.entity}/${e.rowId}',
      };
      final entries =
          all
              .where((e) => !done.contains(e.id))
              .where((e) => e.attempts < maxAttempts)
              .where((e) => e.nextAttemptAt == null || !e.nextAttemptAt!.isAfter(now))
              .toList()
            ..sort((a, b) {
              final r = rank(a).compareTo(rank(b));
              return r != 0 ? r : a.id.compareTo(b.id);
            });

      var progress = false;
      waiting = 0;
      for (final e in entries) {
        final blocker = await _blockingParent(e, unresolved);
        if (blocker != null) {
          waiting++;
          // Retry the child when its parent is retried (not before), so a
          // waiting child never keeps the automatic upload spinning.
          final parent = await (db.select(db.syncOutbox)
                ..where((o) => o.entity.equals(blocker.entity) & o.rowId.equals(blocker.rowId) & o.op.equals('upsert')))
              .getSingleOrNull();
          final retryAt = parent == null
              ? null
              : parent.attempts >= maxAttempts
                  ? nowUtc().add(maxBackoff)
                  : parent.nextAttemptAt;
          await (db.update(db.syncOutbox)..where((o) => o.id.equals(e.id))).write(
            SyncOutboxCompanion(
              lastError: Value('Waiting for ${blocker.label} to upload first'),
              nextAttemptAt: Value(retryAt),
            ),
          );
          continue;
        }
        try {
          await _pushOne(e);
          await (db.delete(db.syncOutbox)..where((o) => o.id.equals(e.id))).go();
          if (e.op == 'upsert') unresolved.remove('${e.entity}/${e.rowId}');
          done.add(e.id);
          errors.remove(e.id);
          pushed++;
          progress = true;
        } catch (err) {
          done.add(e.id);
          // A child refused because the cloud lacks its parent: queue the
          // parent again (it may have been lost by an older version) and keep
          // the child as a temporary failure so it follows the parent.
          final requeued = await _requeueMissingParents(e, err);
          final permanent = isPermanent(err) && !requeued;
          // Temporary errors stay below maxAttempts so they are never abandoned.
          final attempts = permanent ? maxAttempts : min(e.attempts + 1, maxAttempts - 1);
          final backoff = requeued
              ? Duration.zero
              : Duration(seconds: min(maxBackoff.inSeconds, 5 * pow(3, min(e.attempts, 6)).toInt()));
          final message = '${_label(e.entity)}: ${syncErrorText(err)}';
          errors[e.id] = message;
          await (db.update(db.syncOutbox)..where((o) => o.id.equals(e.id))).write(
            SyncOutboxCompanion(
              attempts: Value(attempts),
              nextAttemptAt: Value(nowUtc().add(backoff)),
              lastError: Value(message),
            ),
          );
          if (requeued) {
            progress = true;
            done.remove(e.id); // Try the child again after its parent.
          }
        }
      }
      if (!progress || (waiting == 0 && errors.isEmpty)) break;
    }
    return SyncReport(pushed: pushed, failed: errors.length, waiting: waiting, firstError: errors.values.firstOrNull);
  }

  /// The real reason an upload failed, with the server's error code so it
  /// can be looked up (shown in the sync banner and Cloud backup screen).
  static String syncErrorText(Object err) {
    if (err is PostgrestException) {
      final code = err.code ?? '?';
      final text = code == '42501' && serverMessage(err) == null
          ? 'The cloud refused this upload (access rule).'
          : friendlyError(err);
      return '$text [$code]';
    }
    if (err is StorageException) return 'File upload failed: ${err.message} [${err.statusCode ?? 'storage'}]';
    return friendlyError(err);
  }

  static String _label(String table) => switch (table) {
    'homes' => 'Home',
    'rooms' => 'Room',
    'storage_locations' => 'Container',
    'items' => 'Item',
    'item_images' => 'Photo',
    'documents' => 'Document',
    'item_tags' => 'Item tag',
    'tags' => 'Tag',
    'categories' => 'Category',
    'reminders' => 'Reminder',
    'qr_codes' => 'QR code',
    'profiles' => 'Profile',
    _ => table.replaceAll('_', ' '),
  };

  Future<Map<String, Object?>?> _row(String table, String id) async {
    final rows = await db.customSelect('SELECT * FROM $table WHERE id = ?', variables: [Variable(id)]).get();
    return rows.isEmpty ? null : rows.first.data;
  }

  /// The parent that must reach the cloud before [e], if any.
  Future<({String label, String entity, String rowId})?> _blockingParent(OutboxEntry e, Set<String> unresolved) async {
    if (e.op == 'delete') return null;
    if (e.op == 'upload') {
      return unresolved.contains('${e.entity}/${e.rowId}')
          ? (label: 'its ${_label(e.entity).toLowerCase()} record', entity: e.entity, rowId: e.rowId)
          : null;
    }
    final table = syncTableNamed(e.entity);
    if (table.parents.isEmpty) return null;
    final row = await _row(table.name, e.rowId);
    if (row == null) return null;
    for (final p in table.parents.entries) {
      final id = row[p.key];
      if (id is String && id != e.rowId && unresolved.contains('${p.value}/$id')) {
        return (label: 'its ${_label(p.value).toLowerCase()}', entity: p.value, rowId: id);
      }
    }
    return null;
  }

  /// When the server refuses [e] (RLS 42501 or FK 23503) and a parent that
  /// exists on this phone and belongs to [userId] is not queued, queue that
  /// parent again. Returns true when something was queued.
  Future<bool> _requeueMissingParents(OutboxEntry e, Object err) async {
    final uid = userId;
    if (uid == null || e.op != 'upsert' || err is! PostgrestException) return false;
    if (err.code != '42501' && err.code != '23503') return false;
    final table = syncTableNamed(e.entity);
    final row = await _row(table.name, e.rowId);
    if (row == null) return false;
    var queued = false;
    for (final p in table.parents.entries) {
      final id = row[p.key];
      if (id is! String || id == e.rowId) continue;
      if (!await _ownedBy(p.value, id, uid)) continue;
      final already = await (db.select(
        db.syncOutbox,
      )..where((o) => o.entity.equals(p.value) & o.rowId.equals(id) & o.op.equals('upsert'))).getSingleOrNull();
      if (already != null) continue;
      await enqueueRow(p.value, id, 'upsert');
      queued = true;
    }
    return queued;
  }

  Future<bool> _ownedBy(String table, String id, String uid) async {
    final owner = syncTableNamed(table).ownerColumn;
    final where = switch (table) {
      'rooms' || 'storage_locations' => 'home_id IN (SELECT id FROM homes WHERE owner_id = ?)',
      'item_tags' => 'item_id IN (SELECT id FROM items WHERE owner_id = ?)',
      _ => owner == null ? null : '$owner = ?',
    };
    if (where == null) return false;
    final r = await db
        .customSelect('SELECT 1 FROM $table WHERE id = ? AND $where', variables: [Variable(id), Variable(uid)])
        .getSingleOrNull();
    return r != null;
  }

  /// Puts a row (back) in the upload queue, ready to send now.
  Future<void> enqueueRow(String entity, String rowId, String op) => db.customInsert(
        'INSERT INTO sync_outbox (entity, row_id, op, attempts, next_attempt_at, last_error, created_at) '
        'VALUES (?, ?, ?, 0, NULL, NULL, ?) '
        'ON CONFLICT (entity, row_id, op) DO UPDATE SET attempts = 0, next_attempt_at = NULL',
        variables: [Variable(entity), Variable(rowId), Variable(op), Variable(nowUtc().toIso8601String())],
        updates: {db.syncOutbox},
      );

  /// True when at least one queued change may be sent now.
  Future<bool> hasDueChanges() async {
    final r = await db.customSelect(
      'SELECT 1 FROM sync_outbox WHERE attempts < ? AND (next_attempt_at IS NULL OR next_attempt_at <= ?) LIMIT 1',
      variables: [const Variable(maxAttempts), Variable(nowUtc().toIso8601String())],
    ).getSingleOrNull();
    return r != null;
  }

  /// When the next backed-off change becomes due (null when none waits).
  Future<DateTime?> nextDueAt() async {
    final r = await db.customSelect(
      'SELECT MIN(next_attempt_at) AS t FROM sync_outbox WHERE attempts < ? AND next_attempt_at IS NOT NULL',
      variables: [const Variable(maxAttempts)],
    ).getSingleOrNull();
    return DateTime.tryParse('${r?.data['t']}');
  }

  /// Gives up changes the server refused for good (e.g. no permission) and
  /// restores the server's version of those records on the next download.
  /// Returns how many changes were discarded.
  Future<int> discardRefused() async {
    final parked = await (db.select(db.syncOutbox)..where((o) => o.attempts.isBiggerOrEqualValue(maxAttempts))).get();
    final tables = <String>{};
    await db.transaction(() async {
      for (final e in parked) {
        if (e.op == 'upsert') {
          // Let the server copy win when it is downloaded again.
          await db.customStatement(
              "UPDATE ${syncTableNamed(e.entity).name} SET client_updated_at = '1970-01-01T00:00:00.000Z' WHERE id = ?",
              [e.rowId]);
          tables.add(e.entity);
        }
        await (db.delete(db.syncOutbox)..where((o) => o.id.equals(e.id))).go();
      }
      for (final t in tables) {
        await (db.delete(db.syncCursors)..where((c) => c.entity.equals(t))).go();
      }
    });
    if (tables.isNotEmpty) db.notifyUpdates({for (final t in tables) TableUpdate(t)});
    return parked.length;
  }

  /// "Retry" button: every queued change is tried again right now, including
  /// parked ones and ones waiting in back-off.
  Future<int> retryAllNow() => db.customUpdate(
    'UPDATE sync_outbox SET attempts = CASE WHEN attempts >= ? THEN 0 ELSE attempts END, next_attempt_at = NULL',
    variables: [const Variable(maxAttempts)],
    updates: {db.syncOutbox},
  );

  Future<void> _pushOne(OutboxEntry e) async {
    final table = syncTableNamed(e.entity);
    if (e.op == 'delete') {
      await remote.delete(table.name, e.rowId);
      return;
    }
    final raw = await _row(table.name, e.rowId);
    if (raw == null) return; // Row was purged locally; nothing to send.

    if (e.op == 'upload') {
      final upload = table.upload;
      if (upload == null) return;
      final local = raw[upload.localPathColumn] as String?;
      final path = raw[upload.storagePathColumn] as String?;
      if (local == null || path == null) return;
      final file = File(local);
      if (!file.existsSync()) return;
      await remote.uploadFile(upload.bucket, path, file, _contentType(path, raw['mime_type'] as String?));
      return;
    }

    await remote.upsert(table.name, toRemoteRow(table, raw));
  }

  static String _contentType(String path, String? mime) {
    if (mime != null && mime.isNotEmpty) return mime;
    final p = path.toLowerCase();
    if (p.endsWith('.pdf')) return 'application/pdf';
    if (p.endsWith('.png')) return 'image/png';
    if (p.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  /// Local SQLite row → JSON for PostgREST.
  static Map<String, Object?> toRemoteRow(SyncTable table, Map<String, Object?> raw) {
    final out = <String, Object?>{};
    raw.forEach((k, v) {
      if (table.localOnlyColumns.contains(k)) return;
      if (table.boolColumns.contains(k)) {
        out[k] = v == null ? null : (v == 1 || v == true);
      } else if (table.jsonColumns.contains(k) && v is String) {
        out[k] = jsonDecode(v);
      } else {
        out[k] = v;
      }
    });
    return out;
  }

  // ------------------------------------------------------------------ pull

  /// Downloads every table. A failure in one table no longer stops the others
  /// (previously one error meant nothing after it was downloaded).
  Future<SyncReport> pullAll() async {
    var pulled = 0;
    var conflicts = 0;
    final errors = <String>[];
    for (final table in syncTables) {
      try {
        final r = await pullTable(table);
        pulled += r.pulled;
        conflicts += r.conflictsResolved;
      } on SocketException {
        rethrow; // Offline: stop, nothing else will work either.
      } catch (e) {
        errors.add('${_label(table.name)}: ${friendlyError(e)}');
      }
    }
    return SyncReport(pulled: pulled, conflictsResolved: conflicts, pullErrors: errors);
  }

  Future<SyncReport> pullTable(SyncTable table) async {
    final cursorRow = await (db.select(db.syncCursors)..where((c) => c.entity.equals(table.name))).getSingleOrNull();
    final since = (cursorRow?.lastPulledAt ?? DateTime.utc(1970)).subtract(overlap);
    final localColumns = await _columnsOf(table.name);

    var offset = 0;
    var pulled = 0;
    var conflicts = 0;
    DateTime? maxSeen = cursorRow?.lastPulledAt;

    while (true) {
      final page = await remote.fetchChanged(table.name, since, offset, pageSize);
      if (page.isEmpty) break;
      for (final row in page) {
        final applied = await _applyRemote(table, localColumns, row);
        if (applied == _Apply.applied) pulled++;
        if (applied == _Apply.conflictRemoteWon) {
          pulled++;
          conflicts++;
        }
        final u = DateTime.tryParse('${row['updated_at']}');
        if (u != null && (maxSeen == null || u.isAfter(maxSeen))) maxSeen = u.toUtc();
      }
      if (page.length < pageSize) break;
      offset += pageSize;
    }

    if (maxSeen != null) {
      await db
          .into(db.syncCursors)
          .insertOnConflictUpdate(SyncCursorsCompanion.insert(entity: table.name, lastPulledAt: maxSeen));
    }
    // Rows are written with raw SQL, which Drift does not announce. Without
    // this, screens (which redraw on Drift table updates) kept showing the old
    // data until the app was restarted, e.g. an empty Home right after login.
    if (pulled > 0) db.notifyUpdates({TableUpdate(table.name)});
    return SyncReport(pulled: pulled, conflictsResolved: conflicts);
  }

  Future<List<String>> _columnsOf(String table) async {
    final rows = await db.customSelect('PRAGMA table_info($table)').get();
    return rows.map((r) => r.data['name'] as String).toList();
  }

  /// Applies one downloaded row. Runs in a transaction so a local edit made
  /// at the same moment cannot slip between the "is there a pending change?"
  /// check and the write.
  Future<_Apply> _applyRemote(SyncTable table, List<String> localColumns, Map<String, dynamic> remoteRow) =>
      db.transaction(() => _applyRemoteTx(table, localColumns, remoteRow));

  Future<_Apply> _applyRemoteTx(SyncTable table, List<String> localColumns, Map<String, dynamic> remoteRow) async {
    final id = remoteRow['id'] as String?;
    if (id == null) return _Apply.skipped;

    final pending = await (db.select(
      db.syncOutbox,
    )..where((o) => o.entity.equals(table.name) & o.rowId.equals(id) & o.op.equals('upsert'))).getSingleOrNull();
    var conflict = false;
    if (pending != null) {
      final local = await db
          .customSelect('SELECT client_updated_at FROM ${table.name} WHERE id = ?', variables: [Variable(id)])
          .getSingleOrNull();
      final localTs = DateTime.tryParse('${local?.data['client_updated_at']}');
      final remoteTs = DateTime.tryParse('${remoteRow['client_updated_at']}');
      final remoteNewer = localTs == null || (remoteTs != null && remoteTs.isAfter(localTs));
      if (!remoteNewer) return _Apply.skipped; // Local edit is newer: it will be pushed.
      conflict = true;
      await (db.delete(db.syncOutbox)..where((o) => o.id.equals(pending.id))).go();
    } else if (localColumns.contains('client_updated_at')) {
      // A stale response (e.g. an older copy that arrived late) must not undo
      // a newer local state that was already uploaded.
      final local = await db.customSelect(
        'SELECT client_updated_at FROM ${table.name} WHERE id = ?',
        variables: [Variable(id)],
      ).getSingleOrNull();
      final localTs = DateTime.tryParse('${local?.data['client_updated_at']}');
      final remoteTs = DateTime.tryParse('${remoteRow['client_updated_at']}');
      if (localTs != null && remoteTs != null && localTs.isAfter(remoteTs)) return _Apply.skipped;
    }

    final cols = <String>[];
    final values = <Variable<Object>>[];
    for (final c in localColumns) {
      if (table.localOnlyColumns.contains(c) || !remoteRow.containsKey(c)) continue;
      cols.add(c);
      values.add(_toSqlite(table, c, remoteRow[c]));
    }
    final placeholders = List.filled(cols.length, '?').join(', ');
    final updates = cols.where((c) => c != 'id').map((c) => '$c = excluded.$c').join(', ');
    await db.customStatement(
      'INSERT INTO ${table.name} (${cols.join(', ')}) VALUES ($placeholders) '
      'ON CONFLICT (id) DO UPDATE SET $updates',
      values.map((v) => v.value).toList(),
    );
    return conflict ? _Apply.conflictRemoteWon : _Apply.applied;
  }

  static Variable<Object> _toSqlite(SyncTable table, String column, Object? v) {
    if (v == null) return const Variable(null);
    if (v is bool) return Variable(v ? 1 : 0);
    if (v is Map || v is List) return Variable(jsonEncode(v));
    if (v is num) return Variable(v);
    return Variable(v.toString());
  }
}

extension SyncPrune on SyncEngine {
  /// Removes local copies of homes owned by someone else that the server no
  /// longer shows (left a household, removed, or home unshared), together
  /// with everything stored in them. Returns the number of homes removed.
  Future<int> pruneInaccessibleHomes(String userId) async {
    final visible = await remote.fetchVisibleIds('homes');
    final local = await db
        .customSelect('SELECT id FROM homes WHERE owner_id <> ?', variables: [Variable(userId)])
        .get();
    final gone = local.map((r) => r.data['id'] as String).where((id) => !visible.contains(id)).toList();
    if (gone.isEmpty) return 0;
    await db.transaction(() async {
      for (final h in gone) {
        await db.customStatement(
          'DELETE FROM item_tags WHERE item_id IN (SELECT id FROM items WHERE home_id = ? AND owner_id <> ?)',
          [h, userId],
        );
        await db.customStatement(
          'DELETE FROM item_images WHERE item_id IN (SELECT id FROM items WHERE home_id = ? AND owner_id <> ?)',
          [h, userId],
        );
        await db.customStatement(
          'DELETE FROM item_history WHERE item_id IN (SELECT id FROM items WHERE home_id = ? AND owner_id <> ?)',
          [h, userId],
        );
        await db.customStatement('DELETE FROM items WHERE home_id = ? AND owner_id <> ?', [h, userId]);
        // My own items in a home I lost access to become unassigned.
        await db.customStatement(
          'UPDATE items SET home_id = NULL, room_id = NULL, storage_location_id = NULL WHERE home_id = ?',
          [h],
        );
        for (final t in ['qr_codes', 'storage_locations', 'rooms']) {
          await db.customStatement('DELETE FROM $t WHERE home_id = ?', [h]);
        }
        await db.customStatement('DELETE FROM homes WHERE id = ?', [h]);
      }
    });
    db.notifyUpdates({
      for (final t in ['items', 'item_tags', 'item_images', 'item_history', 'qr_codes', 'storage_locations', 'rooms', 'homes'])
        TableUpdate(t),
    });
    return gone.length;
  }
}

extension SyncReconcile on SyncEngine {
  /// Safety net for data that never reached the cloud (for example changes
  /// abandoned by app versions before 1.0.2): every live local row the user
  /// owns that the server does not have is queued for upload again, together
  /// with its photo/document file. Returns the number of rows queued.
  Future<int> queueMissingUploads(String userId) async {
    var queued = 0;
    for (final table in syncTables) {
      final where = switch (table.name) {
        'rooms' || 'storage_locations' => 'home_id IN (SELECT id FROM homes WHERE owner_id = ?)',
        'item_tags' => 'item_id IN (SELECT id FROM items WHERE owner_id = ?)',
        _ => table.ownerColumn == null ? null : '${table.ownerColumn} = ?',
      };
      if (where == null) continue;
      final local = await db
          .customSelect(
            'SELECT id FROM ${table.name} WHERE deleted_at IS NULL AND $where',
            variables: [Variable(userId)],
          )
          .get();
      if (local.isEmpty) continue;
      final remoteIds = await remote.fetchVisibleIds(table.name);
      for (final r in local) {
        final id = r.data['id'] as String;
        if (remoteIds.contains(id)) continue;
        await enqueueRow(table.name, id, 'upsert');
        if (table.upload != null) await enqueueRow(table.name, id, 'upload');
        queued++;
      }
    }
    return queued;
  }
}

enum _Apply { applied, conflictRemoteWon, skipped }
