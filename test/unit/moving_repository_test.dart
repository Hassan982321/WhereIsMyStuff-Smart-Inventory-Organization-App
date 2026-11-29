import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/errors/failure.dart';
import 'package:where_is_my_stuff/features/moving/data/moving_repository.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late MovingRepository repo;

  setUp(() {
    db = newTestDb();
    repo = MovingRepository(testContext(db));
  });
  tearDown(() => db.close());

  test('add, update, toggle and delete tasks', () async {
    final id = await repo.addTask('Book the van', dueOn: DateTime.utc(2026, 12, 1));
    expect(() => repo.addTask('  '), throwsA(isA<AppException>()));
    await repo.updateTask(id, title: 'Book the big van', dueOn: null);
    await repo.setDone(id, true);
    var tasks = await repo.watchTasks().first;
    expect(tasks.single.title, 'Book the big van');
    expect(tasks.single.isDone, isTrue);
    expect(tasks.single.dueOn, isNull);

    await repo.delete(id);
    tasks = await repo.watchTasks().first;
    expect(tasks, isEmpty);
    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.where((o) => o.entity == 'moving_tasks' && o.rowId == id), hasLength(1));
  });

  test('reorder changes the order', () async {
    final a = await repo.addTask('A');
    final b = await repo.addTask('B');
    final c = await repo.addTask('C');
    await repo.reorder([c, a, b]);
    final tasks = await repo.watchTasks().first;
    expect(tasks.map((t) => t.id), [c, a, b]);
  });

  test('starter checklist is added only once', () async {
    await repo.addStarterTasks();
    final first = (await repo.watchTasks().first).length;
    expect(first, greaterThan(3));
    await repo.addStarterTasks();
    expect((await repo.watchTasks().first).length, first);
  });

  test('status helpers cycle packing → packed → unpacked', () {
    expect(MovingStatus.next(null), MovingStatus.packing);
    expect(MovingStatus.next(MovingStatus.packing), MovingStatus.packed);
    expect(MovingStatus.next(MovingStatus.packed), MovingStatus.unpacked);
    expect(MovingStatus.label(MovingStatus.packed), 'Packed');
  });
}
