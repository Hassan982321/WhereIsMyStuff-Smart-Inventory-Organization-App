import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Edge-to-edge system bar styling.
///
/// The app draws behind a transparent status bar and navigation bar. Each
/// screen declares what is behind the status bar, and the icons switch
/// between light and dark so they stay readable:
///
/// * pages with an `AppBar` get this automatically from the theme;
/// * full-bleed pages (splash, login, dashboard hero, scanner) wrap their
///   content in [SystemBarsStyle].
abstract final class AppSystemBars {
  /// Style for a screen whose background behind the status bar is [background].
  static SystemUiOverlayStyle over(Brightness background, {Brightness? navBackground}) {
    final iconBrightness = background == Brightness.dark ? Brightness.light : Brightness.dark;
    final navIcons = (navBackground ?? background) == Brightness.dark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: iconBrightness, // Android
      statusBarBrightness: background, // iOS (describes the background)
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: navIcons,
      systemNavigationBarContrastEnforced: false,
    );
  }

  /// Dark icons for light screens, light icons for dark screens.
  static SystemUiOverlayStyle forTheme(Brightness themeBrightness) => over(themeBrightness);

  /// Enables edge-to-edge drawing (call once at startup).
  static Future<void> enableEdgeToEdge() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(over(Brightness.light));
  }
}

/// Declares the status-bar background brightness for a full-bleed screen.
class SystemBarsStyle extends StatelessWidget {
  const SystemBarsStyle({super.key, required this.background, required this.child, this.navBackground});

  /// Light icons over dark content (brand gradients, camera).
  const SystemBarsStyle.lightIcons({super.key, required this.child, this.navBackground}) : background = Brightness.dark;

  /// Dark icons over light content.
  const SystemBarsStyle.darkIcons({super.key, required this.child, this.navBackground}) : background = Brightness.light;

  final Brightness background;
  final Brightness? navBackground;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppSystemBars.over(background, navBackground: navBackground ?? Theme.of(context).brightness),
        child: child,
      );
}
