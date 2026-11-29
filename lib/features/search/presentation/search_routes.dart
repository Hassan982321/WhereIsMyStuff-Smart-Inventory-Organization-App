import 'package:go_router/go_router.dart';

import '../../subscription/domain/subscription_models.dart';
import '../../subscription/presentation/premium_gate.dart';
import '../../../app/router/navigator_keys.dart';
import '../../../app/router/routes.dart';
import '../../insights/presentation/pages/insights_page.dart';
import '../../notifications/presentation/pages/notifications_page.dart';
import '../../recommendations/presentation/pages/recommendations_page.dart';
import 'pages/assistant_page.dart';
import 'pages/search_page.dart';

/// Discover routes: search, assistant, insights, smart tips, notifications.
final List<RouteBase> searchRoutes = [
  GoRoute(
    path: Routes.search,
    parentNavigatorKey: rootNavigatorKey,
    builder: (_, s) => SearchPage(initialQuery: s.uri.queryParameters['q'] ?? ''),
  ),
  GoRoute(path: Routes.assistant, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const AssistantPage()),
  GoRoute(path: Routes.insights, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const PremiumGuard(feature: PremiumFeature.insights, child: InsightsPage())),
  GoRoute(path: Routes.recommendations, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const RecommendationsPage()),
  GoRoute(path: Routes.notifications, parentNavigatorKey: rootNavigatorKey, builder: (_, _) => const NotificationsPage()),
];
