import 'package:collection/collection.dart';

import '../../../core/utils/text_match.dart';
import '../../items/domain/catalog.dart';
import '../../locations/domain/location_index.dart';

/// A natural-language query reduced to filters. Fully local — no AI service.
class ParsedQuery {
  const ParsedQuery({
    required this.raw,
    required this.terms,
    this.locationTerms = const [],
    this.favoritesOnly = false,
    this.missingOnly = false,
    this.lentOnly = false,
    this.unassignedOnly = false,
    this.isQuestion = false,
  });

  final String raw;

  /// Stemmed content words to match against items.
  final List<String> terms;

  /// Words naming a place ("garage", "top drawer") from "everything in …".
  final List<String> locationTerms;
  final bool favoritesOnly;
  final bool missingOnly;
  final bool lentOnly;
  final bool unassignedOnly;

  /// "Where is my passport?" style question (singular answer expected).
  final bool isQuestion;

  bool get isEmpty =>
      terms.isEmpty && locationTerms.isEmpty && !favoritesOnly && !missingOnly && !lentOnly && !unassignedOnly;
}

abstract final class QueryParser {
  static const _stop = {
    'where', 'is', 'are', 'was', 'were', 'my', 'the', 'a', 'an', 'find', 'show', 'me', 'all', 'did', 'i', 'put',
    'keep', 'kept', 'store', 'stored', 'can', 'you', 'please', 'what', 'whats', 'of', 'for', 'item', 'items',
    'thing', 'things', 'stuff', 'everything', 'list', 'do', 'have', 'located', 'search', 'get', 'see', 'there',
    'any', 'which', 'it', 'them', 'to', 'on', 'our', 'we', 'your', 'some', 'look', 'looking', 'need', 'want',
    'tell', 'about', 'with', 'how', 'many', 'much', 'got', 'own', 'that', 'this', 'these', 'those',
  };

  static ParsedQuery parse(String input) {
    final raw = input.trim();
    var text = normalizeText(raw).replaceAll("'s", '');
    final isQuestion = text.startsWith('where') || raw.endsWith('?');

    bool takeFlag(List<String> words) {
      var found = false;
      for (final w in words) {
        final re = RegExp('\\b$w\\b');
        if (re.hasMatch(text)) {
          found = true;
          text = text.replaceAll(re, ' ');
        }
      }
      return found;
    }

    final fav = takeFlag(['favorites', 'favourites', 'favorite', 'favourite', 'starred']);
    final missing = takeFlag(['missing', 'lost']);
    final lent = takeFlag(['lent', 'borrowed', 'lending', 'loaned']);
    final unassigned = takeFlag(['unassigned', 'without location', 'no location']);

    var locationTerms = <String>[];
    // "everything in the garage", "what is in box 3", "items inside the wardrobe"
    final m = RegExp(r'\b(?:in|inside|from|at)\s+(?:the|my|our)?\s*(.+)$').firstMatch(text);
    if (m != null) {
      final before = text.substring(0, m.start);
      final beforeWords = before.split(' ').where((w) => w.isNotEmpty && !_stop.contains(w)).toList();
      locationTerms = m.group(1)!.split(' ').where((w) => w.isNotEmpty && !_stop.contains(w)).toList();
      text = beforeWords.join(' ');
    }

    final terms = text.split(' ').where((w) => w.isNotEmpty && !_stop.contains(w)).map(stem).toList();
    return ParsedQuery(
      raw: raw,
      terms: terms,
      locationTerms: locationTerms,
      favoritesOnly: fav,
      missingOnly: missing,
      lentOnly: lent,
      unassignedOnly: unassigned,
      isQuestion: isQuestion,
    );
  }
}

class PlaceMatch {
  const PlaceMatch({required this.place, required this.path, required this.kind, required this.score});
  final ItemPlace place;
  final List<String> path;

  /// "home" | "room" | spot kind
  final String kind;
  final double score;
}

