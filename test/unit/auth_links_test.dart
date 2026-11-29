import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:where_is_my_stuff/app/startup/deep_links.dart';
import 'package:where_is_my_stuff/core/auth/auth_repository.dart';
import 'package:where_is_my_stuff/core/errors/failure.dart';

User _user({List<UserIdentity>? identities}) => User(
      id: 'u1',
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-11-07T00:00:00Z',
      email: 'a@b.c',
      identities: identities,
    );

UserIdentity _identity() => const UserIdentity(
      id: 'i1',
      userId: 'u1',
      identityData: {},
      identityId: 'i1',
      provider: 'email',
      createdAt: null,
      lastSignInAt: null,
      updatedAt: null,
    );

void main() {
  group('duplicate email detection', () {
    test('placeholder user without identities means "already registered"', () {
      expect(AuthRepository.isExistingAccount(AuthResponse(user: _user(identities: const []))), isTrue);
    });

    test('a genuinely new user (identities present) is not a duplicate', () {
      expect(AuthRepository.isExistingAccount(AuthResponse(user: _user(identities: [_identity()]))), isFalse);
    });

    test('no user or missing identities list is not treated as duplicate', () {
      expect(AuthRepository.isExistingAccount(AuthResponse()), isFalse);
      expect(AuthRepository.isExistingAccount(AuthResponse(user: _user())), isFalse);
    });

    test('server "user_already_exists" errors get the same friendly message', () {
      final msg = friendlyError(const AuthException('User already registered', statusCode: '422', code: 'user_already_exists'));
      expect(msg, AuthRepository.duplicateEmailMessage);
      expect(friendlyError(const AuthException('User already registered')), AuthRepository.duplicateEmailMessage);
    });
  });

  group('deep links', () {
    test('QR label links', () {
      final link = AppDeepLink.parse(Uri.parse('whereismystuff://app/q/AbCdEfGhIjKlMnOpQrStUv'));
      expect(link, isA<QrLink>());
      expect((link! as QrLink).token, 'AbCdEfGhIjKlMnOpQrStUv');
    });

    test('auth callback with a code is a success callback', () {
      final link = AppDeepLink.parse(Uri.parse('whereismystuff://login-callback?code=abc123'));
      expect(link, isA<AuthCallbackLink>());
      expect((link! as AuthCallbackLink).error, isNull);
    });

    test('auth callback errors are read from query or fragment', () {
      final q = AppDeepLink.parse(Uri.parse('whereismystuff://login-callback?error=access_denied&error_description=Email+link+is+invalid+or+has+expired'));
      expect((q! as AuthCallbackLink).error, 'Email link is invalid or has expired');
      final f = AppDeepLink.parse(Uri.parse('whereismystuff://login-callback#error=access_denied&error_description=Link%20expired'));
      expect((f! as AuthCallbackLink).error, 'Link expired');
    });

    test('foreign links are ignored', () {
      expect(AppDeepLink.parse(Uri.parse('https://example.com/q/abc')), isNull);
      expect(AppDeepLink.parse(Uri.parse('whereismystuff://other')), isNull);
    });
  });
}
