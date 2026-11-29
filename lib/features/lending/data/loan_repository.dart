import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/history_writer.dart';
import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/ids.dart';

/// True when the loan is not returned and its due date is before today.
bool isLoanOverdue(Loan l, {DateTime? now}) {
  if (l.returnedOn != null || l.dueOn == null) return false;
  final n = (now ?? DateTime.now()).toLocal();
  final today = DateTime(n.year, n.month, n.day);
  final d = l.dueOn!.toLocal();
  return DateTime(d.year, d.month, d.day).isBefore(today);
}

class LoanRepository {
  LoanRepository(this.ctx);
  final WriteContext ctx;
  AppDatabase get db => ctx.db;

  Stream<List<Loan>> watchAll() => (db.select(db.loans)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.desc(t.lentOn)]))
      .watch();

  Future<Loan?> byId(String id) => (db.select(db.loans)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<Item?> _item(String id) => (db.select(db.items)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<String> save({
    String? id,
    required String itemId,
    required String borrowerName,
    String? borrowerContact,
    required DateTime lentOn,
    DateTime? dueOn,
    String? notes,
  }) async {
    final name = borrowerName.trim();
    if (name.isEmpty) throw const AppException('Please enter who borrowed it.');
    if (dueOn != null && dueOn.isBefore(DateTime(lentOn.year, lentOn.month, lentOn.day))) {
      throw const AppException('The return date can’t be before the lending date.');
    }
    final item = await _item(itemId);
    if (item == null) throw const AppException('Choose an item to lend.');
    final existing = id == null ? null : await byId(id);
    if (existing == null) {
      final active = await (db.select(db.loans)
            ..where((t) => t.itemId.equals(itemId) & t.returnedOn.isNull() & t.deletedAt.isNull()))
          .get();
      if (active.isNotEmpty) throw AppException('${item.name} is already lent to ${active.first.borrowerName}.');
    }
    final now = nowUtc();
    final lid = id ?? newId();
    String? clean(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    await db.transaction(() async {
      await db.into(db.loans).insertOnConflictUpdate(LoansCompanion(
            id: Value(lid),
            ownerId: Value(existing?.ownerId ?? ctx.userId),
            itemId: Value(itemId),
            homeId: Value(item.homeId),
            borrowerName: Value(name),
            borrowerContact: Value(clean(borrowerContact)),
            lentOn: Value(lentOn.toUtc()),
            dueOn: Value(dueOn?.toUtc()),
            returnedOn: Value(existing?.returnedOn),
            notes: Value(clean(notes)),
            createdAt: Value(existing?.createdAt ?? now),
            updatedAt: Value(now),
            clientUpdatedAt: Value(now),
          ));
      await ctx.enqueue('loans', lid);
      if (existing == null) {
        await recordHistory(ctx,
            itemId: itemId, itemName: item.name, homeId: item.homeId, event: HistoryEvents.lent, toPath: 'Lent to $name');
      }
    });
    return lid;
  }

  Future<void> markReturned(String id) async {
    final loan = await byId(id);
    if (loan == null || loan.returnedOn != null) return;
    final item = await _item(loan.itemId);
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.loans)..where((t) => t.id.equals(id)))
          .write(LoansCompanion(returnedOn: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
      await ctx.enqueue('loans', id);
      await recordHistory(ctx,
          itemId: loan.itemId,
          itemName: item?.name ?? 'Item',
          homeId: item?.homeId,
          event: HistoryEvents.returned,
          fromPath: 'Lent to ${loan.borrowerName}');
    });
  }

  Future<void> delete(String id) async {
    final ts = nowUtc();
    await db.transaction(() async {
      await (db.update(db.loans)..where((t) => t.id.equals(id)))
          .write(LoansCompanion(deletedAt: Value(ts), updatedAt: Value(ts), clientUpdatedAt: Value(ts)));
      await ctx.enqueue('loans', id);
    });
  }
}

final loanRepositoryProvider = Provider<LoanRepository>((ref) => LoanRepository(ref.watch(writeContextProvider)));
final loansProvider = StreamProvider<List<Loan>>((ref) => ref.watch(loanRepositoryProvider).watchAll());
