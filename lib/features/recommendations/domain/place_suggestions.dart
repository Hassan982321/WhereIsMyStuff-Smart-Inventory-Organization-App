import 'package:collection/collection.dart';

import '../../../core/utils/text_match.dart';
import '../../items/domain/catalog.dart';
import '../../locations/domain/location_index.dart';

/// A suggested storage place with the reason it was suggested.
class PlaceSuggestion {
  const PlaceSuggestion({required this.place, required this.path, required this.reason, required this.score});
  final ItemPlace place;
  final List<String> path;
  final String reason;
  final double score;
}

/// Suggests where a new item could be stored, using only the user's existing
/// inventory: where items of the same category live, and where items with
/// similar names are kept.
List<PlaceSuggestion> suggestPlacesFor(Catalog catalog, {String? categoryId, String name = '', int limit = 3}) {
  final scores = <ItemPlace, double>{};
  final reasons = <ItemPlace, String>{};

  if (categoryId != null) {
    final same = catalog.active.where((v) => v.item.categoryId == categoryId && v.isAssigned).toList();
    final byPlace = groupBy(same, (ItemView v) => v.place);
    final catName = catalog.categoryById(categoryId)?.name ?? 'this category';
    byPlace.forEach((place, list) {
      scores[place] = (scores[place] ?? 0) + list.length * 2.0;
      reasons[place] = '${list.length} other ${catName.toLowerCase()} ${list.length == 1 ? 'item is' : 'items are'} here';
    });
  }

  final tokens = tokenize(name).where((t) => t.length >= 3).toList();
  if (tokens.isNotEmpty) {
    for (final v in catalog.active.where((v) => v.isAssigned)) {
      final other = tokenize(v.name);
      final shared = tokens.where((t) => other.any((o) => o == t || (t.length >= 4 && o.startsWith(t)))).length;
      if (shared == 0) continue;
      scores[v.place] = (scores[v.place] ?? 0) + shared * 3.0;
      reasons.putIfAbsent(v.place, () => 'Similar to “${v.name}” stored here');
    }
  }

  final idx = catalog.locations;
  return scores.entries
      .where((e) => e.key.isAssigned && (e.key.spotId == null || idx.spotById.containsKey(e.key.spotId)))
      .sorted((a, b) => b.value.compareTo(a.value))
      .take(limit)
      .map((e) => PlaceSuggestion(place: e.key, path: idx.pathFor(e.key), reason: reasons[e.key] ?? '', score: e.value))
      .toList();
}
