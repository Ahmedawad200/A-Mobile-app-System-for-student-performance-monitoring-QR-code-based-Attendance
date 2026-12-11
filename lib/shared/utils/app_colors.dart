import 'package:flutter/material.dart';

/// Modern gradient color scheme for the app
class AppColors {
  AppColors._();

  // Primary Blue Gradient
  static const Color primaryBlue = Color(0xFF3B82F6); // Modern blue
  static const Color primaryBlueDark = Color(0xFF2563EB);
  static const Color primaryBlueLight = Color(0xFF60A5FA);

  // Secondary Blue Gradient (changed from orange to blue)
  static const Color secondaryBlue = Color(0xFF0EA5E9); // Sky blue
  static const Color secondaryBlueDark = Color(0xFF0284C7);
  static const Color secondaryBlueLight = Color(0xFF38BDF8);

  // Keep legacy orange reference for backward compatibility
  static const Color secondaryOrange = Color(0xFF0EA5E9); // Now maps to blue

  // Tertiary Black/Gray
  static const Color tertiaryBlack = Color(0xFF1F2937);
  static const Color tertiaryGray = Color(0xFF374151);
  static const Color tertiaryLightGray = Color(0xFF6B7280);

  // Accent Colors
  static const Color accentPurple = Color(0xFF8B5CF6);
  static const Color accentCyan = Color(0xFF06B6D4);
  static const Color accentGreen = Color(0xFF10B981);
  static const Color accentRed = Color(0xFFEF4444);

  // ── Dashboard / Scores Chart premium colors (blue gradient + red) ──
  /// Primary blue for current score badges and progress
  static const Color primary = Color(0xFF4F8EF7);

  /// Blue for predicted score (same family as primary)
  static const Color predicted = Color(0xFF0EA5E9);

  /// Red for low scores
  static const Color dangerScore = Color(0xFFF87171);

  /// Green for high scores
  static const Color successScore = Color(0xFF34D399);

  // Modern dark background system (for Scores Chart / dashboard)
  /// Deep blue-black base for dark dashboard (professional, easy on eyes)
  static const Color bgDark = Color(0xFF060B14);

  /// Slightly lighter layer for main cards
  static const Color bgCard = Color(0xFF0D1321);
  static const Color bgSurface = Color(0xFF151D2E);

  /// Elevated surfaces (stats, chart containers) — clear hierarchy
  static const Color bgSurfaceElevated = Color(0xFF1A2438);

  // Dashboard text (dark mode) — high contrast, professional
  static const Color textPrimaryDark = Color(0xFFF0F4F8);
  static const Color textMutedDark = Color(0xFF8B9BB0);
  static const Color textCodeDark = Color(0xFF7DD3FC);

  // Dashboard borders (dark mode) — visible but not harsh
  static const Color borderSubtle = Color(0x1AFFFFFF);
  static const Color borderDark = Color(0x28FFFFFF);

  /// Blue-tinted border for cards and accents (slightly stronger for clarity)
  static const Color borderDarkBlue = Color(0x283B82F6);

  /// Optional stronger blue border for focus states
  static const Color borderDarkBlueStrong = Color(0x353B82F6);

  // Dashboard gradients (all blue gradient for predicted/progress)
  static const LinearGradient progressGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF3B82F6), Color(0xFF0EA5E9)],
  );
  static const LinearGradient dangerGradient = LinearGradient(
    colors: [Color(0xFFF87171), Color(0xFFEC4899)],
  );

  /// Blue gradient for predicted badge and progress bar predicted segment
  static const LinearGradient predictedBadgeGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2563EB), Color(0xFF0EA5E9)],
  );

  /// Subtle dark dashboard background gradient (top to bottom)
  static const LinearGradient darkBgGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFF0A1020),
      Color(0xFF060B14),
    ],
  );
  static const LinearGradient cardGlowGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x0F4F8EF7), Color(0x00000000)],
  );

  // Background Colors
  static const Color backgroundLight = Color(0xFFF8FAFC);
  static const Color backgroundWhite = Color(0xFFFFFFFF);
  static const Color surfaceLight = Color(0xFFF1F5F9);

  /// Semantic dashboard colors (for modern UI guides)
  /// Very light grey app background (instead of pure white).
  static const Color background = Color(0xFFF8F9FA);

  /// Default card background.
  static const Color cardBackground = Colors.white;

  /// Text colors
  static const Color textPrimary = Color(0xFF2D3748);
  static const Color textSecondary = Color(0xFF718096);

  /// Status colors (soft & modern)
  static const Color success = Color(0xFF48BB78); // Soft Green
  static const Color warning = Color(0xFFECC94B); // Soft Yellow
  static const Color danger = Color(0xFFF56565); // Soft Red
  static const Color info = Color(0xFF4299E1); // Soft Blue

  /// Offline mode (professional amber/yellow)
  static const Color offlineAmber = Color(0xFFD97706); // Amber-600
  static const Color offlineAmberLight = Color(0xFFFEF3C7); // Amber-100
  static const Color offlineAmberDark = Color(0xFFB45309); // Amber-700

  /// Offline badge/banner: light yellow background + vibrant orange text/icon/border
  static const Color offlineYellowLight =
      Color(0xFFFFF9C4); // Pale yellow background
  static const Color offlineOrange =
      Color(0xFFEF6C00); // Vibrant orange (icon, text, border)
  static const Color offlineYellow = Color(0xFFEF6C00); // Alias for border
  static const Color offlineYellowDark =
      Color(0xFFEF6C00); // Alias for badge foreground

  // Gradient Definitions
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primaryBlue, primaryBlueDark],
  );

  static const LinearGradient secondaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [secondaryBlue, secondaryBlueDark],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentPurple, accentCyan],
  );

  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [backgroundLight, surfaceLight],
  );

  // Animated Gradient (for dynamic backgrounds)
  static List<Color> get animatedGradientColors => [
        primaryBlue.withOpacity(0.1),
        secondaryOrange.withOpacity(0.1),
        accentPurple.withOpacity(0.1),
        accentCyan.withOpacity(0.1),
      ];
}