class SearchResult {
  const SearchResult({
    required this.query,
    this.items = const [],
    this.places = const [],
    this.scope,
    this.suggestions = const [],
  });

  final ParsedQuery query;
  final List<ItemView> items;
  final List<PlaceMatch> places;

  /// The place the query was scoped to ("everything in the garage").
  final PlaceMatch? scope;

  /// Did-you-mean names when nothing matched.
  final List<String> suggestions;

  bool get isEmpty => items.isEmpty && places.isEmpty;
}

/// Ranks items by how well they match, across name, tags, category,
/// description, notes, serial number and storage path.
class SearchEngine {
  SearchEngine(this.catalog);
  final Catalog catalog;

  static double _termScore(String term, List<String> tokens) {
    var best = 0.0;
    for (final t in tokens) {
      if (t == term) return 1;
      if (term.length >= 3 && t.startsWith(term)) {
        best = best < 0.75 ? 0.75 : best;
      } else if (term.length >= 4 && t.length >= 4) {
        final d = levenshtein(term, t);
        if (d == 1 || (d == 2 && term.length >= 7)) best = best < 0.5 ? 0.5 : best;
      }
    }
    return best;
  }

  double scoreItem(ItemView v, List<String> terms) {
    if (terms.isEmpty) return 1;
    final fields = <(List<String>, double)>[
      (tokenize(v.name), 10),
      (v.tags.expand((t) => tokenize(t.name)).toList(), 6),
      (tokenize(v.category?.name ?? ''), 5),
      (tokenize(v.path.join(' ')), 4),
      (tokenize(v.item.description ?? ''), 3),
      (tokenize(v.item.notes ?? ''), 2),
    ];
    final serial = v.item.serialNumber?.toLowerCase();
    var total = 0.0;
    for (final term in terms) {
      if (serial != null && serial.isNotEmpty && serial == term) {
        total += 12;
        continue;
      }
      var best = 0.0;
      for (final (tokens, w) in fields) {
        final s = _termScore(term, tokens) * w;
        if (s > best) best = s;
      }
      if (best == 0) return 0; // every term must match somewhere
      total += best;
    }
    if (v.isFavorite) total += 0.5;
    total += (v.viewCount.clamp(0, 20)) / 40;
    return total;
  }

  List<PlaceMatch> matchPlaces(List<String> words) {
    if (words.isEmpty) return const [];
    final terms = words.map(stem).toList();
    final idx = catalog.locations;
    final candidates = <({ItemPlace place, List<String> path, String kind})>[
      for (final h in idx.homes) (place: ItemPlace(homeId: h.id), path: [h.name], kind: 'home'),
      ...idx.allPlaces(),
    ];
    final out = <PlaceMatch>[];
    for (final c in candidates) {
      final own = tokenize(c.path.last);
      final full = tokenize(c.path.join(' '));
      var score = 0.0;
      var allMatched = true;
      for (final t in terms) {
        final s = _termScore(t, own) * 2 + _termScore(t, full);
        if (s == 0) {
          allMatched = false;
          break;
        }
        score += s;
      }
      if (allMatched) out.add(PlaceMatch(place: c.place, path: c.path, kind: c.kind, score: score - c.path.length * 0.01));
    }
    out.sort((a, b) => b.score.compareTo(a.score));
    return out;
  }

  List<ItemView> itemsInPlace(ItemPlace p) {
    if (p.spotId != null) return catalog.itemsInSpot(p.spotId!, includeNested: true);
    if (p.roomId != null) return catalog.itemsInRoom(p.roomId!);
    if (p.homeId != null) return catalog.itemsInHome(p.homeId!);
    return const [];
  }

