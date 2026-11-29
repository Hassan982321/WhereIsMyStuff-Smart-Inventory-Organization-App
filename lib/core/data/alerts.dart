import 'dart:async';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router/routes.dart';
import '../auth/session_controller.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../services/app_settings.dart';
import '../services/notification_service.dart';
import '../services/preferences.dart';

enum AlertKind { reminder, loan, document, warranty, expiry, maintenance, missing }

enum AlertSeverity { overdue, soon, info }

/// Something that needs the user's attention. Computed from real records.
class AppAlert {
  const AppAlert({
    required this.key,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.severity,
    required this.route,
    this.due,
  });

  /// Stable identifier (used for read/unread state and notification ids).
  final String key;
  final AlertKind kind;
  final String title;
  final String subtitle;
  final AlertSeverity severity;
  final String route;
  final DateTime? due;
}

DateTime _day(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

AlertSeverity _severity(DateTime due, DateTime today, int soonDays) {
  final d = _day(due);
  if (d.isBefore(today)) return AlertSeverity.overdue;
  if (d.difference(today).inDays <= soonDays) return AlertSeverity.soon;
  return AlertSeverity.info;
}

/// Builds the alert list (only items due within their window or overdue).
Future<List<AppAlert>> computeAlerts(AppDatabase db, String userId, {DateTime? now, int leadDays = 30}) async {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final out = <AppAlert>[];

  final reminders = await (db.select(db.reminders)
        ..where((t) => t.deletedAt.isNull() & t.isDone.equals(false) & t.userId.equals(userId)))
      .get();
  for (final r in reminders) {
    final notifyFrom = _day(r.remindAt).subtract(Duration(days: r.leadDays));
    if (today.isBefore(notifyFrom.subtract(const Duration(days: 7)))) continue;
    out.add(AppAlert(
      key: 'reminder:${r.id}',
      kind: AlertKind.reminder,
      title: r.title,
      subtitle: 'Reminder',
      severity: _severity(r.remindAt, today, 7),
      due: r.remindAt,
      route: '${Routes.reminderEdit}?id=${r.id}',
    ));
  }

  final items = await (db.select(db.items)..where((t) => t.deletedAt.isNull() & t.archivedAt.isNull())).get();
  for (final i in items) {
    if (i.warrantyExpiresOn != null && _day(i.warrantyExpiresOn!).difference(today).inDays <= leadDays) {
      final expired = _day(i.warrantyExpiresOn!).isBefore(today);
      if (!expired || today.difference(_day(i.warrantyExpiresOn!)).inDays <= 30) {
        out.add(AppAlert(
          key: 'warranty:${i.id}',
          kind: AlertKind.warranty,
          title: '${i.name} warranty',
          subtitle: expired ? 'Warranty expired' : 'Warranty ending',
          severity: _severity(i.warrantyExpiresOn!, today, leadDays),
          due: i.warrantyExpiresOn,
          route: Routes.item(i.id),
        ));
      }
    }
    if (i.expiresOn != null && _day(i.expiresOn!).difference(today).inDays <= leadDays) {
      final expired = _day(i.expiresOn!).isBefore(today);
      out.add(AppAlert(
        key: 'expiry:${i.id}',
        kind: AlertKind.expiry,
        title: i.name,
        subtitle: expired ? 'Expired' : 'Expiring',
        severity: _severity(i.expiresOn!, today, leadDays),
        due: i.expiresOn,
        route: Routes.item(i.id),
      ));
    }
    if (i.status == 'missing') {
      out.add(AppAlert(
        key: 'missing:${i.id}',
        kind: AlertKind.missing,
        title: i.name,
        subtitle: 'Marked as missing',
        severity: AlertSeverity.info,
        due: i.missingSince,
        route: Routes.item(i.id),
      ));
    }
  }
  final itemById = {for (final i in items) i.id: i};

  final loans = await (db.select(db.loans)..where((t) => t.deletedAt.isNull() & t.returnedOn.isNull() & t.dueOn.isNotNull())).get();
  for (final l in loans) {
    if (_day(l.dueOn!).difference(today).inDays > 7) continue;
    out.add(AppAlert(
      key: 'loan:${l.id}',
      kind: AlertKind.loan,
      title: '${itemById[l.itemId]?.name ?? 'Item'} — ${l.borrowerName}',
      subtitle: _day(l.dueOn!).isBefore(today) ? 'Return overdue' : 'Due back',
      severity: _severity(l.dueOn!, today, 3),
      due: l.dueOn,
      route: Routes.loans,
    ));
  }

  final docs = await (db.select(db.documents)..where((t) => t.deletedAt.isNull() & t.expiresOn.isNotNull())).get();
  for (final d in docs) {
    if (_day(d.expiresOn!).difference(today).inDays > 60) continue;
    out.add(AppAlert(
      key: 'document:${d.id}',
      kind: AlertKind.document,
      title: d.title,
      subtitle: _day(d.expiresOn!).isBefore(today) ? 'Document expired — renew' : 'Document expiring — renew soon',
      severity: _severity(d.expiresOn!, today, 30),
      due: d.expiresOn,
      route: Routes.document(d.id),
    ));
  }

  final tasks = await (db.select(db.maintenanceTasks)..where((t) => t.deletedAt.isNull() & t.nextDueOn.isNotNull())).get();
  for (final t in tasks) {
    if (_day(t.nextDueOn!).difference(today).inDays > 7) continue;
    out.add(AppAlert(
      key: 'maintenance:${t.id}',
      kind: AlertKind.maintenance,
      title: t.title,
      subtitle: _day(t.nextDueOn!).isBefore(today) ? 'Maintenance overdue' : 'Maintenance due',
      severity: _severity(t.nextDueOn!, today, 3),
      due: t.nextDueOn,
      route: Routes.maintenanceTask(t.id),
    ));
  }

  int rank(AppAlert a) => a.severity.index;
  return out.sorted((a, b) {
    final r = rank(a).compareTo(rank(b));
    if (r != 0) return r;
    return (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999));
  });
}

