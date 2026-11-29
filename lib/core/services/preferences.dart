import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences loaded once in `main()` and injected via overrides.
/// Only small, non-sensitive flags belong here.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

abstract final class PrefKeys {
  static const onboardingDone = 'onboarding_done';
  static const themeMode = 'theme_mode';
  static const locale = 'locale';
  static const guestMode = 'guest_mode';
  static const itemsGridView = 'items_grid_view';
  static const notificationsEnabled = 'notifications_enabled';
  static const defaultLeadDays = 'default_lead_days';
  static const appLockEnabled = 'app_lock_enabled';
  static const vaultLockEnabled = 'vault_lock_enabled';
  static const hideValues = 'hide_values';
  static const readNotifications = 'read_notifications';
  static const guestBannerDismissed = 'guest_banner_dismissed';
  static const lastSyncAt = 'last_sync_at';
  static const qrLabelTemplate = 'qr_label_template';
}
