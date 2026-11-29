import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/ids.dart';

/// Reminder types and repeat options.
abstract final class ReminderTypes {
  static const warranty = 'warranty';
  static const expiry = 'expiry';
  static const document = 'document';
  static const maintenance = 'maintenance';
  static const loan = 'loan';
  static const custom = 'custom';

  static const editable = [warranty, expiry, document, maintenance, custom];

  static String label(String t) => switch (t) {
        warranty => 'Warranty',
        expiry => 'Expiry',
        document => 'Document',
        maintenance => 'Maintenance',
        loan => 'Lending',
        _ => 'Custom',
      };
}

abstract final class ReminderRepeats {
  static const all = ['none', 'weekly', 'monthly', 'yearly'];
  static String label(String r) => switch (r) {
        'weekly' => 'Every week',
        'monthly' => 'Every month',
        'yearly' => 'Every year',
        _ => 'Does not repeat',
      };
}

DateTime _addMonths(DateTime d, int months) {
  final y = d.year + ((d.month - 1 + months) ~/ 12);
  final m = (d.month - 1 + months) % 12 + 1;
  final lastDay = DateTime.utc(y, m + 1, 0).day;
  final day = d.day > lastDay ? lastDay : d.day;
  return d.isUtc
      ? DateTime.utc(y, m, day, d.hour, d.minute, d.second)
      : DateTime(y, m, day, d.hour, d.minute, d.second);
}

/// Next occurrence of a repeating reminder strictly after [after]
/// (advances at least once). Month ends are clamped (Jan 31 → Feb 28).
DateTime nextOccurrence(DateTime from, String repeat, {required DateTime after}) {
  if (repeat == 'none') return from;
  var cur = from;
  var steps = 0;
  do {
    steps++;
    cur = switch (repeat) {
      'weekly' => from.add(Duration(days: 7 * steps)),
      'monthly' => _addMonths(from, steps),
      _ => _addMonths(from, 12 * steps),
    };
  } while (!cur.isAfter(after) && steps < 5000);
  return cur;
}

class ReminderRepository {
  ReminderRepository(this.ctx);
  final WriteContext ctx;
  AppDatabase get db => ctx.db;

  Stream<List<Reminder>> watchAll() => (db.select(db.reminders)
        ..where((t) => t.deletedAt.isNull() & t.userId.equals(ctx.userId))
        ..orderBy([(t) => OrderingTerm.asc(t.remindAt)]))
      .watch();

  Future<Reminder?> byId(String id) => (db.select(db.reminders)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<String> save({
    String? id,
    required String type,
    required String title,
    String? itemId,
    required DateTime remindAt,
    String repeat = 'none',
    int leadDays = 0,
    String? notes,
  }) async {
    final t = title.trim();
    if (t.isEmpty) throw const AppException('Please enter a title.');
    if (t.length > 80) throw const AppException('Title can be at most 80 characters.');
    if (leadDays < 0) throw const AppException('Notify-before days can’t be negative.');
    final now = nowUtc();
    final rid = id ?? newId();
    final existing = id == null ? null : await byId(id);
    await db.transaction(() async {
      await db.into(db.reminders).insertOnConflictUpdate(RemindersCompanion(
            id: Value(rid),
            userId: Value(existing?.userId ?? ctx.userId),
            itemId: Value(itemId),
            type: Value(type),
            title: Value(t),
            notes: Value(notes?.trim().isEmpty ?? true ? null : notes!.trim()),
            remindAt: Value(remindAt.toUtc()),
            repeat: Value(repeat),
            leadDays: Value(leadDays),
            isDone: Value(existing?.isDone ?? false),
            createdAt: Value(existing?.createdAt ?? now),
            updatedAt: Value(now),
            clientUpdatedAt: Value(now),
          ));
      await ctx.enqueue('reminders', rid);
    });
    return rid;
  }

  /// Completes a reminder. Repeating reminders move to their next occurrence.
  Future<void> complete(Reminder r, {DateTime? now}) async {
    final n = now ?? DateTime.now().toUtc();
    final ts = nowUtc();
    await db.transaction(() async {
      await (db.update(db.reminders)..where((t) => t.id.equals(r.id))).write(
        r.repeat == 'none'
            ? RemindersCompanion(isDone: const Value(true), updatedAt: Value(ts), clientUpdatedAt: Value(ts))
            : RemindersCompanion(
                remindAt: Value(nextOccurrence(r.remindAt, r.repeat, after: n)),
                updatedAt: Value(ts),
                clientUpdatedAt: Value(ts),
              ),
      );
      await ctx.enqueue('reminders', r.id);
    });
  }

  Future<void> reopen(String id) async {
    final ts = nowUtc();
    await db.transaction(() async {
      await (db.update(db.reminders)..where((t) => t.id.equals(id)))
          .write(RemindersCompanion(isDone: const Value(false), updatedAt: Value(ts), clientUpdatedAt: Value(ts)));
      await ctx.enqueue('reminders', id);
    });
  }

  Future<void> delete(String id) async {
    final ts = nowUtc();
    await db.transaction(() async {
      await (db.update(db.reminders)..where((t) => t.id.equals(id)))
          .write(RemindersCompanion(deletedAt: Value(ts), updatedAt: Value(ts), clientUpdatedAt: Value(ts)));
      await ctx.enqueue('reminders', id);
    });
  }
}

final reminderRepositoryProvider = Provider<ReminderRepository>((ref) => ReminderRepository(ref.watch(writeContextProvider)));

final remindersProvider = StreamProvider<List<Reminder>>((ref) => ref.watch(reminderRepositoryProvider).watchAll());
