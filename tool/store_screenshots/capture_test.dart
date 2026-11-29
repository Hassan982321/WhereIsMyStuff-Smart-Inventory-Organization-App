// ignore_for_file: invalid_use_of_visible_for_testing_member
// Captures REAL app screens for store / marketing graphics.
//
//   flutter test tool/store_screenshots/capture_test.dart --dart-define-from-file=.env
//   (the defines only switch on the account screens; nothing connects to Supabase)
//
// Renders the actual app (router, theme, widgets) with real fonts at
// 1080 × 2340 px (360 × 780 dp @3x) and writes PNGs to build/store_screenshots/.
// Data is the demo inventory from seed_demo.dart. Screens that normally read
// from the server (household members, cloud backup counts, Premium status)
// receive demo values through the same providers the app uses; the UI itself
// is unmodified. Not part of the app or the test suite.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:where_is_my_stuff/app/app.dart';
import 'package:where_is_my_stuff/app/router/app_router.dart';
import 'package:where_is_my_stuff/app/router/routes.dart';
import 'package:where_is_my_stuff/app/startup/deep_links.dart';
import 'package:where_is_my_stuff/core/auth/app_session.dart';
import 'package:where_is_my_stuff/core/auth/session_controller.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/database/database_provider.dart';
import 'package:where_is_my_stuff/core/services/notification_service.dart';
import 'package:where_is_my_stuff/core/services/preferences.dart';
import 'package:where_is_my_stuff/core/sync/sync_engine.dart' show SyncReport;
import 'package:where_is_my_stuff/core/sync/sync_service.dart';
import 'package:where_is_my_stuff/features/household/data/household_repository.dart';
import 'package:where_is_my_stuff/features/household/domain/household_models.dart';
import 'package:where_is_my_stuff/features/locations/presentation/widgets/location_editors.dart';
import 'package:where_is_my_stuff/features/onboarding/presentation/pages/splash_page.dart';
import 'package:where_is_my_stuff/features/profile/presentation/widgets/cloud_backup_sheet.dart';
import 'package:where_is_my_stuff/features/subscription/data/subscription_repository.dart';
import 'package:where_is_my_stuff/features/subscription/domain/subscription_models.dart';

import '../../test/helpers/app_harness.dart' show FakeNotificationService, finish, settle;
import '../../test/helpers/test_db.dart';
import 'seed_demo.dart';

const demoUser = '7b1f3c2a-1111-4c55-9aa1-5d0e6f7a8b90';
const size = Size(360, 780);
const dpr = 3.0;
final outDir = Directory('build/store_screenshots');

class _DemoSession extends SessionController {
  @override
  AppSession build() => const AppSession(
        status: SessionStatus.signedIn,
        userId: demoUser,
        email: 'ayesha@example.com',
        displayName: 'Ayesha Khan',
      );
}

class _DemoSync extends SyncController {
  @override
  SyncState build() => SyncState(phase: SyncPhase.idle, lastSyncAt: DateTime.now().subtract(const Duration(minutes: 1)));

  @override
  Future<SyncReport?> syncNow({bool manual = false}) async => null;

  @override
  Future<CloudSummary?> cloudSummary() async => const CloudSummary(
      {'homes': 1, 'rooms': 5, 'locations': 8, 'items': 15, 'photos': 0, 'documents': 2, 'reminders': 1});
}

class _DemoPremium extends SubscriptionController {
  @override
  Future<SubscriptionStatus> build() async => SubscriptionStatus(
        isPremium: true,
        startedAt: DateTime.now().subtract(const Duration(days: 5)),
        expiresAt: DateTime.now().add(const Duration(days: 25)),
        checkedAt: DateTime.now(),
      );

  @override
  Future<void> refresh() async {}
}

class _DemoFree extends SubscriptionController {
  @override
  Future<SubscriptionStatus> build() async => SubscriptionStatus.free;

  @override
  Future<void> refresh() async {}
}

