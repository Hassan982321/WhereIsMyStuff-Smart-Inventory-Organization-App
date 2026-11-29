import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:where_is_my_stuff/app/app.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/database/database_provider.dart';
import 'package:where_is_my_stuff/core/services/notification_service.dart';
import 'package:where_is_my_stuff/core/services/preferences.dart';
import 'package:where_is_my_stuff/features/onboarding/presentation/pages/splash_page.dart';

import 'test_db.dart';

/// Notification service that never touches platform channels.
class FakeNotificationService extends NotificationService {
  int scheduled = 0;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> areEnabled() async => true;

  @override
  Future<void> schedule({required int id, required String title, required String body, required DateTime when}) async =>
      scheduled++;

  @override
  Future<void> showNow({required int id, required String title, required String body}) async {}

  @override
  Future<void> cancelAll() async {}
}

/// Pumps the real app (router, theme, all features) against an in-memory
/// database. Returns the database so tests can inspect what the UI wrote.
Future<AppDatabase> pumpWimsApp(
  WidgetTester tester, {
  Map<String, Object> prefs = const {},
  AppDatabase? db,
  Size size = const Size(400, 860),
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final database = db ?? newTestDb();
  addTearDown(database.close);

  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(p),
      databaseProvider.overrideWithValue(database),
      notificationServiceProvider.overrideWithValue(FakeNotificationService()),
      ...overrides,
    ],
    child: const WhereIsMyStuffApp(),
  ));
  await tester.pump(SplashPage.minDuration);
  await settle(tester);
  return database;
}

/// pumpAndSettle with a cap (shimmers/animated content never fully settle).
Future<void> settle(WidgetTester tester, [Duration max = const Duration(seconds: 3)]) async {
  final end = DateTime.now().add(max);
  do {
    await tester.pump(const Duration(milliseconds: 100));
  } while (tester.binding.hasScheduledFrame && DateTime.now().isBefore(end));
}

/// Unmounts the app and lets debounce timers / streams finish so the test
/// binding's "no pending timers" invariant holds.
Future<void> finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 5));
}

/// Signed-in-as-guest, onboarding done.
const guestPrefs = <String, Object>{'onboarding_done': true, 'guest_mode': true, 'guest_banner_dismissed': true};
