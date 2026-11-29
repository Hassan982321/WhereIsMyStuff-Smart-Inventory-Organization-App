import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/navigator_keys.dart';
import '../../../app/router/routes.dart';
import '../../history/presentation/pages/item_history_page.dart';
import '../../locations/domain/location_index.dart';
import 'pages/collection_pages.dart';
import 'pages/item_details_page.dart';
import 'pages/item_edit_page.dart';

/// Full-screen item routes (pushed above the bottom-nav shell).
final List<RouteBase> itemsRoutes = [
  GoRoute(
    path: Routes.newItem,
    parentNavigatorKey: rootNavigatorKey,
    pageBuilder: (_, state) {
      final q = state.uri.queryParameters;
      String? v(String k) => (q[k]?.isEmpty ?? true) ? null : q[k];
      final place = v('home') != null || v('room') != null || v('spot') != null
          ? ItemPlace(homeId: v('home'), roomId: v('room'), spotId: v('spot'))
          : null;
      return MaterialPage<void>(
        key: state.pageKey,
        fullscreenDialog: true,
        child: ItemEditPage(initialPlace: place, initialName: v('name'), initialCategoryId: v('category')),
      );
    },
  ),
  GoRoute(
    path: '/item/:id',
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, state) => ItemDetailsPage(itemId: state.pathParameters['id']!),
    routes: [
      GoRoute(
        path: 'edit',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (_, state) => MaterialPage<void>(
          key: state.pageKey,
          fullscreenDialog: true,
          child: ItemEditPage(itemId: state.pathParameters['id']),
        ),
      ),
      GoRoute(
        path: 'history',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, state) => ItemHistoryPage(itemId: state.pathParameters['id']!),
      ),
    ],
  ),
  GoRoute(path: Routes.favorites, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const FavoritesPage()),
  GoRoute(path: Routes.archive, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const ArchivePage()),
  GoRoute(path: Routes.trash, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const RecentlyDeletedPage()),
  GoRoute(path: Routes.missing, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const MissingItemsPage()),
];
