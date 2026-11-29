import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/text_match.dart';
import '../../../locations/domain/location_index.dart';
import '../../domain/catalog.dart';

enum QuickFilter { all, favorites, recentlyAdded, recentlyUpdated, unassigned, missing, lent }

enum ItemSort { nameAsc, nameDesc, newest, oldest, updated }

extension ItemSortLabel on ItemSort {
  String get label => switch (this) {
        ItemSort.nameAsc => 'Name A–Z',
        ItemSort.nameDesc => 'Name Z–A',
        ItemSort.newest => 'Recently added',
        ItemSort.oldest => 'Oldest first',
        ItemSort.updated => 'Recently updated',
      };
}

enum DateRangeFilter { any, last7, last30, custom }

@immutable
class ItemsFilter {
  const ItemsFilter({
    this.query = '',
    this.quick = QuickFilter.all,
    this.categoryIds = const {},
    this.place,
    this.favoritesOnly = false,
    this.dateRange = DateRangeFilter.any,
    this.from,
    this.to,
    this.sort = ItemSort.newest,
  });

  final String query;
  final QuickFilter quick;
  final Set<String> categoryIds;
  final ItemPlace? place;
  final bool favoritesOnly;
  final DateRangeFilter dateRange;
  final DateTime? from;
  final DateTime? to;
  final ItemSort sort;

  /// Number of filters set in the filter sheet (for the badge).
  int get activeCount =>
      (categoryIds.isNotEmpty ? 1 : 0) + (place != null ? 1 : 0) + (favoritesOnly ? 1 : 0) + (dateRange != DateRangeFilter.any ? 1 : 0);

  bool get isFiltering => query.trim().isNotEmpty || quick != QuickFilter.all || activeCount > 0;

  ItemsFilter copyWith({
    String? query,
    QuickFilter? quick,
    Set<String>? categoryIds,
    ItemPlace? Function()? place,
    bool? favoritesOnly,
    DateRangeFilter? dateRange,
    DateTime? Function()? from,
    DateTime? Function()? to,
    ItemSort? sort,
  }) =>
      ItemsFilter(
        query: query ?? this.query,
        quick: quick ?? this.quick,
        categoryIds: categoryIds ?? this.categoryIds,
        place: place != null ? place() : this.place,
        favoritesOnly: favoritesOnly ?? this.favoritesOnly,
        dateRange: dateRange ?? this.dateRange,
        from: from != null ? from() : this.from,
        to: to != null ? to() : this.to,
        sort: sort ?? this.sort,
      );

  ItemsFilter clearSheet() => ItemsFilter(query: query, quick: quick, sort: sort);
}

/// Applies a filter to the catalog. Pure — unit tested.
List<ItemView> applyItemsFilter(Catalog catalog, ItemsFilter f, {DateTime? now}) {
  final n = now ?? DateTime.now();
  var list = catalog.active;
  switch (f.quick) {
    case QuickFilter.all:
      break;
    case QuickFilter.favorites:
      list = list.where((v) => v.isFavorite).toList();
    case QuickFilter.recentlyAdded:
      list = list.where((v) => n.difference(v.item.createdAt.toLocal()).inDays <= 30).toList();
    case QuickFilter.recentlyUpdated:
      list = list.where((v) => n.difference(v.item.updatedAt.toLocal()).inDays <= 30).toList();
    case QuickFilter.unassigned:
      list = list.where((v) => !v.isAssigned).toList();
    case QuickFilter.missing:
      list = list.where((v) => v.isMissing).toList();
    case QuickFilter.lent:
      list = list.where((v) => v.activeLoan != null).toList();
  }
  if (f.categoryIds.isNotEmpty) list = list.where((v) => f.categoryIds.contains(v.item.categoryId)).toList();
  if (f.favoritesOnly) list = list.where((v) => v.isFavorite).toList();
  final p = f.place;
  if (p != null) {
    if (p.spotId != null) {
      final ids = catalog.locations.descendantsOf(p.spotId!);
      list = list.where((v) => ids.contains(v.item.storageLocationId)).toList();
    } else if (p.roomId != null) {
      list = list.where((v) => v.item.roomId == p.roomId).toList();
    } else if (p.homeId != null) {
      list = list.where((v) => v.item.homeId == p.homeId).toList();
    } else {
      list = list.where((v) => !v.isAssigned).toList();
    }
  }
  switch (f.dateRange) {
    case DateRangeFilter.any:
      break;
    case DateRangeFilter.last7:
      list = list.where((v) => n.difference(v.item.createdAt.toLocal()).inDays < 7).toList();
    case DateRangeFilter.last30:
      list = list.where((v) => n.difference(v.item.createdAt.toLocal()).inDays < 30).toList();
    case DateRangeFilter.custom:
      list = list.where((v) {
        final c = v.item.createdAt.toLocal();
        if (f.from != null && c.isBefore(f.from!)) return false;
        if (f.to != null && c.isAfter(f.to!.add(const Duration(days: 1)))) return false;
        return true;
      }).toList();
  }
  final terms = tokenize(f.query);
  if (terms.isNotEmpty) {
    list = list.where((v) {
      final tokens = tokenize(
          '${v.name} ${v.category?.name ?? ''} ${v.path.join(' ')} ${v.tags.map((t) => t.name).join(' ')} ${v.item.serialNumber ?? ''} ${v.item.description ?? ''}');
      return terms.every((t) => tokens.any((x) => x.startsWith(t) || x == t));
    }).toList();
  }
  final sorted = [...list];
  int byName(ItemView a, ItemView b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());
  switch (f.sort) {
    case ItemSort.nameAsc:
      sorted.sort(byName);
    case ItemSort.nameDesc:
      sorted.sort((a, b) => byName(b, a));
    case ItemSort.newest:
      sorted.sort((a, b) => b.item.createdAt.compareTo(a.item.createdAt));
    case ItemSort.oldest:
      sorted.sort((a, b) => a.item.createdAt.compareTo(b.item.createdAt));
    case ItemSort.updated:
      sorted.sort((a, b) => b.item.updatedAt.compareTo(a.item.updatedAt));
  }
  return sorted;
}

class ItemsFilterController extends Notifier<ItemsFilter> {
  @override
  ItemsFilter build() => const ItemsFilter();
  void set(ItemsFilter f) => state = f;
}

final itemsFilterProvider = NotifierProvider<ItemsFilterController, ItemsFilter>(ItemsFilterController.new);