Stream<List<AppAlert>> watchAlerts(AppDatabase db, String userId, int leadDays) async* {
  yield await computeAlerts(db, userId, leadDays: leadDays);
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables([db.reminders, db.items, db.loans, db.documents, db.maintenanceTasks]))) {
    yield await computeAlerts(db, userId, leadDays: leadDays);
  }
}

final alertsProvider = StreamProvider<List<AppAlert>>((ref) {
  final db = ref.watch(databaseProvider);
  final uid = ref.watch(sessionProvider.select((s) => s.ownerId));
  return watchAlerts(db, uid, ref.watch(defaultLeadDaysProvider));
});

/// Keys of alerts the user has already seen in the notification center.
class ReadAlertsController extends Notifier<Set<String>> {
  @override
  Set<String> build() => (ref.read(sharedPreferencesProvider).getStringList(PrefKeys.readNotifications) ?? const []).toSet();

  Future<void> markRead(Iterable<String> keys) async {
    state = {...state, ...keys};
    await ref.read(sharedPreferencesProvider).setStringList(PrefKeys.readNotifications, state.toList());
  }
}

final readAlertsProvider = NotifierProvider<ReadAlertsController, Set<String>>(ReadAlertsController.new);

final unreadAlertCountProvider = Provider<int>((ref) {
  final alerts = ref.watch(alertsProvider).value ?? const [];
  final read = ref.watch(readAlertsProvider);
  return alerts.where((a) => !read.contains(a.key) && a.severity != AlertSeverity.info).length;
});

// ------------------------------------------------------------------ scheduling

class _Planned {
  _Planned(this.key, this.title, this.body, this.when);
  final String key;
  final String title;
  final String body;
  final DateTime when;
}

DateTime _at9(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day, 9);
}

