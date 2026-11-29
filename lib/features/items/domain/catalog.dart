import 'package:collection/collection.dart';

import '../../../core/database/app_database.dart';
import '../../locations/domain/location_index.dart';

/// Everything a screen needs to display one item.
class ItemView {
  ItemView({
    required this.item,
    required this.path,
    this.category,
    this.images = const [],
    this.tags = const [],
    this.isFavorite = false,
    this.viewCount = 0,
    this.lastViewedAt,
    this.activeLoan,
  });

  final Item item;

  /// Storage path segments, e.g. ["Bedroom", "Wardrobe", "Top Drawer"].
  final List<String> path;
  final Category? category;
  final List<ItemImage> images;
  final List<Tag> tags;
  final bool isFavorite;
  final int viewCount;
  final DateTime? lastViewedAt;
  final Loan? activeLoan;

  String get id => item.id;
  String get name => item.name;
  ItemPlace get place => ItemPlace(homeId: item.homeId, roomId: item.roomId, spotId: item.storageLocationId);
  bool get isAssigned => item.homeId != null;
  bool get isMissing => item.status == 'missing';
  bool get isArchived => item.archivedAt != null;
  bool get isDeleted => item.deletedAt != null;
  String get pathText => path.isEmpty ? 'No location' : path.join(' → ');

  List<ItemImage> get photos => images.where((i) => i.kind == 'photo').toList();
  ItemImage? get cover => photos.firstOrNull;
}

/// Reactive snapshot of the local inventory. Built in one pass from the
/// database (see `catalog_provider.dart`) and shared by every screen.
class Catalog {
  Catalog({
    required this.locations,
    required this.all,
    required this.categories,
    required this.tags,
    this.deleted = const [],
  }) : byId = {for (final v in all) v.id: v};

  static final empty = Catalog(locations: LocationIndex.empty, all: const [], categories: const [], tags: const []);

  final LocationIndex locations;

  /// Every non-deleted item, including archived ones.
  final List<ItemView> all;

  /// Soft-deleted items (recently deleted, recoverable for 30 days).
  final List<ItemView> deleted;
  final List<Category> categories;
  final List<Tag> tags;
  final Map<String, ItemView> byId;

  late final List<ItemView> active = all.where((v) => !v.isArchived).toList();
  late final List<ItemView> archived = all.where((v) => v.isArchived).toList();
  late final List<ItemView> favorites = active.where((v) => v.isFavorite).toList();
  late final List<ItemView> missing = active.where((v) => v.isMissing).toList();
  late final List<ItemView> unassigned = active.where((v) => !v.isAssigned).toList();
  late final List<ItemView> lent = active.where((v) => v.activeLoan != null).toList();

  late final List<ItemView> recentlyAdded =
      active.sortedBy<DateTime>((v) => v.item.createdAt).reversed.toList();

  late final List<ItemView> frequentlyAccessed =
      active.where((v) => v.viewCount > 0).sortedBy<num>((v) => v.viewCount).reversed.toList();

  Category? categoryById(String? id) => id == null ? null : categories.firstWhereOrNull((c) => c.id == id);

  /// Items directly in a container, or in it and every nested container.
  List<ItemView> itemsInSpot(String spotId, {bool includeNested = false}) {
    final ids = includeNested ? locations.descendantsOf(spotId) : {spotId};
    return active.where((v) => ids.contains(v.item.storageLocationId)).toList();
  }

  List<ItemView> itemsInRoom(String roomId, {bool directOnly = false}) => active
      .where((v) => v.item.roomId == roomId && (!directOnly || v.item.storageLocationId == null))
      .toList();

  List<ItemView> itemsInHome(String homeId) => active.where((v) => v.item.homeId == homeId).toList();

  int countInSpot(String spotId) => itemsInSpot(spotId, includeNested: true).length;
  int countInRoom(String roomId) => itemsInRoom(roomId).length;

  /// Share of items that have a location (0…1).
  double get organizedRatio => active.isEmpty ? 0 : (active.length - unassigned.length) / active.length;
}
