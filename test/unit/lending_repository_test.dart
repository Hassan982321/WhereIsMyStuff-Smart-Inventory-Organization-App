import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/data/history_writer.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/lending/data/loan_repository.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late LoanRepository loans;
  late String itemId;

  setUp(() async {
    db = newTestDb();
    final ctx = testContext(db);
    loans = LoanRepository(ctx);
    itemId = await ItemRepository(ctx, ImageService()).save(ItemDraft(name: 'Drill'));
  });
  tearDown(() => db.close());

  test('lending records history and queues sync', () async {
    final id = await loans.save(itemId: itemId, borrowerName: ' Ali ', lentOn: DateTime(2026, 1, 1), dueOn: DateTime(2026, 1, 10));
    final loan = (await loans.byId(id))!;
    expect(loan.borrowerName, 'Ali');
    final history = await db.select(db.itemHistory).get();
    expect(history.map((h) => h.event), contains(HistoryEvents.lent));
    final outbox = await db.select(db.syncOutbox).get();
    expect(outbox.any((o) => o.entity == 'loans' && o.rowId == id), isTrue);
  });

  test('an item cannot be lent twice at the same time', () async {
    await loans.save(itemId: itemId, borrowerName: 'Ali', lentOn: DateTime(2026, 1, 1));
    expect(() => loans.save(itemId: itemId, borrowerName: 'Sara', lentOn: DateTime(2026, 1, 2)), throwsA(isA<Exception>()));
  });

  test('due date before lending date is rejected', () {
    expect(() => loans.save(itemId: itemId, borrowerName: 'Ali', lentOn: DateTime(2026, 2, 1), dueOn: DateTime(2026, 1, 1)), throwsA(isA<Exception>()));
  });

  test('overdue detection and returning', () async {
    final id = await loans.save(itemId: itemId, borrowerName: 'Ali', lentOn: DateTime(2026, 1, 1), dueOn: DateTime(2026, 1, 5));
    var loan = (await loans.byId(id))!;
    expect(isLoanOverdue(loan, now: DateTime(2026, 1, 6)), isTrue);
    expect(isLoanOverdue(loan, now: DateTime(2026, 1, 5)), isFalse);
    await loans.markReturned(id);
    loan = (await loans.byId(id))!;
    expect(loan.returnedOn, isNotNull);
    expect(isLoanOverdue(loan, now: DateTime(2027)), isFalse);
    final history = await db.select(db.itemHistory).get();
    expect(history.map((h) => h.event), contains(HistoryEvents.returned));
    // After return it can be lent again.
    await loans.save(itemId: itemId, borrowerName: 'Sara', lentOn: DateTime(2026, 2, 1));
  });
}