/// Recomputes every OS notification from the database. Called automatically
/// when relevant tables change (see [notificationSyncProvider]).
Future<int> rescheduleNotifications(AppDatabase db, String userId, NotificationService service, {required bool enabled, required int leadDays}) async {
  await service.cancelAll();
  if (!enabled) return 0;
  final now = DateTime.now();
  final plan = <_Planned>[];

  final reminders = await (db.select(db.reminders)..where((t) => t.deletedAt.isNull() & t.isDone.equals(false) & t.userId.equals(userId))).get();
  for (final r in reminders) {
    var when = r.remindAt.toLocal().subtract(Duration(days: r.leadDays));
    while (!when.isAfter(now) && r.repeat != 'none') {
      when = switch (r.repeat) {
        'weekly' => when.add(const Duration(days: 7)),
        'monthly' => DateTime(when.year, when.month + 1, when.day, when.hour, when.minute),
        _ => DateTime(when.year + 1, when.month, when.day, when.hour, when.minute),
      };
    }
    plan.add(_Planned('reminder:${r.id}', r.title, r.notes?.isNotEmpty ?? false ? r.notes! : 'Reminder', when));
  }
  final items = await (db.select(db.items)..where((t) => t.deletedAt.isNull() & t.archivedAt.isNull())).get();
  for (final i in items) {
    if (i.warrantyExpiresOn != null) {
      plan.add(_Planned('warranty:${i.id}', 'Warranty ending soon', '${i.name} — warranty ends in $leadDays days', _at9(i.warrantyExpiresOn!.subtract(Duration(days: leadDays)))));
    }
    if (i.expiresOn != null) {
      plan.add(_Planned('expiry:${i.id}', 'Expiring soon', '${i.name} expires in $leadDays days', _at9(i.expiresOn!.subtract(Duration(days: leadDays)))));
    }
  }
  final names = {for (final i in items) i.id: i.name};
  final loans = await (db.select(db.loans)..where((t) => t.deletedAt.isNull() & t.returnedOn.isNull() & t.dueOn.isNotNull())).get();
  for (final l in loans) {
    plan.add(_Planned('loan:${l.id}', 'Time to get it back', '${l.borrowerName} should return ${names[l.itemId] ?? 'your item'} today', _at9(l.dueOn!)));
  }
  final docs = await (db.select(db.documents)..where((t) => t.deletedAt.isNull() & t.expiresOn.isNotNull())).get();
  for (final d in docs) {
    plan.add(_Planned('document:${d.id}', 'Renew ${d.title}', 'Expires in 30 days', _at9(d.expiresOn!.subtract(const Duration(days: 30)))));
  }
  final tasks = await (db.select(db.maintenanceTasks)..where((t) => t.deletedAt.isNull() & t.nextDueOn.isNotNull())).get();
  for (final t in tasks) {
    plan.add(_Planned('maintenance:${t.id}', 'Maintenance due', t.title, _at9(t.nextDueOn!)));
  }

  final upcoming = plan.where((p) => p.when.isAfter(now)).sortedBy((p) => p.when).take(60).toList();
  for (final p in upcoming) {
    await service.schedule(id: p.key.hashCode & 0x7fffffff, title: p.title, body: p.body, when: p.when);
  }
  return upcoming.length;
}

/// Watches the database and keeps OS notifications in sync (debounced).
final notificationSyncProvider = Provider<void>((ref) {
  final db = ref.watch(databaseProvider);
  final uid = ref.watch(sessionProvider.select((s) => s.ownerId));
  final enabled = ref.watch(notificationsEnabledProvider);
  final lead = ref.watch(defaultLeadDaysProvider);
  final service = ref.watch(notificationServiceProvider);
  Timer? debounce;
  void run() {
    debounce?.cancel();
    debounce = Timer(const Duration(seconds: 2), () {
      rescheduleNotifications(db, uid, service, enabled: enabled, leadDays: lead).ignore();
    });
  }

  run();
  final sub = db
      .tableUpdates(TableUpdateQuery.onAllTables([db.reminders, db.items, db.loans, db.documents, db.maintenanceTasks]))
      .listen((_) => run());
  ref.onDispose(() {
    debounce?.cancel();
    sub.cancel();
  });
});
