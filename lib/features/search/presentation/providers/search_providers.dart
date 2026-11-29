import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/router/routes.dart';
import '../../../items/data/catalog_provider.dart';
import '../../../locations/domain/location_index.dart';
import '../../domain/search_engine.dart';

/// Search engine over the current catalog snapshot.
final searchEngineProvider = Provider<SearchEngine>((ref) => SearchEngine(ref.watch(catalogValueProvider)));

/// Detail route for a place (home, room or container).
String placeRoute(ItemPlace p) {
  if (p.spotId != null) return Routes.spotDetail(p.spotId!);
  if (p.roomId != null) return Routes.roomDetail(p.roomId!);
  return Routes.homeDetail(p.homeId!);
}
