import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/locations/data/location_repository.dart';
import 'package:where_is_my_stuff/features/locations/domain/location_index.dart';

import 'package:where_is_my_stuff/core/widgets/app_search_bar.dart';

import '../helpers/app_harness.dart';
import '../helpers/test_db.dart';

void main() {
  testWidgets('first launch: onboarding → login → continue as guest → dashboard', (tester) async {
    await pumpWimsApp(tester);
    expect(find.text('Remember where everything belongs.'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await settle(tester);
    // No Supabase configured in tests: guest mode is offered.
    final guest = find.text('Continue without account');
    expect(guest, findsOneWidget);
    await tester.ensureVisible(guest);
    await tester.tap(guest);
    await settle(tester);

    expect(find.byTooltip('Notifications'), findsOneWidget); // dashboard header
    await finish(tester);
  });

  testWidgets('bottom navigation reaches every tab and the scanner', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs);
    await tester.tap(find.text('My Items').last);
    await settle(tester);
    expect(find.byTooltip('Add item'), findsOneWidget);

    await tester.tap(find.text('Locations').last);
    await settle(tester);
    expect(find.byTooltip('Add location'), findsOneWidget);

    await tester.tap(find.text('Profile').last);
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Appearance'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Appearance'), findsWidgets);

    await tester.tap(find.text('Home').last);
    await settle(tester);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('add an item through the form and see it in My Items', (tester) async {
    final db = await pumpWimsApp(tester, prefs: guestPrefs);
    await tester.tap(find.text('My Items').last);
    await settle(tester);
    await tester.tap(find.byTooltip('Add item'));
    await settle(tester);

    await tester.enterText(find.widgetWithText(TextFormField, 'e.g. Passport'), 'Camping lantern');
    await tester.tap(find.text('Save item'));
    await settle(tester);
    // No location chosen → the app asks; save as unassigned.
    expect(find.text('Save without a location?'), findsOneWidget);
    await tester.tap(find.text('Save as unassigned'));
    await settle(tester);

    final rows = await db.select(db.items).get();
    expect(rows.single.name, 'Camping lantern');
    final history = await db.select(db.itemHistory).get();
    expect(history.single.event, 'created');
    expect(find.text('Camping lantern'), findsWidgets); // details page
    await finish(tester);
  });

  testWidgets('smart search answers with the storage path', (tester) async {
    final db = newTestDb();
    final ctx = testContext(db, sync: false);
    final loc = LocationRepository(ctx);
    final home = await loc.createHome(name: 'Home');
    final room = await loc.createRoom(homeId: home, name: 'Bedroom');
    final spot = await loc.createSpot(roomId: room, name: 'Wardrobe', kind: 'wardrobe');
    await ItemRepository(ctx, ImageService()).save(ItemDraft(name: 'Passport', place: ItemPlace(homeId: home, roomId: room, spotId: spot)));

    await pumpWimsApp(tester, prefs: guestPrefs, db: db);
    await tester.tap(find.byType(AppSearchBar).first);
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, 'where is my passport');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(find.text('Passport'), findsWidgets);
    expect(find.textContaining('Wardrobe', findRichText: true), findsWidgets);
    await finish(tester);
  });

  testWidgets('dark theme renders the dashboard without errors', (tester) async {
    await pumpWimsApp(tester, prefs: {...guestPrefs, 'theme_mode': 'dark'});
    final ctx = tester.element(find.byTooltip('Notifications'));
    expect(Theme.of(ctx).brightness, Brightness.dark);
    await finish(tester);
  });
}
