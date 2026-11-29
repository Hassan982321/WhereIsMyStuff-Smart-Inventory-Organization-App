import 'package:flutter/material.dart';

/// Semantic colour tokens for WhereIsMyStuff.
///
/// Screens must read colours from here (`context.colors`) — never hardcode hex
/// values. See `docs/03-design-system.md` for usage and contrast notes.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.primary,
    required this.primaryDark,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.textPrimary,
    required this.textSecondary,
    required this.textSecondaryStrong,
    required this.border,
    required this.success,
    required this.successContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.error,
    required this.errorStrong,
    required this.errorContainer,
    required this.info,
    required this.infoContainer,
  });

  final Color primary;
  final Color primaryDark;
  final Color onPrimary;
  final Color secondary;
  final Color onSecondary;
  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color textPrimary;

  /// Brand secondary grey: icons, large text (≥ 18 px) and decoration.
  final Color textSecondary;

  /// Accessible secondary text colour (≥ 4.5:1) for small text.
  final Color textSecondaryStrong;
  final Color border;
  final Color success;
  final Color successContainer;
  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color error;

  /// Accessible error colour for text and destructive button fills.
  final Color errorStrong;
  final Color errorContainer;
  final Color info;
  final Color infoContainer;

  static const light = AppColors(
    primary: Color(0xFF174C3C),
    primaryDark: Color(0xFF10392D),
    onPrimary: Color(0xFFFFFFFF),
    secondary: Color(0xFFDCE9DF),
    onSecondary: Color(0xFF174C3C),
    background: Color(0xFFF8F8F3),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF1F3EC),
    textPrimary: Color(0xFF202923),
    textSecondary: Color(0xFF778078),
    textSecondaryStrong: Color(0xFF6A736B),
    border: Color(0xFFE8EBE5),
    success: Color(0xFF34865C),
    successContainer: Color(0xFFE3F1E8),
    warning: Color(0xFFE8AD54),
    warningContainer: Color(0xFFFBF0DD),
    onWarningContainer: Color(0xFF7A5414),
    error: Color(0xFFD95C5C),
    errorStrong: Color(0xFFB23F3F),
    errorContainer: Color(0xFFFBE7E7),
    info: Color(0xFF3E6FB0),
    infoContainer: Color(0xFFE5EDF8),
  );

  static const dark = AppColors(
    primary: Color(0xFF85B99A),
    primaryDark: Color(0xFF6FA585),
    onPrimary: Color(0xFF10392D),
    secondary: Color(0xFF22352A),
    onSecondary: Color(0xFFCFE3D5),
    background: Color(0xFF101713),
    surface: Color(0xFF19231D),
    surfaceMuted: Color(0xFF212D26),
    textPrimary: Color(0xFFF1F5F0),
    textSecondary: Color(0xFFA6B2A8),
    textSecondaryStrong: Color(0xFFA6B2A8),
    border: Color(0xFF2A372F),
    success: Color(0xFF5DB585),
    successContainer: Color(0xFF1C3326),
    warning: Color(0xFFF0C07A),
    warningContainer: Color(0xFF3A2F1C),
    onWarningContainer: Color(0xFFF0C07A),
    error: Color(0xFFE88080),
    errorStrong: Color(0xFFE88080),
    errorContainer: Color(0xFF3A1F1F),
    info: Color(0xFF8DB3E8),
    infoContainer: Color(0xFF1D2A3A),
  );

  @override
  AppColors copyWith({Color? primary, Color? surface, Color? background}) => AppColors(
        primary: primary ?? this.primary,
        primaryDark: primaryDark,
        onPrimary: onPrimary,
        secondary: secondary,
        onSecondary: onSecondary,
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceMuted: surfaceMuted,
        textPrimary: textPrimary,
        textSecondary: textSecondary,
        textSecondaryStrong: textSecondaryStrong,
        border: border,
        success: success,
        successContainer: successContainer,
        warning: warning,
        warningContainer: warningContainer,
        onWarningContainer: onWarningContainer,
        error: error,
        errorStrong: errorStrong,
        errorContainer: errorContainer,
        info: info,
        infoContainer: infoContainer,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      primary: l(primary, other.primary),
      primaryDark: l(primaryDark, other.primaryDark),
      onPrimary: l(onPrimary, other.onPrimary),
      secondary: l(secondary, other.secondary),
      onSecondary: l(onSecondary, other.onSecondary),
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceMuted: l(surfaceMuted, other.surfaceMuted),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textSecondaryStrong: l(textSecondaryStrong, other.textSecondaryStrong),
      border: l(border, other.border),
      success: l(success, other.success),
      successContainer: l(successContainer, other.successContainer),
      warning: l(warning, other.warning),
      warningContainer: l(warningContainer, other.warningContainer),
      onWarningContainer: l(onWarningContainer, other.onWarningContainer),
      error: l(error, other.error),
      errorStrong: l(errorStrong, other.errorStrong),
      errorContainer: l(errorContainer, other.errorContainer),
      info: l(info, other.info),
      infoContainer: l(infoContainer, other.infoContainer),
    );
  }
}

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
  TextTheme get text => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}
