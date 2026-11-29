import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/app/theme/app_theme.dart';
import 'package:where_is_my_stuff/core/errors/failure.dart';
import 'package:where_is_my_stuff/core/widgets/favorite_button.dart';

/// The heart flips at once (optimistic), flips back if saving fails, and
/// offers Retry — a failed change is never shown as saved.
void main() {
  Future<void> pump(WidgetTester tester, {required bool saved, required Future<void> Function(bool) onChanged}) =>
      tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: Center(child: FavoriteButton(isFavorite: saved, onChanged: onChanged))),
      ));

  bool shownAsFavorite(WidgetTester tester) => find.byIcon(Icons.favorite_rounded).evaluate().isNotEmpty;

  testWidgets('flips immediately while saving', (tester) async {
    var calls = 0;
    await pump(tester, saved: false, onChanged: (_) async {
      calls++;
      await Future<void>.delayed(const Duration(seconds: 1)); // slow save
    });
    await tester.tap(find.byType(FavoriteButton));
    await tester.pump();
    expect(shownAsFavorite(tester), isTrue, reason: 'no waiting for the database / network');
    expect(calls, 1);
    await tester.pumpAndSettle(const Duration(seconds: 2));
  });

  testWidgets('failed save flips back and shows Retry, which saves again', (tester) async {
    var fail = true;
    final saved = <bool>[];
    await pump(tester, saved: false, onChanged: (v) async {
      if (fail) throw const AppException('You have view-only access to this shared home.');
      saved.add(v);
    });
    await tester.tap(find.byType(FavoriteButton));
    await tester.pumpAndSettle();
    expect(shownAsFavorite(tester), isFalse, reason: 'restored to the real state');
    expect(find.textContaining('view-only access'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(saved, [true]);
    expect(shownAsFavorite(tester), isTrue);
  });
}
