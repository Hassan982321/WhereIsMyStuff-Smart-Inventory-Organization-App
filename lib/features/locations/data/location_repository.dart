import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/history_writer.dart';
import '../../../core/data/write_context.dart';
import '../../../core/database/app_database.dart';
import '../../../core/errors/failure.dart';
import '../../../core/utils/ids.dart';
import '../domain/location_index.dart';

/// What happens to belongings inside a location that is being deleted.
/// Items are never deleted with their location.
sealed class DeleteResolution {
  const DeleteResolution();
}

class MoveItemsTo extends DeleteResolution {
  const MoveItemsTo(this.place);
  final ItemPlace place;
}

class LeaveItemsUnassigned extends DeleteResolution {
  const LeaveItemsUnassigned();
}

class LocationRepository {
  LocationRepository(this.ctx);
  final WriteContext ctx;
  AppDatabase get db => ctx.db;

  Future<LocationIndex> _index() async {
    final homes = await (db.select(db.homes)..where((t) => t.deletedAt.isNull())).get();
    final rooms = await (db.select(db.rooms)..where((t) => t.deletedAt.isNull())).get();
    final spots = await (db.select(db.storageLocations)..where((t) => t.deletedAt.isNull())).get();
    return LocationIndex(homes: homes, rooms: rooms, spots: spots);
  }

  String _clean(String name) {
    final n = name.trim();
    if (n.isEmpty) throw const AppException('Please enter a name.');
    if (n.length > 60) throw const AppException('Names can be at most 60 characters.');
    return n;
  }

  // ------------------------------------------------------------------ homes

  Future<String> createHome({required String name, String icon = 'home', String? address}) async {
    final n = _clean(name);
    final idx = await _index();
    if (idx.homes.any((h) => h.name.toLowerCase() == n.toLowerCase())) {
      throw AppException('You already have a home called “$n”.');
    }
    final id = newId();
    final now = nowUtc();
    await db.transaction(() async {
      await db.into(db.homes).insert(HomesCompanion.insert(
            id: id,
            ownerId: ctx.userId,
            name: n,
            icon: Value(icon),
            address: Value(address?.trim().isEmpty ?? true ? null : address!.trim()),
            sortOrder: Value(idx.homes.length),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('homes', id);
    });
    return id;
  }

  Future<void> updateHome(String id, {required String name, String? icon, String? address}) async {
    final n = _clean(name);
    final idx = await _index();
    if (idx.homes.any((h) => h.id != id && h.name.toLowerCase() == n.toLowerCase())) {
      throw AppException('You already have a home called “$n”.');
    }
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.homes)..where((t) => t.id.equals(id))).write(HomesCompanion(
        name: Value(n),
        icon: icon == null ? const Value.absent() : Value(icon),
        address: Value(address?.trim().isEmpty ?? true ? null : address!.trim()),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('homes', id);
    });
  }

  /// Ensures the user has at least one home and returns its id (used when the
  /// user creates a room before any home exists).
  Future<String> ensureDefaultHome() async {
    final idx = await _index();
    if (idx.homes.isNotEmpty) return idx.homes.first.id;
    return createHome(name: 'My Home');
  }

  // ------------------------------------------------------------------ rooms

  Future<String> createRoom({required String homeId, required String name, String icon = 'room', int? color}) async {
    await ctx.ensureCanWriteHome(homeId);
    final n = _clean(name);
    final idx = await _index();
    if (idx.roomsOf(homeId).any((r) => r.name.toLowerCase() == n.toLowerCase())) {
      throw AppException('This home already has a room called “$n”.');
    }
    final id = newId();
    final now = nowUtc();
    await db.transaction(() async {
      await db.into(db.rooms).insert(RoomsCompanion.insert(
            id: id,
            homeId: homeId,
            name: n,
            icon: Value(icon),
            color: Value(color),
            sortOrder: Value(idx.roomsOf(homeId).length),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('rooms', id);
    });
    return id;
  }

  Future<void> updateRoom(String id, {required String name, String? icon, int? color}) async {
    await ctx.ensureCanWriteRows('rooms', [id]);
    final n = _clean(name);
    final idx = await _index();
    final room = idx.roomById[id];
    if (room == null) throw const AppException('This room no longer exists.');
    if (idx.roomsOf(room.homeId).any((r) => r.id != id && r.name.toLowerCase() == n.toLowerCase())) {
      throw AppException('This home already has a room called “$n”.');
    }
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.rooms)..where((t) => t.id.equals(id))).write(RoomsCompanion(
        name: Value(n),
        icon: icon == null ? const Value.absent() : Value(icon),
        color: Value(color ?? room.color),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('rooms', id);
    });
  }

