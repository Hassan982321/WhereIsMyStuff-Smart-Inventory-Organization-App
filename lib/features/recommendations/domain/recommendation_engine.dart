import 'package:collection/collection.dart';

import '../../items/domain/catalog.dart';
import '../../locations/domain/location_index.dart';
import 'place_suggestions.dart';

enum RecommendationKind { consolidate, easierAccess, assignLocation, overCapacity, missingReceipt }

/// One actionable tip derived from the user's real inventory.
class Recommendation {
  const Recommendation({
    required this.id,
    required this.kind,
    required this.title,
    required this.reason,
    required this.items,
    this.target,
    this.targetPath = const [],
    this.spotId,
  });

  /// Stable id (for dismissing during a session).
  final String id;
  final RecommendationKind kind;
  final String title;
  final String reason;
  final List<ItemView> items;

  /// Suggested place to move [items] to (null when the action is "open").
  final ItemPlace? target;
  final List<String> targetPath;

  /// Container concerned (over-capacity tips).
  final String? spotId;

  bool get canApplyMove => target != null && items.isNotEmpty;
}

/// Pure recommendation rules — no network, no AI.
abstract final class RecommendationEngine {
  static const frequentViews = 3;

  static List<Recommendation> build(Catalog catalog) {
    final out = <Recommendation>[
      ..._consolidate(catalog),
      ..._easierAccess(catalog),
      ..._assign(catalog),
      ..._overCapacity(catalog),
      ..._missingReceipt(catalog),
    ];
    return out;
  }

  /// (1) Same-category items spread over ≥3 places → gather at the majority place.
  static List<Recommendation> _consolidate(Catalog c) {
    final out = <Recommendation>[];
    final byCat = groupBy(c.active.where((v) => v.isAssigned && v.item.categoryId != null), (ItemView v) => v.item.categoryId!);
    byCat.forEach((catId, list) {
      final byPlace = groupBy(list, (ItemView v) => v.place);
      if (byPlace.length < 3) return;
      final majority = byPlace.entries.sorted((a, b) => b.value.length.compareTo(a.value.length)).first;
      final elsewhere = list.where((v) => v.place != majority.key).toList();
      final name = c.categoryById(catId)?.name ?? 'Similar';
      out.add(Recommendation(
        id: 'consolidate:$catId',
        kind: RecommendationKind.consolidate,
        title: 'Keep your ${name.toLowerCase()} together',
        reason: '${list.length} ${name.toLowerCase()} items are spread across ${byPlace.length} places. '
            '${majority.value.length} are already in ${c.locations.pathFor(majority.key).join(' → ')}.',
        items: elsewhere,
        target: majority.key,
        targetPath: c.locations.pathFor(majority.key),
      ));
    });
    return out;
  }

  /// (2) Frequently used items stored deep inside containers or in boxes.
  static List<Recommendation> _easierAccess(Catalog c) {
    final idx = c.locations;
    final out = <Recommendation>[];
    for (final v in c.active) {
      if (v.viewCount < frequentViews || v.item.storageLocationId == null) continue;
      final chain = idx.spotChain(v.item.storageLocationId!);
      final inBox = chain.any((s) => s.kind == 'box');
      if (chain.length < 2 && !inBox) continue;
      // Suggest the top-level container in the same room (or the room itself).
      final top = chain.firstWhereOrNull((s) => s.kind != 'box');
      final target = top != null && top.id != v.item.storageLocationId
          ? idx.placeOfSpot(top.id)
          : ItemPlace(homeId: v.item.homeId, roomId: v.item.roomId);
      out.add(Recommendation(
        id: 'access:${v.id}',
        kind: RecommendationKind.easierAccess,
        title: 'Make ${v.name} easier to reach',
        reason: 'You opened it ${v.viewCount} times, but it is ${inBox ? 'packed in a box' : 'nested ${chain.length} levels deep'} '
            '(${v.pathText}).',
        items: [v],
        target: target,
        targetPath: idx.pathFor(target),
      ));
    }
    return out;
  }

  /// (3) Unassigned items → best guess from the user's own patterns.
  static List<Recommendation> _assign(Catalog c) {
    final out = <Recommendation>[];
    for (final v in c.unassigned) {
      final s = suggestPlacesFor(c, categoryId: v.item.categoryId, name: v.name, limit: 1).firstOrNull;
      out.add(Recommendation(
        id: 'assign:${v.id}',
        kind: RecommendationKind.assignLocation,
        title: 'Give ${v.name} a home',
        reason: s == null ? 'This item has no storage location yet.' : 'No location yet. ${s.reason}.',
        items: [v],
        target: s?.place,
        targetPath: s?.path ?? const [],
      ));
    }
    return out;
  }

  /// (4) Containers holding more items than their capacity.
  static List<Recommendation> _overCapacity(Catalog c) {
    final out = <Recommendation>[];
    for (final s in c.locations.spots) {
      final cap = s.capacity;
      if (cap == null) continue;
      final items = c.itemsInSpot(s.id);
      if (items.length <= cap) continue;
      out.add(Recommendation(
        id: 'capacity:${s.id}',
        kind: RecommendationKind.overCapacity,
        title: '${s.name} is over capacity',
        reason: 'It holds ${items.length} items but is set for $cap. Consider moving some elsewhere.',
        items: items,
        spotId: s.id,
      ));
    }
    return out;
  }

  /// (5) Items with a warranty date but no receipt photo.
  static List<Recommendation> _missingReceipt(Catalog c) {
    final items = c.active
        .where((v) => v.item.warrantyExpiresOn != null && !v.images.any((i) => i.kind == 'receipt' || i.kind == 'warranty'))
        .toList();
    if (items.isEmpty) return const [];
    return [
      Recommendation(
        id: 'receipt',
        kind: RecommendationKind.missingReceipt,
        title: 'Add receipts for warranty claims',
        reason: '${items.length} ${items.length == 1 ? 'item has' : 'items have'} a warranty date but no receipt photo.',
        items: items,
      ),
    ];
  }
}
