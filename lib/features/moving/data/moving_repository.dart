import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/ids.dart';

/// Moving-box statuses stored in `storage_locations.moving_status`.
abstract final class MovingStatus {
  static const packing = 'packing';
  static const packed = 'packed';
  static const unpacked = 'unpacked';
  static const all = [packing, packed, unpacked];

  static String label(String? s) => switch (s) {
        packing => 'Packing',
        packed => 'Packed',
        unpacked => 'Unpacked',
        _ => 'Not moving',
      };

  static String? next(String? s) => switch (s) {
        packing => packed,
        packed => unpacked,
        _ => packing,
      };
}

/// Moving checklist (moving_tasks table), synced like every other table.
class MovingRepository {
  MovingRepository(this.ctx);
  final WriteContext ctx;
  AppDatabase get db => ctx.db;

  Stream<List<MovingTask>> watchTasks() => (db.select(db.movingTasks)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.createdAt)]))
      .watch();

  String _clean(String title) {
    final t = title.trim();
    if (t.isEmpty) throw const AppException('Please enter a task.');
    if (t.length > 120) throw const AppException('Tasks can be at most 120 characters.');
    return t;
  }

  Future<String> addTask(String title, {DateTime? dueOn}) async {
    final t = _clean(title);
    final count = await (db.select(db.movingTasks)..where((x) => x.deletedAt.isNull())).get();
    final id = newId();
    final now = nowUtc();
    await db.transaction(() async {
      await db.into(db.movingTasks).insert(MovingTasksCompanion.insert(
            id: id,
            ownerId: ctx.userId,
            title: t,
            dueOn: Value(dueOn),
            sortOrder: Value(count.length),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('moving_tasks', id);
    });
    return id;
  }

  Future<void> updateTask(String id, {required String title, DateTime? dueOn}) async {
    final t = _clean(title);
    await _write(id, MovingTasksCompanion(title: Value(t), dueOn: Value(dueOn)));
  }

  Future<void> setDone(String id, bool done) => _write(id, MovingTasksCompanion(isDone: Value(done)));

  Future<void> delete(String id) => _write(id, MovingTasksCompanion(deletedAt: Value(nowUtc())));

  Future<void> reorder(List<String> ids) async {
    await db.transaction(() async {
      for (var i = 0; i < ids.length; i++) {
        await _writeRaw(ids[i], MovingTasksCompanion(sortOrder: Value(i)));
      }
    });
  }

  /// Adds a sensible starter checklist (only when the list is empty).
  Future<void> addStarterTasks() async {
    final existing = await (db.select(db.movingTasks)..where((x) => x.deletedAt.isNull())).get();
    if (existing.isNotEmpty) return;
    for (final t in const [
      'Book movers or a van',
      'Collect boxes, tape and markers',
      'Pack one room at a time',
      'Label every box with its QR code',
      'Keep documents and chargers in an essentials box',
      'Update address with bank and utilities',
      'Unpack and check off every box',
    ]) {
      await addTask(t);
    }
  }

  Future<void> _write(String id, MovingTasksCompanion c) => db.transaction(() => _writeRaw(id, c));

  Future<void> _writeRaw(String id, MovingTasksCompanion c) async {
    final now = nowUtc();
    await (db.update(db.movingTasks)..where((t) => t.id.equals(id)))
        .write(c.copyWith(updatedAt: Value(now), clientUpdatedAt: Value(now)));
    await ctx.enqueue('moving_tasks', id);
  }
}

final movingRepositoryProvider = Provider<MovingRepository>((ref) => MovingRepository(ref.watch(writeContextProvider)));

final movingTasksProvider = StreamProvider<List<MovingTask>>((ref) => ref.watch(movingRepositoryProvider).watchTasks());