final _household = HouseholdState(
  household: const HouseholdSummary(id: 'h1', name: 'The Khan Family', role: HouseholdRole.owner),
  members: [
    HouseholdMember(userId: demoUser, displayName: 'Ayesha Khan', email: 'ayesha@example.com', role: HouseholdRole.owner, joinedAt: DateTime(2026, 9, 2)),
    HouseholdMember(userId: 'u2', displayName: 'Bilal Khan', email: 'bilal@example.com', role: HouseholdRole.admin, joinedAt: DateTime(2026, 9, 3)),
    HouseholdMember(userId: 'u3', displayName: 'Sara Khan', email: 'sara@example.com', role: HouseholdRole.member, joinedAt: DateTime(2026, 10, 1)),
    HouseholdMember(userId: 'u4', displayName: 'Dadi Jaan', email: 'dadi@example.com', role: HouseholdRole.viewer, joinedAt: DateTime(2026, 10, 12)),
  ],
  sentInvitations: [
    SentInvitation(
      id: 'i1',
      email: 'omar@example.com',
      role: HouseholdRole.member,
      status: InvitationStatus.pending,
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      expiresAt: DateTime.now().add(const Duration(days: 13)),
      lastSentAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
  ],
);

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = File(f).readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    }
    await loader.load();
  }

  await load('Inter', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/Inter-$w.ttf']);
  final sdk = Platform.environment['FLUTTER_ROOT']!;
  final fonts = '$sdk/bin/cache/artifacts/material_fonts';
  await load('MaterialIcons', ['$fonts/materialicons-regular.otf']);
  await load('Roboto', ['$fonts/roboto-regular.ttf', '$fonts/roboto-medium.ttf', '$fonts/roboto-bold.ttf']);
}

late Map<String, String> ids;

Future<AppDatabase> _pump(WidgetTester tester, {bool premium = false}) async {
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  tester.view.padding = const FakeViewPadding(top: 24 * dpr, bottom: 16 * dpr);
  tester.view.viewPadding = const FakeViewPadding(top: 24 * dpr, bottom: 16 * dpr);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'onboarding_done': true,
    'guest_banner_dismissed': true,
    '${PrefKeys.lastSyncAt}_wims_$demoUser': DateTime.now().toIso8601String(),
  });
  final prefs = await SharedPreferences.getInstance();
  final db = newTestDb();
  addTearDown(db.close);
  await tester.runAsync(() async => ids = await seedDemo(db, demoUser));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      databaseProvider.overrideWithValue(db),
      notificationServiceProvider.overrideWithValue(FakeNotificationService()),
      sessionProvider.overrideWith(_DemoSession.new),
      syncProvider.overrideWith(_DemoSync.new),
      subscriptionProvider.overrideWith(premium ? _DemoPremium.new : _DemoFree.new),
      householdProvider.overrideWith((ref) async => _household),
      pendingChangesProvider.overrideWith((ref) => Stream.value(0)),
      isAppAdminProvider.overrideWith((ref) async => false),
      deepLinkProvider.overrideWith((ref) => DeepLinkCoordinator(ref)), // no platform deep links in tests
    ],
    child: const WhereIsMyStuffApp(),
  ));
  await tester.pump(SplashPage.minDuration);
  await settle(tester, const Duration(seconds: 4));
  return db;
}

GoRouter _router(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false).read(routerProvider);

Future<void> _shot(WidgetTester tester, String name) async {
  await settle(tester, const Duration(seconds: 3));
  await tester.pump(const Duration(seconds: 2)); // let shimmers/animations finish
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & (size * dpr)); // layer is in physical px
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    outDir.createSync(recursive: true);
    File('${outDir.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('01 home dashboard', (tester) async {
    await _pump(tester);
    await _shot(tester, '01_home');
    await finish(tester);
  });

  testWidgets('02 rooms', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Locations').last);
    await _shot(tester, '02_locations');
    showRoomEditor(tester.element(find.byType(Scaffold).last), homeId: ids['home']);
    await settle(tester);
    await tester.enterText(find.descendant(of: find.byType(BottomSheet), matching: find.byType(EditableText)).first, 'Store room');
    FocusManager.instance.primaryFocus?.unfocus();
    await _shot(tester, '02_new_room_sheet');
    await finish(tester);
  });

  testWidgets('03 containers and items', (tester) async {
    await _pump(tester);
    _router(tester).push(Routes.spotDetail(ids['wardrobe']!));
    await _shot(tester, '03_wardrobe');
    _router(tester).go(Routes.items);
    await _shot(tester, '03_items');
    _router(tester).push(Routes.item(ids['passport']!));
    await _shot(tester, '03_item_passport');
    await finish(tester);
  });

  testWidgets('04 QR code', (tester) async {
    await _pump(tester);
    _router(tester).push(Routes.qrCode('location', ids['boxA']!));
    await _shot(tester, '04_qr_box');
    await finish(tester);
  });

  testWidgets('05 household', (tester) async {
    await _pump(tester, premium: true); // family sharing is a Premium feature
    _router(tester).push(Routes.household);
    await _shot(tester, '05_household');
    await finish(tester);
  });

  testWidgets('06 cloud sync', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Profile').last);
    await _shot(tester, '06_profile');
    showCloudBackupSheet(tester.element(find.byType(Scaffold).last));
    await _shot(tester, '06_cloud_backup');
    await finish(tester);
  });
}
