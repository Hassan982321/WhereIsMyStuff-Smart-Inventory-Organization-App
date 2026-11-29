import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/config/env.dart';
import '../errors/failure.dart';
import '../network/supabase_setup.dart';

/// Thin wrapper around Supabase Auth. All methods throw [AppException] or the
/// original Supabase error (mapped by `friendlyError`).
class AuthRepository {
  SupabaseClient get _client {
    final c = supabaseOrNull;
    if (c == null) throw const AppException('Cloud sync is not configured. Use “Continue without account”.');
    return c;
  }

  Future<void> signIn({required String email, required String password}) async {
    await _client.auth.signInWithPassword(email: email.trim(), password: password);
  }

  static const duplicateEmailMessage =
      'An account with this email already exists. Log in instead, or use “Forgot password?” to reset it.';

  /// Returns true when the account still needs email confirmation.
  ///
  /// Throws [AppException] with [duplicateEmailMessage] when the email is
  /// already registered (see [isExistingAccount]).
  Future<bool> signUp({required String name, required String email, required String password}) async {
    final res = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'display_name': name.trim()},
      emailRedirectTo: Env.authRedirect,
    );
    if (isExistingAccount(res)) throw const AppException(duplicateEmailMessage);
    return res.session == null;
  }

  /// With "Confirm email" enabled, Supabase does not return an error for an
  /// email that is already registered (to prevent account enumeration).
  /// Instead it returns a placeholder user with **no identities** and no
  /// session. That response means "already registered".
  static bool isExistingAccount(AuthResponse res) {
    final user = res.user;
    if (user == null || res.session != null) return false;
    final identities = user.identities;
    return identities != null && identities.isEmpty;
  }

  Future<void> resendConfirmation(String email) =>
      _client.auth.resend(type: OtpType.signup, email: email.trim(), emailRedirectTo: Env.authRedirect);

  Future<void> sendPasswordReset(String email) =>
      _client.auth.resetPasswordForEmail(email.trim(), redirectTo: Env.authRedirect);

  Future<void> updatePassword(String password) => _client.auth.updateUser(UserAttributes(password: password));

  Future<void> updateDisplayName(String name) async {
    await _client.auth.updateUser(UserAttributes(data: {'display_name': name.trim()}));
  }

  /// Removes the session from this phone first (always succeeds), then tells
  /// the server. A network error while telling the server is ignored.
  Future<void> signOut() async {
    final c = supabaseOrNull;
    if (c == null) return;
    try {
      await c.auth.signOut();
    } catch (_) {
      // Offline or server error: the local session is already gone.
    }
  }

  /// True when Supabase refused the login because the email isn't confirmed.
  static bool isEmailNotConfirmed(Object e) =>
      e is AuthException && (e.code == 'email_not_confirmed' || e.message.toLowerCase().contains('not confirmed'));

  /// Deletes the signed-in account and its personal data.
  ///
  /// 1. Removes the user's files through the Storage API (Supabase does not
  ///    allow deleting storage objects from SQL): item photos, documents,
  ///    profile photo and payment screenshots.
  /// 2. Calls the `delete_my_account()` database function. It runs on the
  ///    server with database-owner rights, hands over household ownership,
  ///    removes memberships, anonymises payment records and deletes the auth
  ///    user, which cascades to every row the user owns. No service-role key
  ///    is ever used by the app.
  Future<void> deleteAccount() async {
    final c = _client;
    final uid = c.auth.currentUser?.id;
    if (uid == null) throw const AppException('Please sign in again, then retry.');

    await _removeFiles(c, 'item-images', await _paths(c, 'item_images', uid));
    await _removeFiles(c, 'documents', await _paths(c, 'documents', uid));
    for (final bucket in ['avatars', 'payment-proofs']) {
      try {
        final files = await c.storage.from(bucket).list(path: uid);
        await _removeFiles(c, bucket, [for (final f in files) '$uid/${f.name}']);
      } catch (_) {
        // Folder may not exist; never block deletion on it.
      }
    }

    await c.rpc('delete_my_account');
    try {
      await c.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // The user no longer exists on the server; the local session is cleared anyway.
    }
  }

  static Future<List<String>> _paths(SupabaseClient c, String table, String uid) async {
    const page = 1000;
    final out = <String>[];
    for (var from = 0; ; from += page) {
      final rows = await c
          .from(table)
          .select('storage_path')
          .eq('owner_id', uid)
          .order('id')
          .range(from, from + page - 1);
      for (final r in rows) {
        final p = r['storage_path'] as String?;
        if (p != null && p.isNotEmpty) out.add(p);
      }
      if (rows.length < page) break;
    }
    return out;
  }

  static Future<void> _removeFiles(SupabaseClient c, String bucket, List<String> paths) async {
    for (var i = 0; i < paths.length; i += 100) {
      final chunk = paths.sublist(i, i + 100 > paths.length ? paths.length : i + 100);
      try {
        await c.storage.from(bucket).remove(chunk);
      } catch (_) {
        // A file that is already gone must not stop the account deletion.
      }
    }
  }
}
