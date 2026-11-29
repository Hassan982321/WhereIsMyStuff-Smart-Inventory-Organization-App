import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../network/supabase_setup.dart';
import '../services/preferences.dart';
import 'app_session.dart';
import 'auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository());

/// Current session. Listens to Supabase auth changes when configured.
class SessionController extends Notifier<AppSession> {
  StreamSubscription<AuthState>? _sub;

  @override
  AppSession build() {
    final client = supabaseOrNull;
    if (client != null) {
      _sub = client.auth.onAuthStateChange.listen(_onAuthChange);
      ref.onDispose(() => _sub?.cancel());
      final user = client.auth.currentUser;
      if (user != null) return _fromUser(user);
    }
    final guest = ref.read(sharedPreferencesProvider).getBool(PrefKeys.guestMode) ?? false;
    return guest ? const AppSession.guest() : const AppSession.signedOut();
  }

  AppSession _fromUser(User user, {bool recovery = false}) => AppSession(
    status: SessionStatus.signedIn,
    userId: user.id,
    email: user.email,
    displayName: (user.userMetadata?['display_name'] as String?) ?? user.email?.split('@').first,
    emailConfirmed: user.emailConfirmedAt != null,
    passwordRecovery: recovery,
  );

  void _onAuthChange(AuthState data) {
    final user = data.session?.user;
    switch (data.event) {
      case AuthChangeEvent.passwordRecovery:
        if (user != null) state = _fromUser(user, recovery: true);
      case AuthChangeEvent.signedOut:
        final guest = ref.read(sharedPreferencesProvider).getBool(PrefKeys.guestMode) ?? false;
        state = guest ? const AppSession.guest() : const AppSession.signedOut();
      default:
        if (user != null) {
          // Signing in ends guest mode, so a later sign-out returns to the login
          // screen instead of silently re-entering guest mode.
          ref.read(sharedPreferencesProvider).setBool(PrefKeys.guestMode, false);
          state = _fromUser(user, recovery: state.passwordRecovery);
        }
    }
  }

  Future<void> continueAsGuest() async {
    await ref.read(sharedPreferencesProvider).setBool(PrefKeys.guestMode, true);
    state = const AppSession.guest();
  }

  /// Leaves guest mode (the guest database stays on the device).
  Future<void> leaveGuest() async {
    await ref.read(sharedPreferencesProvider).setBool(PrefKeys.guestMode, false);
    state = const AppSession.signedOut();
  }

  /// Ends the session on this phone. The router then replaces the whole
  /// navigation stack with Login, so no screen of this user stays behind.
  /// Never fails: the local session is cleared even when offline.
  Future<void> signOut() async {
    await ref.read(sharedPreferencesProvider).setBool(PrefKeys.guestMode, false);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (_) {
      // Server unreachable: the local session is already removed.
    }
    state = const AppSession.signedOut();
  }

  void passwordUpdated() => state = state.copyWith(passwordRecovery: false);

  void displayNameChanged(String name) => state = state.copyWith(displayName: name);

  /// Used by tests and by account deletion.
  void forceSignedOut() => state = const AppSession.signedOut();

  /// Simulates a Supabase sign-in in widget tests (no network).
  @visibleForTesting
  void debugSetSession(AppSession session) => state = session;
}

final sessionProvider = NotifierProvider<SessionController, AppSession>(SessionController.new);
