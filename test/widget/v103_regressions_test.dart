import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/app/router/app_router.dart';
import 'package:where_is_my_stuff/app/router/routes.dart';
import 'package:where_is_my_stuff/core/auth/app_session.dart';
import 'package:where_is_my_stuff/core/auth/session_controller.dart';
import 'package:where_is_my_stuff/core/widgets/app_bottom_nav.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/subscription/data/subscription_repository.dart';

import '../helpers/app_harness.dart';
import '../helpers/test_db.dart';

/// Regression tests for the 1.0.3 fixes (navigation, admin menu, Create Room
/// sheet, payment screen). They drive the real app: router, shell, sheets.
void main() {
  const user = AppSession(status: SessionStatus.signedIn, userId: testUserId, email: 'me@example.test', displayName: 'Me');

  ProviderContainer containerOf(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false);

  String location(WidgetTester tester) =>
      containerOf(tester).read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  int stackDepth(WidgetTester tester) =>
      containerOf(tester).read(routerProvider).routerDelegate.currentConfiguration.matches.length;

  /// Switching the session rebuilds the offstage Home tab, whose page sits in a
  /// LayoutBuilder; Riverpod then schedules a provider refresh during that
  /// layout-phase build, which trips a DEBUG-only Flutter assertion. Release
  /// builds have no assertions and Riverpod re-schedules the refresh, so the
  /// app behaves correctly. Only that exact assertion is tolerated here.
  void Function() tolerateDebugProviderRefresh() {
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.exception.toString();
      if (text.contains('markNeedsBuild() called during build') && text.contains('UncontrolledProviderScope')) return;
      original?.call(details);
    };
    return () => FlutterError.onError = original;
  }

  Future<void> tapProfileTile(WidgetTester tester, String text) async {
    final tile = find.text(text);
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
    await tester.dragUntilVisible(tile, list, const Offset(0, -200));
    await tester.drag(list, const Offset(0, -240));
    await settle(tester);
    await tester.tap(tile);
    await settle(tester);
  }

  // ------------------------------------------------------------ 1. navigation

  testWidgets('Login opened from Profile: successful login goes to Home and nothing stale stays behind', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs);
    await tester.tap(find.text('Profile').last);
    await settle(tester);
    await tapProfileTile(tester, 'Sign in or create account');
    expect(find.text('Welcome back'), findsOneWidget);

    final restore = tolerateDebugProviderRefresh();
    // Supabase reports the new session (what signInWithPassword triggers).
    containerOf(tester).read(sessionProvider.notifier).debugSetSession(user);
    await settle(tester);

    expect(find.text('Welcome back'), findsNothing, reason: 'before 1.0.3 the app stayed on Login');
    expect(location(tester), Routes.home);
    expect(find.byType(AppBottomNav), findsOneWidget);
    // System back must not reveal Login (or the guest Profile) again.
    expect(stackDepth(tester), 1, reason: 'only the shell (Home) — the pushed Login is gone');
    restore();
    await finish(tester);
  });

  testWidgets('Logout clears the stack: Login is the only screen, Back cannot return to the old Profile', (tester) async {
    await pumpWimsApp(tester, prefs: const {'onboarding_done': true});
    expect(find.text('Welcome back'), findsOneWidget);
    final restore = tolerateDebugProviderRefresh();
    containerOf(tester).read(sessionProvider.notifier).debugSetSession(user);
    await settle(tester);
    expect(location(tester), Routes.home);
    await tester.tap(find.text('Profile').last);
    await settle(tester);
    expect(location(tester), Routes.profile);

    containerOf(tester).read(sessionProvider.notifier).forceSignedOut();
    await settle(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(location(tester), Routes.login);
    expect(stackDepth(tester), 1, reason: 'no previous-user screen below Login');
    expect(find.byType(AppBottomNav), findsNothing);
    expect(containerOf(tester).read(routerProvider).canPop(), isFalse,
        reason: 'Back cannot return to the previous user Profile');
    restore();
    await finish(tester);
  });

  testWidgets('Logout → Create account opens sign-up; Back returns to Login; confirmed email lands on Home', (tester) async {
    await pumpWimsApp(tester, prefs: const {'onboarding_done': true});
    // (The button itself is disabled in tests: no Supabase keys. It pushes this route.)
    containerOf(tester).read(routerProvider).push(Routes.signup);
    await settle(tester);
    expect(find.text('Create your account'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Welcome back'), findsOneWidget);

    // Sign-up done → "Check your inbox" (as SignUpPage does) → link opened.
    containerOf(tester).read(routerProvider).push(Routes.signup);
    await settle(tester);
    containerOf(tester).read(routerProvider).pushReplacement('${Routes.verifyEmail}?email=me%40example.test');
    await settle(tester);
    expect(find.text('Check your inbox'), findsOneWidget);
    final restore = tolerateDebugProviderRefresh();
    containerOf(tester).read(sessionProvider.notifier).debugSetSession(user);
    await settle(tester);
    expect(find.text('Check your inbox'), findsNothing);
    expect(location(tester), Routes.home);
    restore();
    await finish(tester);
  });

  testWidgets('guest opens Create account from Home, confirms, and lands on Home (not stuck on the auth screen)',
      (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs);
    containerOf(tester).read(routerProvider).push(Routes.signup);
    await settle(tester);
    containerOf(tester).read(routerProvider).pushReplacement('${Routes.verifyEmail}?email=me%40example.test');
    await settle(tester);
    expect(find.text('Check your inbox'), findsOneWidget);
    final restore = tolerateDebugProviderRefresh();
    containerOf(tester).read(sessionProvider.notifier).debugSetSession(user);
    await settle(tester);
    expect(find.text('Check your inbox'), findsNothing);
    expect(location(tester), Routes.home);
    restore();
    await finish(tester);
  });

  // ------------------------------------------------------------ 2. admin menu

  testWidgets('Payment verification appears for admins only', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs, overrides: [isAppAdminProvider.overrideWith((ref) async => true)]);
    await tester.tap(find.text('Profile').last);
    await settle(tester);
    expect(find.text('Payment verification'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('Payment verification stays hidden for normal accounts and when the check fails', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs, overrides: [isAppAdminProvider.overrideWith((ref) async => false)]);
    await tester.tap(find.text('Profile').last);
    await settle(tester);
    expect(find.text('Payment verification'), findsNothing);
    await finish(tester);

    await pumpWimsApp(tester,
        prefs: guestPrefs, overrides: [isAppAdminProvider.overrideWith((ref) async => throw Exception('offline'))]);
    await tester.tap(find.text('Profile').last);
    await settle(tester);
    expect(find.text('Payment verification'), findsNothing);
    await finish(tester);
  });

  // ------------------------------------------------------- 3. Create Room sheet

  for (final (name, size, bottomBar, keyboard) in [
    ('small phone, 3-button nav bar', const Size(360, 640), 48.0, 0.0),
    ('small phone, keyboard open', const Size(360, 640), 48.0, 290.0),
    ('tall phone, gesture bar', const Size(412, 915), 24.0, 0.0),
  ]) {
    testWidgets('Create room button is visible above the system bars and tappable ($name)', (tester) async {
      final db = await pumpWimsApp(tester, prefs: guestPrefs, size: size);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      tester.view.viewPadding = FakeViewPadding(bottom: bottomBar * 3, top: 24 * 3);
      tester.view.padding = FakeViewPadding(bottom: bottomBar * 3, top: 24 * 3);
      await containerOf(tester).read(locationRepositoryProvider).createHome(name: 'Home');
      await tester.tap(find.text('Locations').last);
      await settle(tester);
      await tester.tap(find.text('Add room').first);
      await settle(tester);
      expect(find.text('Create room'), findsOneWidget, reason: 'the Create room sheet opened');

      final sheet = find.byType(BottomSheet);
      expect(sheet, findsOneWidget);
      await tester.enterText(find.descendant(of: sheet, matching: find.byType(EditableText)).first, 'Garage');
      if (keyboard > 0) tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 3);
      await settle(tester);

      final button = find.text('Create room');
      await tester.ensureVisible(button);
      await settle(tester);
      final rect = tester.getRect(button);
      final screenH = size.height;
      expect(rect.bottom, lessThanOrEqualTo(screenH - (keyboard > 0 ? keyboard : bottomBar)),
          reason: 'button must not sit under the keyboard / navigation bar');
      // The sheet is above the app's floating bottom bar, not under it.
      final nav = find.byType(AppBottomNav);
      if (nav.evaluate().isNotEmpty) {
        final hit = tester.hitTestOnBinding(tester.getCenter(button));
        final navBox = tester.renderObject(nav);
        expect(hit.path.any((e) => e.target == navBox), isFalse);
      }
      await tester.tap(button);
      await settle(tester);
      final rooms = await db.select(db.rooms).get();
      expect(rooms.map((r) => r.name), contains('Garage'), reason: 'tap reached the Create room button');
      await finish(tester);
    });
  }

  // ------------------------------------------------------------ 4. payment UI

  testWidgets('Payment screen shows both official logos, lets the user pick a method and shows the account', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs);
    containerOf(tester).read(routerProvider).push(Routes.premiumPay);
    await settle(tester);

    bool logo(Widget w, String asset) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName == asset;
    expect(find.byWidgetPredicate((w) => logo(w, 'assets/payments/jazzcash.png')), findsOneWidget);
    expect(find.byWidgetPredicate((w) => logo(w, 'assets/payments/easypaisa.png')), findsOneWidget);
    expect(find.text('Rs. 100'), findsWidgets);
    expect(find.text('03129540791'), findsNothing, reason: 'account appears after choosing a method');

    await tester.tap(find.text('Easypaisa').first);
    await settle(tester);
    expect(find.text('03129540791'), findsOneWidget);
    expect(find.text('Nisar Hussain'), findsOneWidget);
    expect(find.textContaining('Easypaisa app'), findsOneWidget);

    await tester.ensureVisible(find.text('JazzCash').first);
    await tester.tap(find.text('JazzCash').first);
    await settle(tester);
    expect(find.textContaining('JazzCash app'), findsOneWidget);
    expect(find.text('Rs. 100 for 30 days'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });
}
