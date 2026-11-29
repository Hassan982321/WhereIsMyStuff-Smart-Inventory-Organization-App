import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';

/// Full history of one item, newest first.
final itemHistoryProvider = StreamProvider.family<List<HistoryEntry>, String>((ref, itemId) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.itemHistory)
        ..where((t) => t.itemId.equals(itemId) & t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
      .watch();
});
