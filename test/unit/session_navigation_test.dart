import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/app/router/app_redirect.dart';
import 'package:where_is_my_stuff/app/router/routes.dart';
import 'package:where_is_my_stuff/app/startup/app_launch_controller.dart';
import 'package:where_is_my_stuff/core/auth/app_session.dart';

void main() {
  const ready = AppLaunchState(splashFinished: true, onboardingDone: true);
  const booting = AppLaunchState(splashFinished: false, onboardingDone: true);
  const out = AppSession.signedOut();
  const guest = AppSession.guest();
  const a = AppSession(status: SessionStatus.signedIn, userId: 'a', email: 'a@x.test');
  const b = AppSession(status: SessionStatus.signedIn, userId: 'b', email: 'b@x.test');

  test('login / email confirmation → Home (replaces the stack)', () {
    expect(sessionNavigationTarget(ready, out, a), Routes.home);
    expect(sessionNavigationTarget(ready, guest, a), Routes.home);
  });

  test('switching to another account → Home, so the old account\'s screens are gone', () {
    expect(sessionNavigationTarget(ready, a, b), Routes.home);
  });

  test('logout or expired session → Login', () {
    expect(sessionNavigationTarget(ready, a, out), Routes.login);
    expect(sessionNavigationTarget(ready, guest, out), Routes.login);
  });

  test('no navigation for profile edits, guest start or during start-up', () {
    expect(sessionNavigationTarget(ready, a, a.copyWith(displayName: 'New')), isNull);
    expect(sessionNavigationTarget(ready, out, guest), isNull);
    expect(sessionNavigationTarget(booting, out, a), isNull);
  });

  test('password-reset link → reset screen', () {
    expect(sessionNavigationTarget(ready, out, a.copyWith(passwordRecovery: true)), Routes.resetPassword);
  });
}
