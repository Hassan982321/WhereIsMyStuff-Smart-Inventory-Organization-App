import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/utils/ids.dart';

/// Local-only search history (never synced).
class SearchHistoryRepository {
  SearchHistoryRepository(this.db);
  final AppDatabase db;

  static const maxEntries = 20;

  Stream<List<SearchHistoryEntry>> watchRecent({int limit = 10}) => (db.select(db.searchHistory)
        ..orderBy([(t) => OrderingTerm.desc(t.searchedAt)])
        ..limit(limit))
      .watch();

  Future<void> save(String term) async {
    final t = term.trim();
    if (t.isEmpty) return;
    await db.into(db.searchHistory).insertOnConflictUpdate(
          SearchHistoryCompanion.insert(term: t, searchedAt: nowUtc()),
        );
    final all = await (db.select(db.searchHistory)..orderBy([(t) => OrderingTerm.desc(t.searchedAt)])).get();
    if (all.length > maxEntries) {
      final old = all.skip(maxEntries).map((e) => e.term).toList();
      await (db.delete(db.searchHistory)..where((t) => t.term.isIn(old))).go();
    }
  }

  Future<void> remove(String term) => (db.delete(db.searchHistory)..where((t) => t.term.equals(term))).go();

  Future<void> clear() => db.delete(db.searchHistory).go();
}

final searchHistoryRepositoryProvider =
    Provider<SearchHistoryRepository>((ref) => SearchHistoryRepository(ref.watch(databaseProvider)));

final recentSearchesProvider = StreamProvider<List<SearchHistoryEntry>>(
  (ref) => ref.watch(searchHistoryRepositoryProvider).watchRecent(),
);