  // ------------------------------------------------------------------ containers

  Future<String> createSpot({
    required String roomId,
    String? parentId,
    required String name,
    String kind = 'container',
    int? capacity,
    String? notes,
    bool fragile = false,
    String? destination,
    String? movingStatus,
  }) async {
    await ctx.ensureCanWriteRows('rooms', [roomId]);
    final n = _clean(name);
    final idx = await _index();
    final room = idx.roomById[roomId];
    if (room == null) throw const AppException('Choose a room first.');
    if (idx.childrenOf(roomId: roomId, parentId: parentId).any((s) => s.name.toLowerCase() == n.toLowerCase())) {
      throw AppException('There is already a “$n” here.');
    }
    if (capacity != null && capacity < 1) throw const AppException('Capacity must be at least 1.');
    final id = newId();
    final now = nowUtc();
    await db.transaction(() async {
      await db.into(db.storageLocations).insert(StorageLocationsCompanion.insert(
            id: id,
            homeId: room.homeId,
            roomId: roomId,
            parentId: Value(parentId),
            name: n,
            kind: Value(kind),
            capacity: Value(capacity),
            notes: Value(notes?.trim().isEmpty ?? true ? null : notes!.trim()),
            fragile: Value(fragile),
            destination: Value(destination?.trim().isEmpty ?? true ? null : destination!.trim()),
            movingStatus: Value(movingStatus),
            sortOrder: Value(idx.childrenOf(roomId: roomId, parentId: parentId).length),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));
      await ctx.enqueue('storage_locations', id);
    });
    return id;
  }

