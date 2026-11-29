import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/app_session.dart';
import '../../core/auth/session_controller.dart';
import '../../features/dashboard/presentation/pages/dashboard_page.dart';
import '../../features/items/presentation/items_routes.dart';
import '../../features/items/presentation/pages/items_page.dart';
import '../../features/locations/presentation/locations_routes.dart';
import '../../features/locations/presentation/pages/locations_page.dart';
import '../../features/onboarding/presentation/pages/onboarding_page.dart';
import '../../features/onboarding/presentation/pages/splash_page.dart';
import '../../features/organizer/presentation/organizer_routes.dart';
import '../../features/profile/presentation/account_routes.dart';
import '../../features/profile/presentation/pages/profile_page.dart';
import '../../features/search/presentation/search_routes.dart';
import '../startup/app_launch_controller.dart';
import 'app_redirect.dart';
import 'app_shell.dart';
import 'navigator_keys.dart';
import 'routes.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<(AppLaunchState, AppSession)>((ref.read(appLaunchProvider), ref.read(sessionProvider)));
  ref.listen(appLaunchProvider, (_, next) => refresh.value = (next, refresh.value.$2));

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: Routes.splash,
    debugLogDiagnostics: kDebugMode,
    refreshListenable: refresh,
    redirect: (context, state) => appRedirect(refresh.value.$1, refresh.value.$2, state.matchedLocation),
    routes: [
      // Deep links such as whereismystuff://login-callback land on "/".
      GoRoute(path: '/', redirect: (_, _) => Routes.home),
      GoRoute(path: Routes.splash, builder: (_, _) => const SplashPage()),
      GoRoute(path: Routes.onboarding, pageBuilder: (_, s) => fadePage(s, const OnboardingPage())),
      StatefulShellRoute.indexedStack(
        pageBuilder: (_, s, shell) => fadePage(s, AppShell(navigationShell: shell)),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.home, builder: (_, _) => const DashboardPage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.items, builder: (_, _) => const ItemsPage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.locations, builder: (_, _) => const LocationsPage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: Routes.profile, builder: (_, _) => const ProfilePage())],
          ),
        ],
      ),
      ...accountRoutes,
      ...itemsRoutes,
      ...locationsRoutes,
      ...searchRoutes,
      ...organizerRoutes,
    ],
  );
  // Session changes (login, email confirmed, logout, expiry, other account)
  // navigate explicitly and replace the whole stack. See sessionNavigationTarget.
  ref.listen(sessionProvider, (previous, next) {
    refresh.value = (refresh.value.$1, next);
    final target = sessionNavigationTarget(refresh.value.$1, previous, next);
    if (target != null) router.go(target);
  });

  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

/// Cross-fade page used for top-level transitions.
CustomTransitionPage<void> fadePage(GoRouterState state, Widget child) => CustomTransitionPage<void>(
  key: state.pageKey,
  child: child,
  transitionDuration: const Duration(milliseconds: 380),
  transitionsBuilder: (context, a, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: a, curve: Curves.easeOutCubic),
    child: child,
  ),
);

/// Full-screen dialog-style page (scanner, editors).
MaterialPage<void> dialogPage(GoRouterState state, Widget child) =>
    MaterialPage<void>(key: state.pageKey, fullscreenDialog: true, child: child);
