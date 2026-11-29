import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/features/maintenance/data/maintenance_repository.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late MaintenanceRepository repo;

  setUp(() {
    db = newTestDb();
    repo = MaintenanceRepository(testContext(db));
  });
  tearDown(() => db.close());

  test('computeNextDue', () {
    expect(computeNextDue(DateTime.utc(2026, 1, 1), 90), DateTime.utc(2026, 4, 1));
    expect(computeNextDue(null, 90), isNull);
    expect(computeNextDue(DateTime.utc(2026), null), isNull);
    expect(computeNextDue(DateTime.utc(2026), 0), isNull);
  });

  test('saving a task computes its next due date', () async {
    final id = await repo.saveTask(title: 'Service AC', intervalDays: 180, lastDoneOn: DateTime.utc(2026, 1, 1));
    final t = (await repo.byId(id))!;
    expect(t.nextDueOn, DateTime.utc(2026, 6, 30));
    expect((await db.select(db.syncOutbox).get()).any((o) => o.entity == 'maintenance_tasks'), isTrue);
  });

  test('validation', () {
    expect(() => repo.saveTask(title: ' '), throwsA(isA<Exception>()));
    expect(() => repo.saveTask(title: 'x', intervalDays: 0), throwsA(isA<Exception>()));
  });

  test('logging a service moves the schedule forward', () async {
    final id = await repo.saveTask(title: 'Car oil', intervalDays: 90, lastDoneOn: DateTime.utc(2026, 1, 1));
    await repo.logService(id, doneOn: DateTime.utc(2026, 3, 1), notes: 'Synthetic', cost: 45.5);
    final t = (await repo.byId(id))!;
    expect(t.lastDoneOn, DateTime.utc(2026, 3, 1));
    expect(t.nextDueOn, DateTime.utc(2026, 5, 30));
    final logs = await repo.watchLogs(id).first;
    expect(logs.single.cost, 45.5);
    // Back-dated log doesn't move "last done" backwards.
    await repo.logService(id, doneOn: DateTime.utc(2026, 2, 1));
    expect((await repo.byId(id))!.lastDoneOn, DateTime.utc(2026, 3, 1));
    expect(() => repo.logService(id, doneOn: DateTime.utc(2026), cost: -1), throwsA(isA<Exception>()));
  });

  test('deleting a task also hides its logs', () async {
    final id = await repo.saveTask(title: 'Filter', intervalDays: 30);
    await repo.logService(id, doneOn: DateTime.utc(2026, 1, 1));
    await repo.deleteTask(id);
    expect(await repo.watchTasks().first, isEmpty);
    expect(await repo.watchLogs(id).first, isEmpty);
  });
}
