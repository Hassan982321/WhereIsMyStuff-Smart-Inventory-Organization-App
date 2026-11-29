import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/features/search/domain/search_engine.dart';

import 'search_fixture.dart';

void main() {
  group('QueryParser', () {
    test('question about one item', () {
      final q = QueryParser.parse('Where is my passport?');
      expect(q.terms, ['passport']);
      expect(q.isQuestion, isTrue);
      expect(q.locationTerms, isEmpty);
    });

    test('everything in a place', () {
      final q = QueryParser.parse('Show everything in my garage');
      expect(q.locationTerms, ['garage']);
      expect(q.terms, isEmpty);
    });

    test('favorites flag', () {
      final q = QueryParser.parse('show my favorite items');
      expect(q.favoritesOnly, isTrue);
      expect(q.terms, isEmpty);
    });

    test('plural is stemmed', () {
      expect(QueryParser.parse('find my chargers').terms, ['charger']);
    });

    test('filler-only input is empty', () {
      expect(QueryParser.parse('where is my').isEmpty, isTrue);
    });
  });

  group('SearchEngine', () {
    late SearchFixture f;
    late SearchEngine engine;

    setUp(() async {
      f = await SearchFixture.create();
      engine = SearchEngine(await f.catalog());
    });
    tearDown(() => f.db.close());

    test('finds the passport with its full path', () {
      final r = engine.search('Where is my passport?');
      expect(r.items.first.name, 'Passport');
      expect(r.items.first.path, ['Bedroom', 'Wardrobe', 'Top Drawer']);
    });

    test('scopes "everything in my garage" including nested containers', () {
      final r = engine.search('Show everything in my garage');
      expect(r.scope?.path.last, 'Garage');
      expect(r.items.map((v) => v.name).toSet(), {'USB cable', 'HDMI cable', 'Hammer', 'Screwdriver set'});
    });

    test('favorites query returns only favorites', () {
      expect(engine.search('show my favorite items').items.map((v) => v.name), ['Winter jacket']);
    });

    test('plural query finds both chargers', () {
      expect(engine.search('find my chargers').items.map((v) => v.name).toSet(), {'Phone charger', 'Laptop charger'});
    });

    test('matches by category name and by location words', () {
      expect(engine.search('electronics').items.length, 4);
      expect(engine.search('cable garage').items.map((v) => v.name).toSet(), {'USB cable', 'HDMI cable'});
    });

    test('tolerates a typo', () {
      expect(engine.search('jaket').items.first.name, 'Winter jacket');
    });

    test('suggests a close name when nothing matches', () {
      final r = engine.search('winterjacket');
      expect(r.items, isEmpty);
      expect(r.suggestions, contains('Winter jacket'));
    });

    test('returns matching places', () {
      final r = engine.search('drawer');
      expect(r.places.first.path.last, 'Top Drawer');
    });
  });

  group('AssistantComposer', () {
    late SearchFixture f;
    late SearchEngine engine;

    setUp(() async {
      f = await SearchFixture.create();
      engine = SearchEngine(await f.catalog());
    });
    tearDown(() => f.db.close());

    test('answers with the stored location', () {
      final a = AssistantComposer.answer(engine, 'Where did I put my passport?');
      expect(a.text, contains('Bedroom → Wardrobe → Top Drawer'));
      expect(a.items.single.name, 'Passport');
    });

    test('never invents an answer for unknown items', () {
      final a = AssistantComposer.answer(engine, 'Where is my umbrella?');
      expect(a.items, isEmpty);
      expect(a.text, contains('couldn’t find'));
    });

    test('describes the contents of a place', () {
      final a = AssistantComposer.answer(engine, 'What is in the garage?');
      expect(a.scope?.path.last, 'Garage');
      expect(a.text, contains('4 items'));
    });

    test('reports an unassigned item honestly', () {
      final a = AssistantComposer.answer(engine, 'Where are my scissors?');
      expect(a.text, contains('no location saved'));
    });
  });
}
