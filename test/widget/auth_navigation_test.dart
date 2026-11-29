import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/app/theme/app_theme.dart';
import 'package:where_is_my_stuff/features/household/presentation/widgets/create_household_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../helpers/app_harness.dart';

/// Scrolls the Profile list until the guest "Sign in" tile is clear of the
/// floating bottom bar, then taps it.
Future<void> openSignIn(WidgetTester tester) async {
  final tile = find.text('Sign in or create account');
  final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
  await tester.dragUntilVisible(tile, list, const Offset(0, -200));
  await tester.drag(list, const Offset(0, -240));
  await settle(tester);
  await tester.tap(tile);
  await settle(tester);
}

void main() {
  testWidgets('guest opens login from Profile and returns with the back arrow and system back', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs);
    await tester.tap(find.text('Profile').last);
    await settle(tester);
    await openSignIn(tester);
    await settle(tester);
    expect(find.text('Welcome back'), findsOneWidget);

    // App back arrow returns to Profile (guest mode kept).
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('Sign in or create account'), findsOneWidget);

    // Android system back does the same.
    await openSignIn(tester);
    await settle(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('Sign in or create account'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('login and sign-up fields show helpful hints', (tester) async {
    await pumpWimsApp(tester, prefs: {'onboarding_done': true});
    expect(find.text('Enter your email, e.g. you@example.com'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('Create household sheet validates the name and offers suggestions', (tester) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(builder: (context) => TextButton(onPressed: () => showCreateHouseholdSheet(context), child: const Text('open'))),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Create a household'), findsOneWidget);
    expect(find.text('e.g. The Khan Family'), findsOneWidget);

    await tester.tap(find.text('Create household'));
    await tester.pumpAndSettle();
    expect(find.text('Please give your household a name.'), findsOneWidget);

    await tester.tap(find.text('My Family'));
    await tester.pumpAndSettle();
    expect(find.text('Please give your household a name.'), findsNothing);
    expect(find.widgetWithText(TextFormField, 'My Family'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Create a household'), findsNothing);
  });
}
