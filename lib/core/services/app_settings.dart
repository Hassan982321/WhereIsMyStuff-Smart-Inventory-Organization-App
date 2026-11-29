import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preferences.dart';

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => switch (ref.read(sharedPreferencesProvider).getString(PrefKeys.themeMode)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  Future<void> set(ThemeMode m) async {
    state = m;
    await ref.read(sharedPreferencesProvider).setString(PrefKeys.themeMode, m.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

/// App language: 'en' or 'ur' (null = follow device).
class LocaleController extends Notifier<Locale?> {
  @override
  Locale? build() {
    final code = ref.read(sharedPreferencesProvider).getString(PrefKeys.locale);
    return code == null ? null : Locale(code);
  }

  Future<void> set(Locale? locale) async {
    state = locale;
    final p = ref.read(sharedPreferencesProvider);
    if (locale == null) {
      await p.remove(PrefKeys.locale);
    } else {
      await p.setString(PrefKeys.locale, locale.languageCode);
    }
  }
}

final localeProvider = NotifierProvider<LocaleController, Locale?>(LocaleController.new);

/// Simple persisted boolean preference.
class BoolPref extends Notifier<bool> {
  BoolPref(this.key, this.defaultValue);
  final String key;
  final bool defaultValue;

  @override
  bool build() => ref.read(sharedPreferencesProvider).getBool(key) ?? defaultValue;

  Future<void> set(bool v) async {
    state = v;
    await ref.read(sharedPreferencesProvider).setBool(key, v);
  }
}

final notificationsEnabledProvider =
    NotifierProvider<BoolPref, bool>(() => BoolPref(PrefKeys.notificationsEnabled, true));
final appLockEnabledProvider = NotifierProvider<BoolPref, bool>(() => BoolPref(PrefKeys.appLockEnabled, false));
final vaultLockEnabledProvider = NotifierProvider<BoolPref, bool>(() => BoolPref(PrefKeys.vaultLockEnabled, true));

/// Hides purchase prices and serial numbers on screen (privacy setting).
final hideValuesProvider = NotifierProvider<BoolPref, bool>(() => BoolPref(PrefKeys.hideValues, false));
final itemsGridViewProvider = NotifierProvider<BoolPref, bool>(() => BoolPref(PrefKeys.itemsGridView, true));

/// Default "notify N days before" for warranty/expiry reminders.
class LeadDaysController extends Notifier<int> {
  @override
  int build() => ref.read(sharedPreferencesProvider).getInt(PrefKeys.defaultLeadDays) ?? 30;

  Future<void> set(int days) async {
    state = days;
    await ref.read(sharedPreferencesProvider).setInt(PrefKeys.defaultLeadDays, days);
  }
}

final defaultLeadDaysProvider = NotifierProvider<LeadDaysController, int>(LeadDaysController.new);
