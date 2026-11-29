import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/ids.dart';

/// Custom categories and tags management. Built-in categories (owner_id NULL)
/// are read-only.
class CategoryRepository {
  CategoryRepository(this.ctx);
  final WriteContext ctx;
  AppDatabase get db => ctx.db;

  Future<String> createCategory({required String name, required String icon, required int color}) async {
    final n = name.trim();
    if (n.isEmpty) throw const AppException('Please enter a category name.');
    final existing = await (db.select(db.categories)..where((t) => t.deletedAt.isNull())).get();
    if (existing.any((c) => c.name.toLowerCase() == n.toLowerCase())) {
      throw AppException('A category called “$n” already exists.');
    }
    final id = newId();
    final now = nowUtc();
    await db.transaction(() async {
      await db.into(db.categories).insert(CategoriesCompanion.insert(
            id: id,
            ownerId: Value(ctx.userId),
            name: n,
            icon: Value(icon),
            color: Value(color),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('categories', id);
    });
    return id;
  }

  Future<void> updateCategory(String id, {required String name, required String icon, required int color}) async {
    final cat = await (db.select(db.categories)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (cat == null) return;
    if (cat.ownerId == null) throw const AppException('Built-in categories can’t be changed.');
    final n = name.trim();
    if (n.isEmpty) throw const AppException('Please enter a category name.');
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.categories)..where((t) => t.id.equals(id))).write(CategoriesCompanion(
        name: Value(n),
        icon: Value(icon),
        color: Value(color),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('categories', id);
    });
  }

  /// Deletes a custom category; its items become uncategorized.
  Future<void> deleteCategory(String id) async {
    final cat = await (db.select(db.categories)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (cat == null) return;
    if (cat.ownerId == null) throw const AppException('Built-in categories can’t be deleted.');
    final now = nowUtc();
    await db.transaction(() async {
      final items = await (db.select(db.items)..where((t) => t.categoryId.equals(id))).get();
      for (final i in items) {
        await (db.update(db.items)..where((t) => t.id.equals(i.id)))
            .write(ItemsCompanion(categoryId: const Value(null), updatedAt: Value(now), clientUpdatedAt: Value(now)));
        await ctx.enqueue('items', i.id);
      }
      await (db.update(db.categories)..where((t) => t.id.equals(id)))
          .write(CategoriesCompanion(deletedAt: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
      await ctx.enqueue('categories', id);
    });
  }

  Future<void> renameTag(String id, String name) async {
    final n = name.trim();
    if (n.isEmpty) throw const AppException('Please enter a tag name.');
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.tags)..where((t) => t.id.equals(id)))
          .write(TagsCompanion(name: Value(n), updatedAt: Value(now), clientUpdatedAt: Value(now)));
      await ctx.enqueue('tags', id);
    });
  }

  /// Deletes a tag and removes it from all items.
  Future<void> deleteTag(String id) async {
    final now = nowUtc();
    await db.transaction(() async {
      final links = await (db.select(db.itemTags)..where((t) => t.tagId.equals(id) & t.deletedAt.isNull())).get();
      for (final l in links) {
        await (db.update(db.itemTags)..where((t) => t.id.equals(l.id)))
            .write(ItemTagsCompanion(deletedAt: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
        await ctx.enqueue('item_tags', l.id);
      }
      await (db.update(db.tags)..where((t) => t.id.equals(id)))
          .write(TagsCompanion(deletedAt: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
      await ctx.enqueue('tags', id);
    });
  }
}

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) => CategoryRepository(ref.watch(writeContextProvider)));
