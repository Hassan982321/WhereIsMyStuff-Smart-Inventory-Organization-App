import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/ids.dart';

/// Next due date: last done + interval. Null when either is missing.
DateTime? computeNextDue(DateTime? lastDone, int? intervalDays) {
  if (lastDone == null || intervalDays == null || intervalDays <= 0) return null;
  return lastDone.add(Duration(days: intervalDays));
}

class MaintenanceRepository {
  MaintenanceRepository(this.ctx);
  final WriteContext ctx;
  AppDatabase get db => ctx.db;

  Stream<List<MaintenanceTask>> watchTasks() => (db.select(db.maintenanceTasks)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.asc(t.nextDueOn), (t) => OrderingTerm.asc(t.title)]))
      .watch();

  Stream<MaintenanceTask?> watchTask(String id) =>
      (db.select(db.maintenanceTasks)..where((t) => t.id.equals(id) & t.deletedAt.isNull())).watchSingleOrNull();

  Stream<List<MaintenanceLog>> watchLogs(String taskId) => (db.select(db.maintenanceLogs)
        ..where((t) => t.taskId.equals(taskId) & t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.desc(t.doneOn)]))
      .watch();

  Future<MaintenanceTask?> byId(String id) =>
      (db.select(db.maintenanceTasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<String> saveTask({
    String? id,
    required String title,
    String? itemId,
    int? intervalDays,
    DateTime? lastDoneOn,
    DateTime? nextDueOn,
    String? notes,
  }) async {
    final t = title.trim();
    if (t.isEmpty) throw const AppException('Please enter a task name.');
    if (intervalDays != null && intervalDays <= 0) throw const AppException('The interval must be at least 1 day.');
    final existing = id == null ? null : await byId(id);
    final tid = id ?? newId();
    final now = nowUtc();
    final next = nextDueOn ?? computeNextDue(lastDoneOn, intervalDays);
    await db.transaction(() async {
      await db.into(db.maintenanceTasks).insertOnConflictUpdate(MaintenanceTasksCompanion(
            id: Value(tid),
            ownerId: Value(existing?.ownerId ?? ctx.userId),
            itemId: Value(itemId),
            title: Value(t),
            intervalDays: Value(intervalDays),
            lastDoneOn: Value(lastDoneOn),
            nextDueOn: Value(next),
            notes: Value(notes?.trim().isEmpty ?? true ? null : notes!.trim()),
            createdAt: Value(existing?.createdAt ?? now),
            updatedAt: Value(now),
            clientUpdatedAt: Value(now),
          ));
      await ctx.enqueue('maintenance_tasks', tid);
    });
    return tid;
  }

  /// Records a service and moves the task's next due date forward.
  Future<String> logService(String taskId, {required DateTime doneOn, String? notes, double? cost}) async {
    final task = await byId(taskId);
    if (task == null) throw const AppException('This task no longer exists.');
    if (cost != null && cost < 0) throw const AppException('Cost can’t be negative.');
    final lid = newId();
    final now = nowUtc();
    final last = task.lastDoneOn == null || doneOn.isAfter(task.lastDoneOn!) ? doneOn : task.lastDoneOn!;
    final next = computeNextDue(last, task.intervalDays) ?? task.nextDueOn;
    await db.transaction(() async {
      await db.into(db.maintenanceLogs).insert(MaintenanceLogsCompanion.insert(
            id: lid,
            taskId: taskId,
            ownerId: ctx.userId,
            doneOn: doneOn,
            notes: Value(notes?.trim().isEmpty ?? true ? null : notes!.trim()),
            cost: Value(cost),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('maintenance_logs', lid);
      await (db.update(db.maintenanceTasks)..where((t) => t.id.equals(taskId))).write(MaintenanceTasksCompanion(
        lastDoneOn: Value(last),
        nextDueOn: Value(task.intervalDays == null ? null : next),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('maintenance_tasks', taskId);
    });
    return lid;
  }

  Future<void> deleteLog(String id) async {
    final ts = nowUtc();
    await db.transaction(() async {
      await (db.update(db.maintenanceLogs)..where((t) => t.id.equals(id)))
          .write(MaintenanceLogsCompanion(deletedAt: Value(ts), updatedAt: Value(ts), clientUpdatedAt: Value(ts)));
      await ctx.enqueue('maintenance_logs', id);
    });
  }

  Future<void> deleteTask(String id) async {
    final ts = nowUtc();
    await db.transaction(() async {
      await (db.update(db.maintenanceTasks)..where((t) => t.id.equals(id)))
          .write(MaintenanceTasksCompanion(deletedAt: Value(ts), updatedAt: Value(ts), clientUpdatedAt: Value(ts)));
      await ctx.enqueue('maintenance_tasks', id);
      final logs = await (db.select(db.maintenanceLogs)..where((t) => t.taskId.equals(id) & t.deletedAt.isNull())).get();
      for (final l in logs) {
        await (db.update(db.maintenanceLogs)..where((t) => t.id.equals(l.id)))
            .write(MaintenanceLogsCompanion(deletedAt: Value(ts), updatedAt: Value(ts), clientUpdatedAt: Value(ts)));
        await ctx.enqueue('maintenance_logs', l.id);
      }
    });
  }
}

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>((ref) => MaintenanceRepository(ref.watch(writeContextProvider)));
final maintenanceTasksProvider = StreamProvider<List<MaintenanceTask>>((ref) => ref.watch(maintenanceRepositoryProvider).watchTasks());
final maintenanceTaskProvider =
    StreamProvider.family<MaintenanceTask?, String>((ref, id) => ref.watch(maintenanceRepositoryProvider).watchTask(id));
final maintenanceLogsProvider =
    StreamProvider.family<List<MaintenanceLog>, String>((ref, id) => ref.watch(maintenanceRepositoryProvider).watchLogs(id));
