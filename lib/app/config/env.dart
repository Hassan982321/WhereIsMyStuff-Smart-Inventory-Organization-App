/// Compile-time configuration from `--dart-define-from-file=.env`.
///
/// Only the Supabase URL and the **publishable** (anon) key belong here —
/// never the secret / service-role key.
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// When false the app offers guest (local-only) mode only.
  static bool get isSupabaseConfigured =>
      supabaseUrl.startsWith('https://') &&
      supabasePublishableKey.isNotEmpty &&
      !supabasePublishableKey.contains('replace_me');

  /// Deep link used by Supabase for email confirmation and password recovery.
  static const authRedirect = 'whereismystuff://login-callback';
}
