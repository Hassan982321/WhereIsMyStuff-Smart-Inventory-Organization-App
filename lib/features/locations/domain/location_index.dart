import 'package:collection/collection.dart';

import '../../../core/database/app_database.dart';

/// Where an item is (or should be) stored. All fields null = unassigned.
class ItemPlace {
  const ItemPlace({this.homeId, this.roomId, this.spotId});
  const ItemPlace.none() : this();

  final String? homeId;
  final String? roomId;

  /// Storage location (container) id.
  final String? spotId;

  bool get isAssigned => homeId != null;

  @override
  bool operator ==(Object other) =>
      other is ItemPlace && other.homeId == homeId && other.roomId == roomId && other.spotId == spotId;

  @override
  int get hashCode => Object.hash(homeId, roomId, spotId);
}

/// Kinds of storage locations with display metadata keys (see `kindIcon`).
abstract final class SpotKinds {
  static const cupboard = 'cupboard';
  static const wardrobe = 'wardrobe';
  static const drawer = 'drawer';
  static const shelf = 'shelf';
  static const box = 'box';
  static const bag = 'bag';
  static const container = 'container';
  static const other = 'other';

  static const all = [cupboard, wardrobe, drawer, shelf, box, bag, container, other];

  static String label(String kind) => switch (kind) {
        cupboard => 'Cupboard',
        wardrobe => 'Wardrobe',
        drawer => 'Drawer',
        shelf => 'Shelf',
        box => 'Box',
        bag => 'Bag',
        container => 'Container',
        _ => 'Other',
      };
}

/// In-memory view of the whole location hierarchy (homes are few, so this is
/// cheap) with fast path and descendant lookups.
class LocationIndex {
  LocationIndex({required List<Home> homes, required List<Room> rooms, required List<StorageLocation> spots})
      : homes = homes.sortedBy<num>((h) => h.sortOrder),
        rooms = rooms.sortedBy<num>((r) => r.sortOrder),
        spots = spots.sortedBy<num>((s) => s.sortOrder),
        homeById = {for (final h in homes) h.id: h},
        roomById = {for (final r in rooms) r.id: r},
        spotById = {for (final s in spots) s.id: s};

  static final empty = LocationIndex(homes: const [], rooms: const [], spots: const []);

  final List<Home> homes;
  final List<Room> rooms;
  final List<StorageLocation> spots;
  final Map<String, Home> homeById;
  final Map<String, Room> roomById;
  final Map<String, StorageLocation> spotById;

  bool get hasMultipleHomes => homes.length > 1;

  List<Room> roomsOf(String homeId) => rooms.where((r) => r.homeId == homeId).toList();

  /// Direct child containers of a room (parentId == null) or of a container.
  List<StorageLocation> childrenOf({required String roomId, String? parentId}) =>
      spots.where((s) => s.roomId == roomId && s.parentId == parentId).toList();

  List<StorageLocation> spotsOfRoom(String roomId) => spots.where((s) => s.roomId == roomId).toList();

  /// The container and all nested containers below it.
  Set<String> descendantsOf(String spotId) {
    final out = <String>{spotId};
    var frontier = [spotId];
    while (frontier.isNotEmpty) {
      final next = spots.where((s) => frontier.contains(s.parentId)).map((s) => s.id).toList();
      next.removeWhere(out.contains);
      out.addAll(next);
      frontier = next;
    }
    return out;
  }

  /// Chain of containers from the room down to [spotId].
  List<StorageLocation> spotChain(String spotId) {
    final chain = <StorageLocation>[];
    var cur = spotById[spotId];
    var guard = 0;
    while (cur != null && guard++ < 32) {
      chain.insert(0, cur);
      cur = cur.parentId == null ? null : spotById[cur.parentId];
    }
    return chain;
  }

  int depthOf(String spotId) => spotChain(spotId).length;

  /// Human path, e.g. ["Bedroom", "Wardrobe", "Top Drawer"]. The home name is
  /// included when the user has more than one home or [withHome] is true.
  List<String> pathFor(ItemPlace place, {bool? withHome}) {
    final segments = <String>[];
    final includeHome = withHome ?? hasMultipleHomes;
    final home = place.homeId == null ? null : homeById[place.homeId];
    if (includeHome && home != null) segments.add(home.name);
    final room = place.roomId == null ? null : roomById[place.roomId];
    if (room != null) segments.add(room.name);
    if (place.spotId != null) segments.addAll(spotChain(place.spotId!).map((s) => s.name));
    if (segments.isEmpty && home != null) segments.add(home.name);
    return segments;
  }

  ItemPlace placeOfSpot(String spotId) {
    final s = spotById[spotId];
    return s == null ? const ItemPlace.none() : ItemPlace(homeId: s.homeId, roomId: s.roomId, spotId: s.id);
  }

  ItemPlace placeOfRoom(String roomId) {
    final r = roomById[roomId];
    return r == null ? const ItemPlace.none() : ItemPlace(homeId: r.homeId, roomId: r.id);
  }

  /// Every selectable place (rooms and containers) with its path, for pickers
  /// and the "find a location" search.
  List<({ItemPlace place, List<String> path, String kind})> allPlaces() {
    final out = <({ItemPlace place, List<String> path, String kind})>[];
    for (final r in rooms) {
      final p = ItemPlace(homeId: r.homeId, roomId: r.id);
      out.add((place: p, path: pathFor(p), kind: 'room'));
    }
    for (final s in spots) {
      final p = ItemPlace(homeId: s.homeId, roomId: s.roomId, spotId: s.id);
      out.add((place: p, path: pathFor(p), kind: s.kind));
    }
    return out;
  }
}
