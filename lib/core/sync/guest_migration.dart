import '../database/app_database.dart';
import '../utils/ids.dart';
import 'outbox.dart';
import 'sync_tables.dart';

/// Copies everything created in guest mode into a signed-in account's
/// database, re-owning rows to [userId] and queueing them for upload.
/// Existing rows in the account database are never overwritten.
class GuestMigration {
  static Future<int> hasGuestData(AppDatabase guest) async {
    final r = await guest.customSelect('SELECT COUNT(*) AS c FROM items WHERE deleted_at IS NULL').getSingle();
    return r.data['c'] as int;
  }

  static Future<int> migrate({required AppDatabase guest, required AppDatabase account, required String userId}) async {
    var copied = 0;
    await account.transaction(() async {
      for (final table in syncTables) {
        if (table.name == 'profiles') continue;
        final rows = await guest.customSelect('SELECT * FROM ${table.name}').get();
        for (final r in rows) {
          final data = Map<String, Object?>.from(r.data);
          if (table.name == 'categories' && data['owner_id'] == null) continue; // built-in
          for (final col in ['owner_id', 'user_id', 'actor_id', 'created_by', 'updated_by']) {
            if (data[col] == guestUserId) data[col] = userId;
          }
          final cols = data.keys.toList();
          await account.customStatement(
            'INSERT OR IGNORE INTO ${table.name} (${cols.join(', ')}) VALUES (${List.filled(cols.length, '?').join(', ')})',
            cols.map((c) => data[c]).toList(),
          );
          final id = data['id'] as String;
          await enqueueSync(account, table.name, id);
          if (table.upload != null && data[table.upload!.localPathColumn] != null) {
            await enqueueSync(account, table.name, id, op: 'upload');
          }
          copied++;
        }
      }
    });
    return copied;
  }

  /// Removes all guest data after a successful migration.
  static Future<void> wipe(AppDatabase guest) async {
    await guest.transaction(() async {
      for (final t in syncTables) {
        await guest.customStatement(
          t.name == 'categories' ? 'DELETE FROM categories WHERE owner_id IS NOT NULL' : 'DELETE FROM ${t.name}',
        );
      }
      for (final t in ['sync_outbox', 'search_history', 'item_views', 'location_views']) {
        await guest.customStatement('DELETE FROM $t');
      }
    });
  }
}
