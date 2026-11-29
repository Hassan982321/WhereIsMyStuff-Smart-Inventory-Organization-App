import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'system_categories.dart';

part 'app_database.g.dart';

/// The local SQLite database. One file per account (and one for guest mode)
/// so data never mixes between users of the same phone.
@DriftDatabase(include: {'schema.drift'})
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Opens (or creates) the database file `<name>.sqlite` in app documents.
  factory AppDatabase.named(String name) => AppDatabase(driftDatabase(name: name));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedSystemCategories();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = OFF');
        },
      );

  /// Inserts the built-in categories (same fixed IDs as `supabase/seed.sql`).
  Future<void> seedSystemCategories() async {
    final now = DateTime.utc(2026, 1, 1);
    await batch((b) {
      for (final c in SystemCategories.all) {
        b.insert(
          categories,
          CategoriesCompanion.insert(
            id: c.id,
            name: c.name,
            icon: Value(c.icon),
            color: Value(c.color),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });
  }
}
