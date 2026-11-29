import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:where_is_my_stuff/core/errors/failure.dart';
import 'package:where_is_my_stuff/features/settings/domain/app_version.dart';
import 'package:where_is_my_stuff/features/settings/domain/support_contact.dart';
import 'package:where_is_my_stuff/features/subscription/domain/subscription_models.dart';

void main() {
  const uid = 'user-1';
  final now = DateTime.utc(2026, 11, 8, 12);

  Map<String, dynamic> cache({
    String user = uid,
    bool premium = true,
    Duration expiresIn = const Duration(days: 10),
    Duration checkedAgo = const Duration(hours: 1),
    DateTime? server,
  }) =>
      {
        'user': user,
        'premium': premium,
        'started': now.subtract(const Duration(days: 20)).toIso8601String(),
        'expires': now.add(expiresIn).toIso8601String(),
        'checked': now.subtract(checkedAgo).toIso8601String(),
        'server': (server ?? now.subtract(checkedAgo)).toIso8601String(),
      };

  group('offline subscription cache (cannot be used to unlock Premium)', () {
    test('a fresh server answer is trusted offline until it expires', () {
      expect(SubscriptionStatus.fromCacheJson(cache(), uid, now).isPremium, isTrue);
    });

    test('expired subscriptions return to Free automatically', () {
      final s = SubscriptionStatus.fromCacheJson(cache(expiresIn: const Duration(minutes: -1)), uid, now);
      expect(s.isPremium, isFalse);
      expect(s.isExpired, isTrue);
    });

    test('another account on the same phone never inherits Premium', () {
      expect(SubscriptionStatus.fromCacheJson(cache(user: 'someone-else'), uid, now).isPremium, isFalse);
    });

    test('a cache older than 7 days must be confirmed by the server', () {
      expect(SubscriptionStatus.fromCacheJson(cache(checkedAgo: const Duration(days: 8)), uid, now).isPremium, isFalse);
    });

    test('moving the device clock backwards does not extend Premium', () {
      // Last server check said it is 8 Nov; the phone now claims 1 Nov.
      final past = DateTime.utc(2026, 11, 1);
      expect(SubscriptionStatus.fromCacheJson(cache(), uid, past).isPremium, isFalse);
    });

    test('a cached "free" answer stays free', () {
      expect(SubscriptionStatus.fromCacheJson(cache(premium: false), uid, now).isPremium, isFalse);
    });
  });

  test('payment request rows are parsed', () {
    final p = PaymentRequest.fromRow({
      'id': 'p1',
      'amount_pkr': 100,
      'method': 'easypaisa',
      'transaction_ref': 'TX123',
      'status': 'rejected',
      'admin_note': 'Amount is not Rs. 100',
      'created_at': '2026-11-08T10:00:00Z',
    });
    expect(p.method, PaymentMethod.easypaisa);
    expect(p.status, PaymentStatus.rejected);
    expect(p.note, 'Amount is not Rs. 100');
  });

  test('payment accounts and price', () {
    expect(premiumPriceRs, 100);
    for (final m in PaymentMethod.values) {
      expect(m.accountNumber, '03129540791');
      expect(m.accountName, 'Nisar Hussain');
    }
    expect(PremiumFeature.familySharing.serverEnforced, isTrue);
    expect(PremiumFeature.documentsVault.serverEnforced, isTrue);
  });

  test('server refusals for Premium are recognised; our messages are shown', () {
    const e = PostgrestException(
      message: 'Family sharing is a Premium feature. Upgrade to create a household.',
      code: '42501',
      hint: 'premium_required',
    );
    expect(isPremiumRequired(e), isTrue);
    expect(friendlyError(e), startsWith('Family sharing is a Premium feature'));
    expect(friendlyError(const PostgrestException(message: 'new row violates row-level security policy', code: '42501')),
        'You don’t have permission to do that.');
    expect(friendlyError(const PostgrestException(message: 'Could not find the function', code: 'PGRST202')), contains('latest update'));
  });

  test('support email is the official address, with recipient and subject filled in', () {
    expect(Support.email, 'WhereIsMyStuff.support@gmail.com');
    expect(AppVersion.supportEmail, Support.email);
    final uri = Support.mailto();
    expect(uri.scheme, 'mailto');
    expect(uri.path, 'WhereIsMyStuff.support@gmail.com');
    expect(Uri.decodeComponent(uri.query), contains('subject=WhereIsMyStuff – Support Request'));
    expect(uri.query, isNot(contains('+')));
  });
}
