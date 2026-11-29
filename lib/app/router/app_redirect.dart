import '../../core/auth/app_session.dart';
import '../startup/app_launch_controller.dart';
import 'routes.dart';

/// Pure redirect rules (unit tested). Returns a path or null to stay.
///
/// Note: when the session changes, GoRouter re-runs this only for the URL of
/// the screen *underneath* pushed screens (e.g. "/profile" while Login was
/// pushed on top), so it cannot move a user off a pushed Login screen.
/// [sessionNavigationTarget] handles session changes explicitly.
String? appRedirect(AppLaunchState launch, AppSession session, String location) {
  if (!launch.splashFinished) return location == Routes.splash ? null : Routes.splash;
  if (!launch.onboardingDone) return location == Routes.onboarding ? null : Routes.onboarding;

  final onAuth = Routes.authRoutes.contains(location);
  if (session.passwordRecovery) return location == Routes.resetPassword ? null : Routes.resetPassword;
  if (!session.hasAccess) return onAuth ? null : Routes.login;

  if (location == Routes.splash || location == Routes.onboarding) return Routes.home;

  // Signed-in users never stay on auth screens. This is also what moves a user
  // from "Check your inbox" into the app once the confirmation link signs them in.
  if (session.isSignedIn && onAuth && location != Routes.resetPassword) return Routes.home;

  // Guests may open login / sign-up (e.g. from Household or Profile) and go back.
  return null;
}

/// Where to go when the session changes, or null to stay. Navigating with
/// `go` replaces the whole stack, so after login nothing from before (the
/// pushed Login screen, a guest's or another user's Profile) stays behind,
/// and after logout Back cannot return to the previous user's screens.
String? sessionNavigationTarget(AppLaunchState launch, AppSession? previous, AppSession next) {
  if (!launch.splashFinished || !launch.onboardingDone) return null; // the redirect handles start-up
  if (next.passwordRecovery) return Routes.resetPassword;
  if (next.isSignedIn && (previous == null || !previous.isSignedIn || previous.userId != next.userId)) {
    return Routes.home; // logged in, email confirmed, or a different account
  }
  if (!next.hasAccess && (previous?.hasAccess ?? false)) return Routes.login; // logged out / session expired
  return null;
}
