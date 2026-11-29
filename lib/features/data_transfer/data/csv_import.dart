import 'package:collection/collection.dart';
import 'package:csv/csv.dart';

import '../../../core/database/system_categories.dart';
import '../../../core/utils/text_match.dart';
import '../../items/data/item_repository.dart';
import '../../items/domain/catalog.dart';
import '../../items/domain/item_draft.dart';
import '../../locations/data/location_repository.dart';
import '../../locations/domain/location_index.dart';

const importColumns = ['name', 'category', 'location', 'quantity', 'notes', 'tags'];

/// Template CSV offered to users.
String importTemplateCsv() => Csv(lineDelimiter: '\n').encode([
      importColumns,
      ['Passport', 'Documents', 'Bedroom > Wardrobe > Top drawer', '1', 'Renew in 2028', 'travel;important'],
      ['Phone charger', 'Electronics', 'Living room > TV cabinet', '2', '', 'cables'],
    ]);

class ImportRow {
  ImportRow({
    required this.line,
    required this.name,
    this.category,
    this.location = const [],
    this.quantity = 1,
    this.notes,
    this.tags = const [],
    this.errors = const [],
  });

  final int line;
  final String name;
  final String? category;

  /// Location segments, e.g. ["Bedroom", "Wardrobe"].
  final List<String> location;
  final int quantity;
  final String? notes;
  final List<String> tags;
  final List<String> errors;

  bool get isValid => errors.isEmpty;
}

List<String> splitLocation(String raw) =>
    raw.split(RegExp(r'\s*(?:>|→|/|\\)\s*')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

/// Parses CSV text with a header row (column order doesn't matter; only
/// "name" is required). Throws FormatException when there is no name column.
List<ImportRow> parseImportCsv(String text) {
  final rows = Csv(skipEmptyLines: true).decode(text.replaceFirst('﻿', ''));
  if (rows.isEmpty) return const [];
  final header = rows.first.map((h) => '$h'.trim().toLowerCase()).toList();
  final col = {for (final c in importColumns) c: header.indexOf(c)};
  if (col['name']! < 0) throw const FormatException('The CSV must have a "name" column.');
  String? cell(List<dynamic> r, String c) {
    final i = col[c]!;
    if (i < 0 || i >= r.length) return null;
    final v = '${r[i]}'.trim();
    return v.isEmpty ? null : v;
  }

  final out = <ImportRow>[];
  for (var i = 1; i < rows.length; i++) {
    final r = rows[i];
    if (r.every((v) => '$v'.trim().isEmpty)) continue;
    final errors = <String>[];
    final name = cell(r, 'name') ?? '';
    if (name.isEmpty) errors.add('Name is missing');
    if (name.length > 80) errors.add('Name is longer than 80 characters');
    var qty = 1;
    final q = cell(r, 'quantity');
    if (q != null) {
      final parsed = int.tryParse(q);
      if (parsed == null || parsed < 1) {
        errors.add('Quantity must be a whole number ≥ 1');
      } else {
        qty = parsed;
      }
    }
    out.add(ImportRow(
      line: i + 1,
      name: name,
      category: cell(r, 'category'),
      location: splitLocation(cell(r, 'location') ?? ''),
      quantity: qty,
      notes: cell(r, 'notes'),
      tags: (cell(r, 'tags') ?? '').split(RegExp('[;,]')).map((t) => t.trim()).where((t) => t.isNotEmpty).toList(),
      errors: errors,
    ));
  }
  return out;
}

String? matchCategoryId(Catalog catalog, String? name) {
  if (name == null) return SystemCategories.other.id;
  final n = normalizeText(name);
  return catalog.categories.firstWhereOrNull((c) => normalizeText(c.name) == n)?.id ?? SystemCategories.other.id;
}

/// Finds an existing place whose path ends with [segments] (case-insensitive).
ItemPlace? matchPlace(LocationIndex idx, List<String> segments) {
  if (segments.isEmpty) return null;
  final want = segments.map(normalizeText).toList();
  for (final p in idx.allPlaces()) {
    final full = idx.pathFor(p.place, withHome: true).map(normalizeText).toList();
    if (full.length < want.length) continue;
    final tail = full.sublist(full.length - want.length);
    if (const ListEquality<String>().equals(tail, want)) return p.place;
  }
  return null;
}

class ImportResult {
  const ImportResult({required this.imported, required this.skipped, required this.createdLocations});
  final int imported;
  final int skipped;
  final int createdLocations;
}

/// Imports valid rows. When [createMissing] is true, unknown locations are
/// created (first segment = room in the default home, the rest = nested
/// containers); otherwise those items are imported without a location.
Future<ImportResult> runImport(
  List<ImportRow> rows, {
  required Catalog catalog,
  required ItemRepository items,
  required LocationRepository locations,
  required bool createMissing,
  required Future<LocationIndex> Function() reloadIndex,
}) async {
  var imported = 0, skipped = 0, created = 0;
  var idx = catalog.locations;
  final cache = <String, ItemPlace>{};
  for (final r in rows) {
    if (!r.isValid) {
      skipped++;
      continue;
    }
    var place = const ItemPlace.none();
    if (r.location.isNotEmpty) {
      final key = r.location.map(normalizeText).join('>');
      final found = cache[key] ?? matchPlace(idx, r.location);
      if (found != null) {
        place = found;
      } else if (createMissing) {
        final homeId = await locations.ensureDefaultHome();
        idx = await reloadIndex();
        final roomName = r.location.first;
        var roomId = idx.roomsOf(homeId).firstWhereOrNull((x) => normalizeText(x.name) == normalizeText(roomName))?.id;
        if (roomId == null) {
          roomId = await locations.createRoom(homeId: homeId, name: roomName);
          created++;
        }
        idx = await reloadIndex();
        String? parent;
        for (final seg in r.location.skip(1)) {
          final existing = idx.childrenOf(roomId: roomId, parentId: parent).firstWhereOrNull((s) => normalizeText(s.name) == normalizeText(seg));
          if (existing != null) {
            parent = existing.id;
          } else {
            parent = await locations.createSpot(roomId: roomId, parentId: parent, name: seg);
            created++;
            idx = await reloadIndex();
          }
        }
        place = ItemPlace(homeId: homeId, roomId: roomId, spotId: parent);
      }
      if (place.isAssigned) cache[key] = place;
    }
    await items.save(ItemDraft(
      name: r.name,
      categoryId: matchCategoryId(catalog, r.category),
      quantity: r.quantity,
      notes: r.notes,
      tags: r.tags,
      place: place,
    ));
    imported++;
  }
  return ImportResult(imported: imported, skipped: skipped, createdLocations: created);
}
