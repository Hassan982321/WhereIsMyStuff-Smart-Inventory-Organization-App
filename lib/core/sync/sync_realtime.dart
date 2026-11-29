import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_tables.dart';

/// Listens for changes made on other devices (Supabase Realtime) and asks the
/// sync engine to download them a moment later.
///
/// Realtime only *signals* that something changed; the data itself is always
/// fetched through the normal download, so the same last-write-wins rules,
/// offline queue and RLS apply. Realtime enforces the tables' SELECT policies
/// per subscriber, so a member is only told about rows they may read.
///
/// One channel per signed-in user. It is created after login and removed on
/// logout or account switch (the owner — SyncController — rebuilds then).
class SyncRealtime {
  SyncRealtime(this.client, this.userId, {required this.onChange, this.onReconnected});

  final SupabaseClient client;
  final String userId;

  /// Called with the table name of every change notification.
  final void Function(String table) onChange;

  /// Called whenever the channel (re)connects: anything missed while
  /// disconnected is fetched then.
  final void Function()? onReconnected;

  /// Synced tables plus household membership (joining or leaving a household
  /// changes which shared rows are visible).
  static List<String> get tables => [for (final t in syncTables) t.name, 'household_members'];

  RealtimeChannel? _channel;

  void start() {
    final channel = client.channel('wims-sync-$userId');
    for (final t in tables) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: t,
        callback: (_) => onChange(t),
      );
    }
    channel.subscribe((status, _) {
      if (status == RealtimeSubscribeStatus.subscribed) onReconnected?.call();
    });
    _channel = channel;
  }

  Future<void> dispose() async {
    final c = _channel;
    _channel = null;
    if (c != null) await client.removeChannel(c);
  }
}
