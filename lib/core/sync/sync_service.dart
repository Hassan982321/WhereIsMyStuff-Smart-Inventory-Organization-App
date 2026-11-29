import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session_controller.dart';
import '../database/database_provider.dart';
import '../errors/failure.dart';
import '../network/supabase_setup.dart';
import '../services/preferences.dart';
import 'outbox.dart';
import 'sync_engine.dart';
import 'sync_realtime.dart';

enum SyncPhase { disabled, idle, syncing, offline, error }

@immutable
class SyncState {
  const SyncState({required this.phase, this.lastSyncAt, this.message, this.restoring = false});
  final SyncPhase phase;
  final DateTime? lastSyncAt;
  final String? message;

  /// True while this device downloads an account's data for the first time
  /// (new phone or reinstall). Screens show a "Restoring from cloud" state
  /// instead of an empty one.
  final bool restoring;

  SyncState copyWith({SyncPhase? phase, DateTime? lastSyncAt, String? message, bool? restoring}) => SyncState(
    phase: phase ?? this.phase,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    message: message,
    restoring: restoring ?? this.restoring,
  );
}

/// What the server holds for the signed-in user (Sync screen).
class CloudSummary {
  const CloudSummary(this.counts);
  final Map<String, int> counts;
  int get items => counts['items'] ?? 0;
}

/// Runs synchronization automatically: on start, when connectivity returns,
/// when the app resumes, every 5 minutes while in the foreground, and on
/// demand (pull-to-refresh / "Sync now"). Only for signed-in users.
class SyncController extends Notifier<SyncState> with WidgetsBindingObserver {
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _conn;
  bool _running = false;
  bool _startupDone = false;

  /// Debounced "sync soon" (after a local change or a Realtime signal).
  Timer? _soon;
  bool _soonFull = false;

  /// Fires when the next backed-off change becomes due.
  Timer? _due;

  /// A sync was requested while one was running: run again afterwards so the
  /// request (a toggle, a change from another device) is never lost.
  bool _rerun = false;

  StreamSubscription<Set<Object?>>? _outboxSub;
  SyncRealtime? _realtime;

  /// Delay between a local change and its upload; batches quick edits.
  static const uploadDelay = Duration(milliseconds: 1200);
  static const remoteDelay = Duration(milliseconds: 700);

  String get _dbName => ref.read(sessionProvider).databaseName;
  String get _lastSyncKey => '${PrefKeys.lastSyncAt}_$_dbName';
  // 1.0.3: run the repair again — before the homes upload fix (SQL 1.0.3)
  // every new home was refused by the server, so the 1.0.2 repair could not
  // finish.
  String get _repairKey => 'sync_repair_v103_$_dbName';

