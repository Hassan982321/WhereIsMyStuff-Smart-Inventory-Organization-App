import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:where_is_my_stuff/app/router/routes.dart';

import '../helpers/app_harness.dart';

void main() {
  Future<void> open(WidgetTester tester, String route) async {
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route);
    await settle(tester);
  }

  testWidgets('Premium screen: price, both accounts, comparison and status', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs);
    await open(tester, Routes.premium);

    expect(find.text('Premium'), findsWidgets);
    expect(find.text('Free plan'), findsOneWidget);
    expect(find.textContaining('Rs. 100'), findsWidgets);
    expect(find.text('Free vs Premium'), findsOneWidget);

    final list = find.byType(Scrollable).first;
    await tester.dragUntilVisible(find.text('How to pay'), list, const Offset(0, -300));
    await tester.dragUntilVisible(find.text('Easypaisa'), list, const Offset(0, -300));
    expect(find.text('JazzCash'), findsWidgets);
    expect(find.text('03129540791'), findsWidgets);
    expect(find.text('Nisar Hussain'), findsWidgets);
    // Guests must create an account: Premium is stored against the user id.
    await tester.dragUntilVisible(find.text('Create an account to subscribe'), list, const Offset(0, -300));
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('a locked feature opens the subscription screen for free users', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs);
    await open(tester, Routes.insights);
    expect(find.text('Insights & charts is a Premium feature'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('About: no license section, official support email shown', (tester) async {
    await pumpWimsApp(tester, prefs: guestPrefs);
    await open(tester, Routes.about);
    expect(find.textContaining('license', findRichText: true), findsNothing);
    expect(find.textContaining('License', findRichText: true), findsNothing);
    expect(find.text('WhereIsMyStuff.support@gmail.com'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });
}
