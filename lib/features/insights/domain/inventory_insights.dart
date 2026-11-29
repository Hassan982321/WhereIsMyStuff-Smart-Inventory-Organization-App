import 'package:collection/collection.dart';

import '../../../core/database/app_database.dart';
import '../../items/domain/catalog.dart';

class BarDatum {
  const BarDatum(this.label, this.value, {this.color, this.id});
  final String label;
  final int value;
  final int? color;
  final String? id;
}

/// Statistics derived from the catalog (pure, tested).
class InventoryInsights {
  InventoryInsights(this.catalog, {DateTime? now}) : now = now ?? DateTime.now();
  final Catalog catalog;
  final DateTime now;

  List<ItemView> get _items => catalog.active;

  int get itemCount => _items.length;
  int get totalQuantity => _items.fold(0, (s, v) => s + v.item.quantity);

  /// Sum of purchase prices × quantity (items without a price are ignored).
  double get estimatedValue =>
      _items.fold(0.0, (s, v) => s + (v.item.purchasePrice ?? 0) * v.item.quantity);

  /// Most common currency among priced items (for formatting).
  String? get currency => _items
      .map((v) => v.item.currency)
      .whereType<String>()
      .groupFoldBy<String, int>((c) => c, (a, _) => (a ?? 0) + 1)
      .entries
      .sorted((a, b) => b.value.compareTo(a.value))
      .firstOrNull
      ?.key;

  int get pricedCount => _items.where((v) => v.item.purchasePrice != null).length;

  List<BarDatum> get byCategory {
    final groups = groupBy(_items, (ItemView v) => v.item.categoryId);
    return groups.entries
        .map((e) {
          final cat = catalog.categoryById(e.key);
          return BarDatum(cat?.name ?? 'Uncategorized', e.value.length, color: cat?.color, id: e.key);
        })
        .sorted((a, b) => b.value.compareTo(a.value))
        .toList();
  }

  List<BarDatum> get byRoom {
    final rooms = catalog.locations.rooms;
    final data = [
      for (final r in rooms) BarDatum(r.name, catalog.countInRoom(r.id), color: r.color, id: r.id),
    ].where((d) => d.value > 0).sorted((a, b) => b.value.compareTo(a.value)).toList();
    final unassigned = catalog.unassigned.length;
    if (unassigned > 0) data.add(BarDatum('No location', unassigned));
    return data;
  }

  Map<String, int> get byCondition {
    final m = <String, int>{};
    for (final v in _items) {
      m[v.item.condition] = (m[v.item.condition] ?? 0) + 1;
    }
    return m;
  }

  DateTime get _today => DateTime(now.year, now.month, now.day);

  /// Warranties that ended in the last 90 days or end in the next 60.
  List<ItemView> get warrantyWatch => _items.where((v) {
        final w = v.item.warrantyExpiresOn;
        if (w == null) return false;
        final days = DateTime(w.toLocal().year, w.toLocal().month, w.toLocal().day).difference(_today).inDays;
        return days >= -90 && days <= 60;
      }).sortedBy((v) => v.item.warrantyExpiresOn!).toList();

  List<ItemView> get expiredWarranties =>
      warrantyWatch.where((v) => v.item.warrantyExpiresOn!.toLocal().isBefore(_today)).toList();

  List<ItemView> get mostUsed => catalog.frequentlyAccessed.take(5).toList();

  /// Containers with a capacity, sorted by fill ratio (fullest first).
  List<({StorageLocation spot, int count, double ratio})> get fullest => catalog.locations.spots
      .where((s) => s.capacity != null && s.capacity! > 0)
      .map((s) {
        final n = catalog.itemsInSpot(s.id).length;
        return (spot: s, count: n, ratio: n / s.capacity!);
      })
      .sorted((a, b) => b.ratio.compareTo(a.ratio))
      .take(5)
      .toList();

  List<ItemView> get addedThisMonth =>
      _items.where((v) => v.item.createdAt.toLocal().isAfter(DateTime(now.year, now.month))).toList();
}
