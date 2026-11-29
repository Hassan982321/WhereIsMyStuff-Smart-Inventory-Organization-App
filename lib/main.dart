import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/network/supabase_setup.dart';
import 'core/widgets/system_bars.dart';
import 'core/services/preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSystemBars.enableEdgeToEdge();
  final prefs = await SharedPreferences.getInstance();
  await initSupabase(); // no-op when .env is not configured (guest mode only)
  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const WhereIsMyStuffApp(),
    ),
  );
}
