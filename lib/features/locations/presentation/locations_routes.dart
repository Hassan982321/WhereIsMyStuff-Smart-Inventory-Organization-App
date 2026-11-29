import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../subscription/domain/subscription_models.dart';
import '../../subscription/presentation/premium_gate.dart';
import '../../../app/router/navigator_keys.dart';
import '../../boxes/presentation/pages/box_organizer_page.dart';
import '../../moving/presentation/pages/moving_page.dart';
import '../../qr/presentation/pages/qr_code_page.dart';
import '../../qr/presentation/pages/qr_labels_page.dart';
import '../../qr/presentation/pages/qr_resolve_page.dart';
import '../../qr/presentation/pages/scan_page.dart';
import 'pages/place_detail_page.dart';

/// Locations, QR, box organizer and moving-mode routes (above the shell).
final List<RouteBase> locationsRoutes = [
  GoRoute(
    path: '/place/home/:id',
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => HomeDetailPage(homeId: s.pathParameters['id']!),
  ),
  GoRoute(
    path: '/place/room/:id',
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => RoomDetailPage(roomId: s.pathParameters['id']!),
  ),
  GoRoute(
    path: '/place/spot/:id',
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => SpotDetailPage(spotId: s.pathParameters['id']!),
  ),
  GoRoute(path: '/boxes', parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const BoxOrganizerPage()),
  GoRoute(path: '/moving', parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const PremiumGuard(feature: PremiumFeature.movingMode, child: MovingPage())),
  GoRoute(
    path: '/scan',
    parentNavigatorKey: rootNavigatorKey,
    pageBuilder: (_, s) => MaterialPage<void>(key: s.pageKey, fullscreenDialog: true, child: const ScanPage()),
  ),
  GoRoute(
    path: '/qr/:type/:id',
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => QrCodePage(type: s.pathParameters['type']!, id: s.pathParameters['id']!),
  ),
  GoRoute(
    path: '/qr-labels',
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) {
      final select = s.uri.queryParameters['select'];
      return PremiumGuard(
        feature: PremiumFeature.labelSheets,
        child: QrLabelsPage(
          preselect: select == null || select.isEmpty ? const [] : select.split(','),
          filter: s.uri.queryParameters['filter'] ?? 'all',
        ),
      );
    },
  ),
  GoRoute(
    path: '/q/:token',
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => QrResolvePage(token: s.pathParameters['token']!),
  ),
];