  @override
  SyncState build() {
    final session = ref.watch(sessionProvider);
    final client = supabaseOrNull;
    _startupDone = false;
    final last = ref.read(sharedPreferencesProvider).getString(_lastSyncKey);
    final lastAt = last == null ? null : DateTime.tryParse(last);
    if (!session.isSignedIn || client == null) {
      return SyncState(phase: SyncPhase.disabled, lastSyncAt: lastAt);
    }
    WidgetsBinding.instance.addObserver(this);
    _running = false;
    _rerun = false;
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => syncNow());
    _conn = Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) syncNow();
    });
    // Upload a moment after every local change (toggle, edit, delete…).
    // Before 1.0.4 changes waited for the 5-minute timer or an app restart.
    final db = ref.read(databaseProvider);
    _outboxSub = db.tableUpdates(TableUpdateQuery.onTable(db.syncOutbox)).listen((_) => _onLocalChange());
    // Changes made on other devices / by household members arrive at once.
    _realtime = SyncRealtime(
      client,
      session.userId!,
      onChange: (table) => requestSync(delay: remoteDelay, full: table == 'household_members'),
      onReconnected: () => requestSync(delay: remoteDelay),
    )..start();
    final realtime = _realtime;
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _timer?.cancel();
      _conn?.cancel();
      _soon?.cancel();
      _due?.cancel();
      _outboxSub?.cancel();
      realtime?.dispose();
    });
    Future.microtask(syncNow);
    // Never synced on this device for this account: everything must come down.
    return SyncState(phase: SyncPhase.idle, lastSyncAt: lastAt, restoring: lastAt == null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) syncNow();
  }

  /// Runs a sync after [delay]; repeated requests within the delay collapse
  /// into one. [full] downloads everything again (household joined/left).
  void requestSync({Duration delay = uploadDelay, bool full = false}) {
    if (!ref.mounted || state.phase == SyncPhase.disabled) return;
    _soonFull |= full;
    _soon?.cancel();
    _soon = Timer(delay, () {
      if (!ref.mounted) return;
      final f = _soonFull;
      _soonFull = false;
      f ? fullResync() : syncNow();
    });
  }

  Future<void> _onLocalChange() async {
    if (!ref.mounted || state.phase == SyncPhase.disabled) return;
    if (_running) return; // checked again when the running sync ends
    final engine = _engine();
    if (engine != null && await engine.hasDueChanges()) requestSync();
  }

  /// After a sync: run again if asked meanwhile, otherwise wake up when the
  /// next backed-off change is due.
  Future<void> _afterRun() async {
    if (!ref.mounted) return;
    final engine = _engine();
    if (engine == null) return;
    // Offline: the connectivity listener starts the next sync. Never spin.
    if (state.phase == SyncPhase.offline) {
      _rerun = false;
      return;
    }
    if (_rerun || (state.phase == SyncPhase.idle && await engine.hasDueChanges())) {
      _rerun = false;
      requestSync(delay: const Duration(milliseconds: 300));
      return;
    }
    final next = await engine.nextDueAt();
    _due?.cancel();
    if (next == null || !ref.mounted) return;
    var wait = next.difference(DateTime.now().toUtc());
    if (wait < const Duration(seconds: 1)) wait = const Duration(seconds: 1);
    if (wait > SyncEngine.maxBackoff) wait = SyncEngine.maxBackoff;
    _due = Timer(wait, () => ref.mounted ? syncNow() : null);
  }

  /// Gives up changes the server refused for good and restores the cloud
  /// version of those records ("Discard" in Cloud backup).
  Future<int> discardRefused() async {
    final engine = _engine();
    if (engine == null) return 0;
    final n = await engine.discardRefused();
    await syncNow(manual: true);
    return n;
  }

  SyncEngine? _engine() {
    final client = supabaseOrNull;
    if (client == null) return null;
    return SyncEngine(ref.read(databaseProvider), SupabaseSyncRemote(client), userId: ref.read(sessionProvider).userId);
  }

  /// Forgets pull cursors and downloads everything visible again. Needed after
  /// joining a household (older shared rows predate this device's cursor).
  Future<SyncReport?> fullResync() async {
    if (state.phase == SyncPhase.disabled) return null;
    final db = ref.read(databaseProvider);
    await db.delete(db.syncCursors).go();
    final report = await syncNow(manual: true);
    final engine = _engine();
    final uid = ref.read(sessionProvider).userId;
    if (engine != null && uid != null && report != null) {
      try {
        await engine.pruneInaccessibleHomes(uid);
      } catch (_) {
        // Offline: pruning runs again on the next full resync.
      }
    }
    return report;
  }

  /// Uploads every local record the cloud does not have yet, then syncs.
  /// Returns the number of records queued, or null when not possible.
  Future<int?> repairUploads() async {
    final engine = _engine();
    final uid = ref.read(sessionProvider).userId;
    if (engine == null || uid == null || state.phase == SyncPhase.disabled) return null;
    final queued = await engine.queueMissingUploads(uid);
    await syncNow(manual: true);
    return queued;
  }

  Future<CloudSummary?> cloudSummary() async {
    final client = supabaseOrNull;
    if (client == null || !ref.read(sessionProvider).isSignedIn) return null;
    final rows = await client.rpc('my_cloud_summary') as List<dynamic>;
    if (rows.isEmpty) return const CloudSummary({});
    final r = rows.first as Map<String, dynamic>;
    return CloudSummary({for (final e in r.entries) e.key: (e.value as num?)?.toInt() ?? 0});
  }

  Future<SyncReport?> syncNow({bool manual = false}) async {
    if (!ref.mounted || state.phase == SyncPhase.disabled) return null;
    if (_running) {
      _rerun = true;
      return null;
    }
    final engine = _engine();
    if (engine == null) return null;
    _running = true;
    state = state.copyWith(phase: SyncPhase.syncing);
    try {
      final conn = await Connectivity().checkConnectivity();
      if (conn.contains(ConnectivityResult.none)) {
        state = state.copyWith(
          phase: SyncPhase.offline,
          message: state.restoring
              ? 'You are offline. Connect to the internet to restore your data.'
              : 'Offline — changes are saved on this device.',
        );
        return null;
      }
      // Once per launch/sign-in (and on every manual sync): give parked
      // changes another chance, and repair uploads abandoned by older versions.
      if (!_startupDone || manual) {
        // Manual "Retry"/"Sync now" retries everything immediately (also
        // changes waiting in back-off); start-up revives parked ones.
        manual ? await engine.retryAllNow() : await engine.retryParked();
        final prefs = ref.read(sharedPreferencesProvider);
        final uid = ref.read(sessionProvider).userId;
        if (uid != null && !(prefs.getBool(_repairKey) ?? false)) {
          try {
            await engine.queueMissingUploads(uid);
            await prefs.setBool(_repairKey, true);
          } catch (_) {
            // Tried again next launch.
          }
        }
        _startupDone = true;
      }
      final report = await engine.run();
      final now = DateTime.now();
      await ref.read(sharedPreferencesProvider).setString(_lastSyncKey, now.toIso8601String());
      state = SyncState(
        phase: report.hasErrors ? SyncPhase.error : SyncPhase.idle,
        lastSyncAt: now,
        message: syncProblemMessage(report),
      );
      return report;
    } catch (e) {
      state = state.copyWith(phase: SyncPhase.error, message: friendlyError(e));
      return null;
    } finally {
      _running = false;
      unawaited(_afterRun());
    }
  }
}

/// What the "Sync needs attention" banner says: the real reason, not a
/// generic message.
String? syncProblemMessage(SyncReport r) {
  if (r.failed > 0) {
    final n = r.failed + r.waiting;
    return '$n change${n == 1 ? '' : 's'} not uploaded yet. ${r.firstError ?? ''}'.trim();
  }
  if (r.pullErrors.isNotEmpty) return 'Download failed — ${r.pullErrors.first}';
  return null;
}

final syncProvider = NotifierProvider<SyncController, SyncState>(SyncController.new);

final pendingChangesProvider = StreamProvider<int>((ref) => watchPendingCount(ref.watch(databaseProvider)));
