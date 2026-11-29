import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_is_my_stuff/app/router/app_redirect.dart';
import 'package:where_is_my_stuff/app/router/routes.dart';
import 'package:where_is_my_stuff/app/startup/app_launch_controller.dart';
import 'package:where_is_my_stuff/core/auth/app_session.dart';
import 'package:where_is_my_stuff/core/data/alerts.dart';
import 'package:where_is_my_stuff/core/database/app_database.dart';
import 'package:where_is_my_stuff/core/services/image_service.dart';
import 'package:where_is_my_stuff/core/sync/guest_migration.dart';
import 'package:where_is_my_stuff/core/utils/ids.dart';
import 'package:where_is_my_stuff/core/utils/text_match.dart';
import 'package:where_is_my_stuff/features/items/data/item_repository.dart';
import 'package:where_is_my_stuff/features/items/domain/item_draft.dart';
import 'package:where_is_my_stuff/features/qr/data/qr_repository.dart';

import '../helpers/test_db.dart';

void main() {
  group('router redirect', () {
    const booting = AppLaunchState(splashFinished: false, onboardingDone: false);
    const onboarding = AppLaunchState(splashFinished: true, onboardingDone: false);
    const ready = AppLaunchState(splashFinished: true, onboardingDone: true);
    const out = AppSession.signedOut();
    const guest = AppSession.guest();
    const user = AppSession(status: SessionStatus.signedIn, userId: 'u1', email: 'a@b.c');

    test('splash first, then onboarding', () {
      expect(appRedirect(booting, out, Routes.home), Routes.splash);
      expect(appRedirect(booting, out, Routes.splash), isNull);
      expect(appRedirect(onboarding, out, Routes.home), Routes.onboarding);
    });

    test('signed-out users go to login and may use auth pages', () {
      expect(appRedirect(ready, out, Routes.home), Routes.login);
      expect(appRedirect(ready, out, Routes.signup), isNull);
      expect(appRedirect(ready, out, Routes.forgotPassword), isNull);
    });

    test('signed-in users skip auth pages; guests may open them to create an account', () {
      expect(appRedirect(ready, guest, Routes.login), isNull);
      expect(appRedirect(ready, guest, Routes.signup), isNull);
      expect(appRedirect(ready, user, Routes.signup), Routes.home);
      expect(appRedirect(ready, user, Routes.login), Routes.home);
      expect(appRedirect(ready, user, Routes.items), isNull);
      expect(appRedirect(ready, guest, Routes.scan), isNull);
    });

    test('after the confirmation link signs the user in, "Check your inbox" moves to home', () {
      expect(appRedirect(ready, out, Routes.verifyEmail), isNull);
      expect(appRedirect(ready, guest, Routes.verifyEmail), isNull);
      expect(appRedirect(ready, user, Routes.verifyEmail), Routes.home);
    });

    test('password recovery forces the reset screen', () {
      const recovering = AppSession(status: SessionStatus.signedIn, userId: 'u1', passwordRecovery: true);
      expect(appRedirect(ready, recovering, Routes.home), Routes.resetPassword);
      expect(appRedirect(ready, recovering, Routes.resetPassword), isNull);
    });
  });

  group('QR tokens', () {
    test('tokens are 128-bit url-safe and round-trip through the payload', () {
      final t = newQrToken();
      expect(t.length, 22);
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(t), isTrue);
      expect(QrRepository.parseToken(QrRepository.payloadFor(t)), t);
      expect(newQrToken(), isNot(t));
    });

    test('foreign or malformed codes are rejected', () {
      expect(QrRepository.parseToken('https://example.com/q/abc'), isNull);
      expect(QrRepository.parseToken('whereismystuff://app/q/short'), isNull);
      expect(QrRepository.parseToken('hello world'), isNull);
    });
  });

  group('text matching', () {
    test('stemming handles common plurals', () {
      expect(stem('chargers'), 'charger');
      expect(stem('batteries'), 'battery');
      expect(stem('boxes'), 'box');
      expect(tokenize('Winter  JACKETS!'), ['winter', 'jacket']);
    });

    test('similarity is 1 for equal text and lower for different', () {
      expect(similarity('Passport', 'passport'), 1);
      expect(similarity('passport', 'pasport'), greaterThan(0.8));
      expect(similarity('passport', 'hammer'), lessThan(0.4));
    });
  });

  group('alerts', () {
    test('warranty, expiry, overdue loans and missing items produce alerts', () async {
      final db = newTestDb();
      addTearDown(db.close);
      final ctx = testContext(db);
      final repo = ItemRepository(ctx, ImageService());
      final now = DateTime.now().toUtc();
      final a = await repo.save(ItemDraft(name: 'TV', warrantyExpiresOn: now.add(const Duration(days: 10))));
      await repo.save(ItemDraft(name: 'Milk powder', expiresOn: now.subtract(const Duration(days: 1))));
      await repo.markMissing(a);
      await db.into(db.loans).insert(LoansCompanion.insert(
            id: newId(),
            ownerId: testUserId,
            itemId: a,
            borrowerName: 'Sam',
            lentOn: now.subtract(const Duration(days: 20)),
            dueOn: Value(now.subtract(const Duration(days: 2))),
            createdAt: now,
            updatedAt: now,
            clientUpdatedAt: now,
          ));

      final alerts = await computeAlerts(db, testUserId);
      final kinds = alerts.map((e) => e.kind).toSet();
      expect(kinds, containsAll([AlertKind.warranty, AlertKind.expiry, AlertKind.missing, AlertKind.loan]));
      expect(alerts.first.severity, AlertSeverity.overdue);
    });
  });

  test('guest data migrates into an account and is queued for sync', () async {
    final guest = newTestDb();
    final account = newTestDb();
    addTearDown(guest.close);
    addTearDown(account.close);
    final repo = ItemRepository(testContext(guest, sync: false, userId: guestUserId), ImageService());
    await repo.save(ItemDraft(name: 'Guest item', tags: ['travel']));
    expect(await GuestMigration.hasGuestData(guest), 1);

    final copied = await GuestMigration.migrate(guest: guest, account: account, userId: testUserId);
    expect(copied, greaterThan(0));
    final item = await account.select(account.items).getSingle();
    expect(item.ownerId, testUserId);
    expect(await account.select(account.syncOutbox).get(), isNotEmpty);

    await GuestMigration.wipe(guest);
    expect(await GuestMigration.hasGuestData(guest), 0);
    expect(await guest.select(guest.categories).get(), hasLength(10)); // built-ins kept
  });
}