  SearchResult search(String input, {int limit = 100}) {
    final q = QueryParser.parse(input);
    if (q.isEmpty) return SearchResult(query: q);

    PlaceMatch? scope;
    var pool = catalog.active;
    if (q.locationTerms.isNotEmpty) {
      scope = matchPlaces(q.locationTerms).firstOrNull;
      if (scope != null) {
        pool = itemsInPlace(scope.place);
      } else {
        // No such place: treat the words as ordinary search terms instead.
        q.terms.addAll(q.locationTerms.map(stem));
      }
    }
    if (q.favoritesOnly) pool = pool.where((v) => v.isFavorite).toList();
    if (q.missingOnly) pool = pool.where((v) => v.isMissing).toList();
    if (q.lentOnly) pool = pool.where((v) => v.activeLoan != null).toList();
    if (q.unassignedOnly) pool = pool.where((v) => !v.isAssigned).toList();

    final scored = <(ItemView, double)>[];
    for (final v in pool) {
      final s = scoreItem(v, q.terms);
      if (s > 0) scored.add((v, s));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    final items = scored.take(limit).map((e) => e.$1).toList();

    final places = scope == null && q.terms.isNotEmpty ? matchPlaces(q.terms).take(6).toList() : const <PlaceMatch>[];

    var suggestions = const <String>[];
    if (items.isEmpty && places.isEmpty && q.terms.isNotEmpty) {
      final word = q.terms.join(' ');
      suggestions = catalog.active
          .map((v) => (v.name, similarity(word, v.name)))
          .where((e) => e.$2 >= 0.55)
          .sorted((a, b) => b.$2.compareTo(a.$2))
          .map((e) => e.$1)
          .toSet()
          .take(3)
          .toList();
    }
    return SearchResult(query: q, items: items, places: places, scope: scope, suggestions: suggestions);
  }
}

/// Answer produced by the Where Is It? assistant — built only from records.
class AssistantAnswer {
  const AssistantAnswer({required this.text, this.items = const [], this.scope, this.suggestions = const []});
  final String text;
  final List<ItemView> items;
  final PlaceMatch? scope;
  final List<String> suggestions;
}

abstract final class AssistantComposer {
  static AssistantAnswer answer(SearchEngine engine, String question) {
    final r = engine.search(question);
    final q = r.query;
    if (q.isEmpty) {
      return const AssistantAnswer(text: 'Ask me about something you own — for example “Where is my passport?”');
    }
    if (r.scope != null && q.terms.isEmpty) {
      final place = r.scope!.path.join(' → ');
      if (r.items.isEmpty) return AssistantAnswer(text: '$place is empty — nothing is stored there yet.', scope: r.scope);
      return AssistantAnswer(
        text: '$place has ${r.items.length} ${r.items.length == 1 ? 'item' : 'items'}.',
        items: r.items,
        scope: r.scope,
      );
    }
    if (r.items.isEmpty) {
      final what = q.raw.isEmpty ? 'that' : '“${q.raw}”';
      return AssistantAnswer(
        text: 'I couldn’t find anything matching $what in your inventory.',
        suggestions: r.suggestions,
      );
    }
    if (r.items.length == 1 || (q.isQuestion && _clearWinner(engine, r.items, q.terms))) {
      final v = r.items.first;
      final base = v.isAssigned ? 'Your ${v.name} is in ${v.pathText}.' : 'Your ${v.name} has no location saved yet.';
      final extra = <String>[
        if (v.isMissing) 'It is marked as missing — last known spot shown above.',
        if (v.activeLoan != null) 'It is currently lent to ${v.activeLoan!.borrowerName}.',
      ];
      return AssistantAnswer(text: [base, ...extra].join(' '), items: [v]);
    }
    final scopeText = r.scope == null ? '' : ' in ${r.scope!.path.join(' → ')}';
    return AssistantAnswer(text: 'I found ${r.items.length} matching items$scopeText:', items: r.items, scope: r.scope);
  }

  static bool _clearWinner(SearchEngine e, List<ItemView> items, List<String> terms) {
    if (items.length < 2) return true;
    final a = e.scoreItem(items[0], terms);
    final b = e.scoreItem(items[1], terms);
    return a >= b * 1.6;
  }
}
