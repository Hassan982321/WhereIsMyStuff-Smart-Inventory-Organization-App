import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/features/reminders/data/reminder_repository.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ReminderRepository repo;

  setUp(() {
    db = newTestDb();
    repo = ReminderRepository(testContext(db));
  });
  tearDown(() => db.close());

  group('nextOccurrence', () {
    test('weekly advances by 7 days past "after"', () {
      final from = DateTime.utc(2026, 1, 1, 9);
      expect(nextOccurrence(from, 'weekly', after: DateTime.utc(2026, 1, 1, 10)), DateTime.utc(2026, 1, 8, 9));
      expect(nextOccurrence(from, 'weekly', after: DateTime.utc(2026, 1, 20)), DateTime.utc(2026, 1, 22, 9));
    });

    test('monthly clamps to the last day of shorter months', () {
      final from = DateTime.utc(2026, 1, 31, 9);
      expect(nextOccurrence(from, 'monthly', after: from), DateTime.utc(2026, 2, 28, 9));
      expect(nextOccurrence(from, 'monthly', after: DateTime.utc(2026, 3, 1)), DateTime.utc(2026, 3, 31, 9));
    });

    test('yearly handles leap day', () {
      final from = DateTime.utc(2028, 2, 29, 9);
      expect(nextOccurrence(from, 'yearly', after: from), DateTime.utc(2029, 2, 28, 9));
    });

    test('none returns the same date', () {
      final from = DateTime.utc(2026, 5, 1);
      expect(nextOccurrence(from, 'none', after: DateTime.utc(2027)), from);
    });
  });

  test('save creates a reminder and queues it for sync', () async {
    final id = await repo.save(type: ReminderTypes.custom, title: '  Renew insurance ', remindAt: DateTime.utc(2026, 12, 1, 9), leadDays: 7);
    final r = (await repo.byId(id))!;
    expect(r.title, 'Renew insurance');
    expect(r.userId, testUserId);
    expect(r.leadDays, 7);
    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.where((o) => o.entity == 'reminders' && o.rowId == id), hasLength(1));
  });

  test('save rejects empty titles', () {
    expect(() => repo.save(type: 'custom', title: '  ', remindAt: DateTime.utc(2026)), throwsA(isA<Exception>()));
  });

  test('completing a one-time reminder marks it done', () async {
    final id = await repo.save(type: 'custom', title: 'Call plumber', remindAt: DateTime.utc(2026, 3, 1));
    await repo.complete((await repo.byId(id))!);
    expect((await repo.byId(id))!.isDone, isTrue);
    await repo.reopen(id);
    expect((await repo.byId(id))!.isDone, isFalse);
  });

  test('completing a repeating reminder schedules the next occurrence', () async {
    final id = await repo.save(type: 'maintenance', title: 'Water filter', remindAt: DateTime.utc(2026, 1, 15, 9), repeat: 'monthly');
    await repo.complete((await repo.byId(id))!, now: DateTime.utc(2026, 1, 16));
    final r = (await repo.byId(id))!;
    expect(r.isDone, isFalse);
    expect(r.remindAt, DateTime.utc(2026, 2, 15, 9));
  });

  test('delete is a soft delete hidden from watchAll', () async {
    final id = await repo.save(type: 'custom', title: 'Temp', remindAt: DateTime.utc(2026));
    await repo.delete(id);
    expect((await repo.byId(id))!.deletedAt, isNotNull);
    expect(await repo.watchAll().first, isEmpty);
  });
}
