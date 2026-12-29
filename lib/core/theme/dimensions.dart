import 'package:flutter/animation.dart';

/// Strict 4pt / 8pt spacing scale. Never use off-grid magic numbers in UI widgets.
class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 40;
}

class AppRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;
}

class AppTouchTargets {
  static const double minTarget = 48;
  static const double secondaryButtonHeight = 48;
  static const double primaryButtonHeight = 56;
}

class AppMotion {
  static const Duration instant = Duration.zero;
  static const Duration fast = Duration(milliseconds: 110);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);
  static const Duration pulse = Duration(milliseconds: 1200);
  static const Curve easeOut = Curves.easeOutCubic;
  static const double pressScale = 0.97;
}

/// Backward-compatible dimension aliases mapped directly onto the 4pt/8pt system.
class AppDimensions {
  static const double paddingSmall = AppSpacing.xs;
  static const double paddingMedium = AppSpacing.sm;
  static const double paddingLarge = AppSpacing.md;
  static const double paddingXL = AppSpacing.lg;
  static const double cardRadius = AppRadii.lg;
  static const double buttonHeight = AppTouchTargets.primaryButtonHeight;
}
