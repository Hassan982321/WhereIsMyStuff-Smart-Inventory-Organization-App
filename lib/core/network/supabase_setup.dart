import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/config/env.dart';

/// Persists the Supabase session in the Android Keystore / iOS Keychain
/// instead of plain SharedPreferences.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage();

  static const _key = 'wims_supabase_session';
  final _storage = const FlutterSecureStorage();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => (await _storage.read(key: _key)) != null;

  @override
  Future<String?> accessToken() => _storage.read(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: _key, value: persistSessionString);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);
}

/// Initializes Supabase when configured. Returns whether the cloud is available.
Future<bool> initSupabase() async {
  if (!Env.isSupabaseConfigured) return false;
  await Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabasePublishableKey,
    authOptions: FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      localStorage: SecureSessionStorage(),
    ),
    debug: false,
  );
  return true;
}

/// The Supabase client, or null when the app runs without a backend.
SupabaseClient? get supabaseOrNull => Env.isSupabaseConfigured ? Supabase.instance.client : null;
