import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/database/system_categories.dart';
import 'package:where_is_my_stuff/features/insights/domain/inventory_insights.dart';
import 'package:where_is_my_stuff/features/recommendations/domain/place_suggestions.dart';
import 'package:where_is_my_stuff/features/recommendations/domain/recommendation_engine.dart';

import 'search_fixture.dart';

void main() {
  late SearchFixture f;

  setUp(() async => f = await SearchFixture.create());
  tearDown(() => f.db.close());

  test('suggests consolidating electronics into the place most of them use', () async {
    final recs = RecommendationEngine.build(await f.catalog());
    final r = recs.firstWhere((r) => r.kind == RecommendationKind.consolidate);
    expect(r.targetPath, ['Garage']);
    expect(r.items.map((v) => v.name).toSet(), {'Phone charger', 'Laptop charger'});
  });

  test('suggests a place for unassigned items from same-category items', () async {
    final recs = RecommendationEngine.build(await f.catalog());
    final r = recs.firstWhere((r) => r.kind == RecommendationKind.assignLocation);
    expect(r.items.single.name, 'Scissors');
    expect(r.targetPath, ['Garage', 'Tool Box']);
  });

  test('flags frequently used items stored deep inside containers', () async {
    for (var i = 0; i < 3; i++) {
      await f.items.recordView(f.ids['Passport']!);
    }
    final recs = RecommendationEngine.build(await f.catalog());
    final r = recs.firstWhere((r) => r.kind == RecommendationKind.easierAccess);
    expect(r.items.single.name, 'Passport');
    expect(r.targetPath, ['Bedroom', 'Wardrobe']);
  });

  test('flags over-capacity containers and missing receipts', () async {
    final recs = RecommendationEngine.build(await f.catalog());
    expect(recs.any((r) => r.kind == RecommendationKind.overCapacity && r.spotId == f.toolBox), isTrue);
    final receipt = recs.firstWhere((r) => r.kind == RecommendationKind.missingReceipt);
    expect(receipt.items.single.name, 'Screwdriver set');
  });

  test('applying a consolidation move clears that tip', () async {
    var recs = RecommendationEngine.build(await f.catalog());
    final r = recs.firstWhere((r) => r.kind == RecommendationKind.consolidate);
    await f.items.move(r.items.map((v) => v.id), r.target!);
    recs = RecommendationEngine.build(await f.catalog());
    expect(recs.any((r) => r.kind == RecommendationKind.consolidate), isFalse);
  });

  test('place suggestions use similar names', () async {
    final s = suggestPlacesFor(await f.catalog(), name: 'Charger for tablet');
    expect(s, isNotEmpty);
    expect(s.first.reason, contains('charger'));
  });

  group('InventoryInsights', () {
    test('counts, value and breakdowns', () async {
      final ins = InventoryInsights(await f.catalog());
      expect(ins.itemCount, 9);
      expect(ins.totalQuantity, 11);
      expect(ins.estimatedValue, 80);
      expect(ins.currency, 'USD');
      final cat = ins.byCategory.first;
      expect(cat.id, SystemCategories.electronics.id);
      expect(cat.value, 4);
      expect(ins.byRoom.any((d) => d.label == 'No location' && d.value == 1), isTrue);
      expect(ins.warrantyWatch.single.name, 'Screwdriver set');
      expect(ins.fullest.first.ratio, 2.0);
    });
  });
}