  Future<void> updateSpot(
    String id, {
    required String name,
    required String kind,
    int? capacity,
    String? notes,
    bool? fragile,
    String? destination,
  }) async {
    await ctx.ensureCanWriteRows('storage_locations', [id]);
    final n = _clean(name);
    final idx = await _index();
    final spot = idx.spotById[id];
    if (spot == null) throw const AppException('This location no longer exists.');
    if (idx
        .childrenOf(roomId: spot.roomId, parentId: spot.parentId)
        .any((s) => s.id != id && s.name.toLowerCase() == n.toLowerCase())) {
      throw AppException('There is already a “$n” here.');
    }
    if (capacity != null && capacity < 1) throw const AppException('Capacity must be at least 1.');
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.storageLocations)..where((t) => t.id.equals(id))).write(StorageLocationsCompanion(
        name: Value(n),
        kind: Value(kind),
        capacity: Value(capacity),
        notes: Value(notes?.trim().isEmpty ?? true ? null : notes!.trim()),
        fragile: fragile == null ? const Value.absent() : Value(fragile),
        destination: Value(destination?.trim().isEmpty ?? true ? null : destination!.trim()),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('storage_locations', id);
    });
  }

  /// Moving Home mode: packing | packed | unpacked | null (not a moving box).
  Future<void> setMovingStatus(String id, String? status, {String? destination, bool? fragile}) async {
    final now = nowUtc();
    await db.transaction(() async {
      await (db.update(db.storageLocations)..where((t) => t.id.equals(id))).write(StorageLocationsCompanion(
        movingStatus: Value(status),
        destination: destination == null ? const Value.absent() : Value(destination.trim().isEmpty ? null : destination.trim()),
        fragile: fragile == null ? const Value.absent() : Value(fragile),
        updatedAt: Value(now),
        clientUpdatedAt: Value(now),
      ));
      await ctx.enqueue('storage_locations', id);
    });
  }

  /// Moves a container (and everything nested in it) under a new parent/room.
  Future<void> moveSpot(String id, {required String roomId, String? parentId}) async {
    await ctx.ensureCanWriteRows('storage_locations', [id]);
    final idx = await _index();
    final spot = idx.spotById[id];
    final room = idx.roomById[roomId];
    if (spot == null || room == null) throw const AppException('That location no longer exists.');
    if (parentId != null && idx.descendantsOf(id).contains(parentId)) {
      throw const AppException('A container can’t be placed inside itself.');
    }
    final subtree = idx.descendantsOf(id);
    final now = nowUtc();
    await db.transaction(() async {
      for (final sid in subtree) {
        await (db.update(db.storageLocations)..where((t) => t.id.equals(sid))).write(StorageLocationsCompanion(
          roomId: Value(roomId),
          homeId: Value(room.homeId),
          parentId: sid == id ? Value(parentId) : const Value.absent(),
          updatedAt: Value(now),
          clientUpdatedAt: Value(now),
        ));
        await ctx.enqueue('storage_locations', sid);
      }
      final items = await (db.select(db.items)..where((t) => t.storageLocationId.isIn(subtree))).get();
      for (final it in items) {
        await (db.update(db.items)..where((t) => t.id.equals(it.id))).write(ItemsCompanion(
          roomId: Value(roomId),
          homeId: Value(room.homeId),
          updatedAt: Value(now),
          clientUpdatedAt: Value(now),
          updatedBy: Value(ctx.userId),
        ));
        await ctx.enqueue('items', it.id);
      }
    });
  }

  // ------------------------------------------------------------------ reorder

  Future<void> reorder(String table, List<String> orderedIds) async {
    final now = nowUtc();
    await db.transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        await db.customStatement(
          'UPDATE $table SET sort_order = ?, updated_at = ?, client_updated_at = ? WHERE id = ?',
          [i, now.toIso8601String(), now.toIso8601String(), orderedIds[i]],
        );
        await ctx.enqueue(table, orderedIds[i]);
      }
    });
  }

  // ------------------------------------------------------------------ delete

  /// Counts what deleting would affect: (items, containers).
  Future<({int items, int containers})> impactOf({String? homeId, String? roomId, String? spotId}) async {
    final idx = await _index();
    final spots = _spotsIn(idx, homeId: homeId, roomId: roomId, spotId: spotId);
    final items = await _itemsIn(homeId: homeId, roomId: roomId, spotIds: spots);
    return (items: items.length, containers: spotId != null ? spots.length - 1 : spots.length);
  }

  Set<String> _spotsIn(LocationIndex idx, {String? homeId, String? roomId, String? spotId}) {
    if (spotId != null) return idx.descendantsOf(spotId);
    if (roomId != null) return idx.spotsOfRoom(roomId).map((s) => s.id).toSet();
    if (homeId != null) return idx.spots.where((s) => s.homeId == homeId).map((s) => s.id).toSet();
    return {};
  }

  Future<List<Item>> _itemsIn({String? homeId, String? roomId, required Set<String> spotIds}) async {
    final q = db.select(db.items)..where((t) => t.deletedAt.isNull());
    if (homeId != null) {
      q.where((t) => t.homeId.equals(homeId));
    } else if (roomId != null) {
      q.where((t) => t.roomId.equals(roomId));
    } else {
      q.where((t) => t.storageLocationId.isIn(spotIds));
    }
    return q.get();
  }

  /// Deletes a home, room or container (soft delete, synced). Items inside are
  /// moved to [resolution]'s place or left unassigned — never deleted.
  Future<void> delete({String? homeId, String? roomId, String? spotId, required DeleteResolution resolution}) async {
    if (homeId != null) await ctx.ensureCanWriteHome(homeId);
    if (roomId != null) await ctx.ensureCanWriteRows('rooms', [roomId]);
    if (spotId != null) await ctx.ensureCanWriteRows('storage_locations', [spotId]);
    assert([homeId, roomId, spotId].whereType<String>().length == 1);
    final idx = await _index();
    final spots = _spotsIn(idx, homeId: homeId, roomId: roomId, spotId: spotId);
    final items = await _itemsIn(homeId: homeId, roomId: roomId, spotIds: spots);
    final rooms = homeId != null ? idx.roomsOf(homeId).map((r) => r.id).toList() : (roomId != null ? [roomId] : <String>[]);

    final target = resolution is MoveItemsTo ? resolution.place : const ItemPlace.none();
    if (resolution is MoveItemsTo) {
      final insideDeleted = (target.spotId != null && spots.contains(target.spotId)) ||
          (target.roomId != null && rooms.contains(target.roomId)) ||
          (homeId != null && target.homeId == homeId);
      if (insideDeleted) throw const AppException('Choose a destination outside the location you are deleting.');
    }
    final toPath = idx.pathFor(target).join(' → ');
    final now = nowUtc();

    await db.transaction(() async {
      for (final it in items) {
        final fromPath = idx.pathFor(ItemPlace(homeId: it.homeId, roomId: it.roomId, spotId: it.storageLocationId)).join(' → ');
        await (db.update(db.items)..where((t) => t.id.equals(it.id))).write(ItemsCompanion(
          homeId: Value(target.homeId),
          roomId: Value(target.roomId),
          storageLocationId: Value(target.spotId),
          updatedAt: Value(now),
          clientUpdatedAt: Value(now),
          updatedBy: Value(ctx.userId),
        ));
        await ctx.enqueue('items', it.id);
        await recordHistory(ctx,
            itemId: it.id,
            itemName: it.name,
            homeId: target.homeId ?? it.homeId,
            event: HistoryEvents.moved,
            fromPath: fromPath,
            toPath: target.isAssigned ? toPath : 'Unassigned');
      }
      for (final sid in spots) {
        await _softDelete('storage_locations', sid, now);
      }
      for (final rid in rooms) {
        await _softDelete('rooms', rid, now);
      }
      if (homeId != null) await _softDelete('homes', homeId, now);
      // QR labels pointing at deleted locations stop resolving.
      final targets = [...spots, ...rooms, ?homeId];
      if (targets.isNotEmpty) {
        await (db.update(db.qrCodes)..where((t) => t.targetId.isIn(targets) & t.revokedAt.isNull()))
            .write(QrCodesCompanion(revokedAt: Value(now), updatedAt: Value(now), clientUpdatedAt: Value(now)));
        final qrs = await (db.select(db.qrCodes)..where((t) => t.targetId.isIn(targets))).get();
        for (final q in qrs) {
          await ctx.enqueue('qr_codes', q.id);
        }
      }
    });
  }

  Future<void> _softDelete(String table, String id, DateTime now) async {
    final ts = now.toIso8601String();
    await db.customStatement(
      'UPDATE $table SET deleted_at = ?, updated_at = ?, client_updated_at = ? WHERE id = ?',
      [ts, ts, ts, id],
    );
    await ctx.enqueue(table, id);
  }

  /// Records that a location was opened (for "recently viewed locations").
  Future<void> recordView(String key) => db.into(db.locationViews).insertOnConflictUpdate(
        LocationViewsCompanion.insert(locationKey: key, lastViewedAt: nowUtc()),
      );
}

final locationRepositoryProvider = Provider<LocationRepository>((ref) => LocationRepository(ref.watch(writeContextProvider)));

final recentLocationViewsProvider = StreamProvider<List<LocationView>>((ref) {
  final db = ref.watch(writeContextProvider).db;
  return (db.select(db.locationViews)
        ..orderBy([(t) => OrderingTerm.desc(t.lastViewedAt)])
        ..limit(8))
      .watch();
});
