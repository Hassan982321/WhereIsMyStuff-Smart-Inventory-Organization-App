import 'package:flutter/material.dart';

/// Elevation shadows. Light theme only — dark theme relies on borders.
abstract final class AppShadows {
  static const _tint = Color(0xFF10392D);

  static List<BoxShadow> sm(Brightness b) => b == Brightness.dark
      ? const []
      : [
          BoxShadow(color: _tint.withValues(alpha: 0.04), blurRadius: 2, offset: const Offset(0, 1)),
          BoxShadow(color: _tint.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 4)),
        ];

  static List<BoxShadow> md(Brightness b) => b == Brightness.dark
      ? const []
      : [BoxShadow(color: _tint.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8))];

  static List<BoxShadow> lg(Brightness b) => [
        BoxShadow(
          color: _tint.withValues(alpha: b == Brightness.dark ? 0.45 : 0.18),
          blurRadius: 28,
          offset: const Offset(0, 10),
        ),
      ];
}

/// Motion tokens. Use [AppMotion.of] so durations collapse to zero when the
/// user has asked the OS to remove animations.
abstract final class AppMotion {
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 400);

  static const enter = Curves.easeOutCubic;
  static const exit = Curves.easeInCubic;
  static const pop = Curves.easeOutBack;

  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration of(BuildContext context, Duration d) => reduced(context) ? Duration.zero : d;
}
