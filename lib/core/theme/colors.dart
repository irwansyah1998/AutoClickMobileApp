import 'package:flutter/material.dart';

class SemanticTone {
  final Color foreground;
  final Color surface;
  final Color border;

  const SemanticTone({
    required this.foreground,
    required this.surface,
    required this.border,
  });
}

class AppColors {
  // Neutral surface hierarchy (canvas < surface < surfaceElevated)
  static const Color canvas = Color(0xFF0B1120);
  static const Color surface = Color(0xFF151C2C);
  static const Color surfaceElevated = Color(0xFF1E293B);
  static const Color surfaceSubtle = Color(0xFF111827);
  static const Color border = Color(0xFF2A3548);
  static const Color divider = Color(0xFF243044);

  // Backward-compatible surface aliases
  static const Color background = canvas;
  static const Color backgroundElevated = surfaceElevated;

  // Text hierarchy
  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
  static const Color onPrimary = Color(0xFF07131E);

  // Brand / Primary Action
  static const Color primary = Color(0xFF38BDF8);
  static const Color primaryStrong = Color(0xFF0EA5E9);
  static const Color primarySurface = Color(0x2438BDF8);
  static const Color primaryBorder = Color(0x6638BDF8);

  // Semantic: Success (Running / Granted / Active)
  static const Color success = Color(0xFF34D399);
  static const Color successSurface = Color(0x2434D399);
  static const Color successBorder = Color(0x6634D399);

  // Semantic: Warning (Paused / Fast Interval / Pending)
  static const Color warning = Color(0xFFFBBF24);
  static const Color warningSurface = Color(0x24FBBF24);
  static const Color warningBorder = Color(0x66FBBF24);

  // Semantic: Error / Danger (Error / Emergency Stop / Destructive)
  static const Color error = Color(0xFFF87171);
  static const Color errorSurface = Color(0x24F87171);
  static const Color errorBorder = Color(0x66F87171);

  // Semantic: Info (Picker feedback / Neutral notice)
  static const Color info = Color(0xFF60A5FA);
  static const Color infoSurface = Color(0x2460A5FA);
  static const Color infoBorder = Color(0x6660A5FA);

  // Semantic: Neutral / Stopped
  static const Color neutralSurface = Color(0x2494A3B8);
  static const Color neutralBorder = Color(0x4D94A3B8);

  static const SemanticTone primaryTone = SemanticTone(
    foreground: primary,
    surface: primarySurface,
    border: primaryBorder,
  );

  static const SemanticTone successTone = SemanticTone(
    foreground: success,
    surface: successSurface,
    border: successBorder,
  );

  static const SemanticTone warningTone = SemanticTone(
    foreground: warning,
    surface: warningSurface,
    border: warningBorder,
  );

  static const SemanticTone errorTone = SemanticTone(
    foreground: error,
    surface: errorSurface,
    border: errorBorder,
  );

  static const SemanticTone infoTone = SemanticTone(
    foreground: info,
    surface: infoSurface,
    border: infoBorder,
  );

  static const SemanticTone neutralTone = SemanticTone(
    foreground: textSecondary,
    surface: neutralSurface,
    border: neutralBorder,
  );
}
