import 'package:flutter/material.dart';

/// 8-point spacing scale.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 40;
  static const double xxxl = 48;

  static const double contentMaxWidth = 640;

  /// Horizontal screen padding: 20 on narrow phones, 24 otherwise.
  static double screen(BuildContext context) => MediaQuery.sizeOf(context).width < 400 ? 20 : 24;
}

abstract final class AppRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 28;
  static const double pill = 999;

  static const BorderRadius xsAll = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlAll = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

abstract final class AppSizes {
  static const double buttonHeight = 52;
  static const double inputHeight = 56;
  static const double searchHeight = 52;
  static const double minTouchTarget = 48;
  static const double topBarHeight = 64;
  static const double bottomNavHeight = 68;
  static const double scanButtonSize = 60;
  static const double iconTile = 44;
}

/// Responsive grid column count for item grids.
int gridColumns(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  if (w >= 840) return 4;
  if (w >= 600) return 3;
  return 2;
}

/// Aspect ratio for a `GridView.count` cell whose content needs [height] dp
/// (already including text scaling) at the current screen width.
double gridCellAspect(BuildContext context, double height, {double spacing = AppSpacing.sm}) {
  final cols = gridColumns(context);
  final width = MediaQuery.sizeOf(context).width.clamp(0, 840) - 2 * AppSpacing.screen(context);
  final cell = (width - spacing * (cols - 1)) / cols;
  return cell / height;
}
