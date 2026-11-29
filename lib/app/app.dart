import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data/alerts.dart';
import '../core/security/app_lock.dart';
import '../core/services/app_settings.dart';
import '../core/sync/sync_service.dart';
import '../core/widgets/system_bars.dart';
import '../l10n/app_localizations.dart';
import 'router/app_router.dart';
import 'router/navigator_keys.dart';
import 'startup/deep_links.dart';
import 'theme/app_theme.dart';

class WhereIsMyStuffApp extends ConsumerWidget {
  const WhereIsMyStuffApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Background services that live as long as the app.
    ref.watch(syncProvider);
    ref.watch(notificationSyncProvider);
    ref.watch(deepLinkProvider);

    return MaterialApp.router(
      title: 'WhereIsMyStuff',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      locale: ref.watch(localeProvider),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: ref.watch(routerProvider),
      scaffoldMessengerKey: rootMessengerKey,
      // Default status/navigation bar icons follow the theme; screens with dark
      // full-bleed headers override this with SystemBarsStyle.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppSystemBars.forTheme(Theme.of(context).brightness),
        child: AppLockGate(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
