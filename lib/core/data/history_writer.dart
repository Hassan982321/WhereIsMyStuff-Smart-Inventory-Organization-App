import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../database/app_database.dart';
import '../utils/ids.dart';
import 'write_context.dart';

/// History event names (item_history.event).
abstract final class HistoryEvents {
  static const created = 'created';
  static const updated = 'updated';
  static const moved = 'moved';
  static const favorited = 'favorited';
  static const unfavorited = 'unfavorited';
  static const markedMissing = 'marked_missing';
  static const found = 'found';
  static const archived = 'archived';
  static const restored = 'restored';
  static const deleted = 'deleted';
  static const lent = 'lent';
  static const returned = 'returned';
  static const photoAdded = 'photo_added';
}

/// Appends entries to the item history (also the household activity feed).
/// Must be called inside the caller's transaction.
Future<void> recordHistory(
  WriteContext ctx, {
  required String itemId,
  required String itemName,
  required String event,
  String? homeId,
  String? fromPath,
  String? toPath,
  Map<String, List<Object?>>? changes,
}) async {
  final id = newId();
  final now = nowUtc();
  await ctx.db.into(ctx.db.itemHistory).insert(
        ItemHistoryCompanion.insert(
          id: id,
          itemId: itemId,
          homeId: Value(homeId),
          actorId: Value(ctx.userId),
          actorName: Value(ctx.actorName),
          itemName: Value(itemName),
          event: event,
          fromPath: Value(fromPath),
          toPath: Value(toPath),
          changes: Value(changes == null || changes.isEmpty ? null : jsonEncode(changes.map((k, v) => MapEntry(k, v.map(_jsonable).toList())))),
          occurredAt: now,
          createdAt: now,
          updatedAt: now,
          clientUpdatedAt: now,
        ),
      );
  await ctx.enqueue('item_history', id);
}

Object? _jsonable(Object? v) => v is DateTime ? v.toIso8601String() : v;
