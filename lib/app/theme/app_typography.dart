import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Inter-based type scale (see `docs/03-design-system.md` §2).
abstract final class AppTypography {
  static const fontFamily = 'Inter';

  static TextStyle _style(double size, double height, FontWeight weight, double tracking, Color color) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      letterSpacing: tracking,
      color: color,
    );
  }

  static TextTheme textTheme(AppColors c) {
    final p = c.textPrimary;
    final s = c.textSecondaryStrong;
    return TextTheme(
      displayLarge: _style(40, 48, FontWeight.w700, -0.8, p),
      displayMedium: _style(36, 44, FontWeight.w700, -0.7, p),
      displaySmall: _style(32, 40, FontWeight.w700, -0.6, p),
      headlineLarge: _style(28, 36, FontWeight.w700, -0.5, p),
      headlineMedium: _style(26, 34, FontWeight.w700, -0.4, p),
      headlineSmall: _style(24, 32, FontWeight.w700, -0.4, p),
      titleLarge: _style(18, 24, FontWeight.w600, -0.2, p),
      titleMedium: _style(16, 22, FontWeight.w600, -0.1, p),
      titleSmall: _style(14, 20, FontWeight.w600, 0, p),
      bodyLarge: _style(16, 24, FontWeight.w400, 0, p),
      bodyMedium: _style(14, 20, FontWeight.w400, 0, p),
      bodySmall: _style(13, 18, FontWeight.w400, 0, s),
      labelLarge: _style(15, 20, FontWeight.w600, 0.1, p),
      labelMedium: _style(13, 16, FontWeight.w500, 0.1, p),
      labelSmall: _style(12, 16, FontWeight.w500, 0.2, s),
    );
  }

  /// Large numeric style for dashboard statistics (tabular figures).
  static TextStyle stat(AppColors c) => _style(28, 32, FontWeight.w700, -0.6, c.textPrimary)
      .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}
