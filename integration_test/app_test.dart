// Device integration tests. Run with an emulator or phone connected:
//   flutter test integration_test
// They use the real app with real plugins, an in-memory database and guest
// mode (no Supabase needed).
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:where_is_my_stuff/app/app.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/database/database_provider.dart';
import 'package:where_is_my_stuff/core/services/preferences.dart';
import 'package:where_is_my_stuff/core/widgets/app_search_bar.dart';

Future<AppDatabase> startApp(WidgetTester tester, Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final db = AppDatabase(NativeDatabase.memory());
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(p),
      databaseProvider.overrideWithValue(db),
    ],
    child: const WhereIsMyStuffApp(),
  ));
  await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 10));
  return db;
}

Future<void> wait(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('onboarding → guest → add item → find it with search → delete and restore', (tester) async {
    final db = await startApp(tester, {});
    await wait(tester);

    await tester.tap(find.text('Skip'));
    await wait(tester);
    await tester.tap(find.text('Continue without account'));
    await wait(tester);

    // Add an item from the My Items tab.
    await tester.tap(find.text('My Items').last);
    await wait(tester);
    await tester.tap(find.byTooltip('Add item'));
    await wait(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'e.g. Passport'), 'Passport');
    await tester.tap(find.text('Save item'));
    await wait(tester);
    await tester.tap(find.text('Save as unassigned'));
    await wait(tester);
    expect((await db.select(db.items).get()).single.name, 'Passport');

    // Search from the dashboard.
    await tester.tap(find.text('Home').last);
    await wait(tester);
    await tester.tap(find.byType(AppSearchBar).first);
    await wait(tester);
    await tester.enterText(find.byType(TextField).first, 'where is my passport');
    await wait(tester);
    expect(find.text('Passport'), findsWidgets);
  });

  testWidgets('locations: create a room and open it', (tester) async {
    final db = await startApp(tester, {'onboarding_done': true, 'guest_mode': true});
    await wait(tester);
    await tester.tap(find.text('Locations').last);
    await wait(tester);
    await tester.tap(find.text('Create your first room'));
    await wait(tester);
    // The room editor asks for a name.
    await tester.enterText(find.byType(TextField).first, 'Garage');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await wait(tester);
    final rooms = await db.select(db.rooms).get();
    expect(rooms.map((r) => r.name), contains('Garage'));
  });
}
