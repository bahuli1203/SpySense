import 'package:flutter/material.dart';

/// Color tokens and Material 3 theme definition for SpySense.
class SpySenseColors {
  SpySenseColors._();

  static const Color navyDeep = Color(0xFF0B0D11);
  static const Color navySurface = Color(0xFF12151C);
  static const Color cardDark = Color(0xFF161A23);
  static const Color cardElevated = Color(0xFF1E232F);
  static const Color borderSubtle = Color(0xFF262C3A);

  static const Color electricBlue = Color(0xFFF3F4F6);
  static const Color cyanHighlight = Color(0xFF10B981);
  static const Color violetAccent = Color(0xFF9CA3AF);
  static const Color violetSoft = Color(0xFFCBD5E1);

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF9CA3AF);
  static const Color textMuted = Color(0xFF6B7280);

  static const Color statusSuccess = Color(0xFF10B981);
  static const Color statusWarning = Color(0xFFF59E0B);
  static const Color statusAttention = Color(0xFFEF4444);
  static const Color statusNeutral = Color(0xFF94A3B8);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF181C26),
      Color(0xFF141821),
    ],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      Color(0xFFF8FAFC),
      Color(0xFFD1D5DB),
    ],
  );
}

/// Configures the dark cybersecurity-inspired Material 3 theme for SpySense.
class SpySenseTheme {
  SpySenseTheme._();

  static ThemeData dark() {
    const colorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: SpySenseColors.electricBlue,
      onPrimary: Color(0xFF0B0D11),
      primaryContainer: Color(0xFF222736),
      onPrimaryContainer: Color(0xFFF3F4F6),
      secondary: SpySenseColors.cyanHighlight,
      onSecondary: Color(0xFF052E16),
      secondaryContainer: Color(0xFF132A22),
      onSecondaryContainer: Color(0xFFD1FAE5),
      tertiary: SpySenseColors.violetAccent,
      onTertiary: Color(0xFF0B0D11),
      tertiaryContainer: Color(0xFF1F2430),
      onTertiaryContainer: Color(0xFFE5E7EB),
      error: SpySenseColors.statusAttention,
      onError: Colors.white,
      surface: SpySenseColors.navySurface,
      onSurface: SpySenseColors.textPrimary,
      surfaceContainerHighest: SpySenseColors.cardElevated,
      onSurfaceVariant: SpySenseColors.textSecondary,
      outline: SpySenseColors.borderSubtle,
      outlineVariant: Color(0xFF1E232E),
      shadow: Colors.black,
      scrim: Colors.black87,
      inverseSurface: SpySenseColors.textPrimary,
      onInverseSurface: SpySenseColors.navyDeep,
      inversePrimary: SpySenseColors.navyDeep,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: SpySenseColors.navyDeep,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: SpySenseColors.navyDeep,
        foregroundColor: SpySenseColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: SpySenseColors.cardDark,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: SpySenseColors.borderSubtle, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SpySenseColors.electricBlue,
          foregroundColor: const Color(0xFF0B0D11),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SpySenseColors.textPrimary,
          side: const BorderSide(color: SpySenseColors.borderSubtle),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textTheme: base.textTheme.copyWith(
        headlineMedium: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: SpySenseColors.textPrimary,
        ),
        titleLarge: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: SpySenseColors.textPrimary,
        ),
        titleMedium: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: SpySenseColors.textPrimary,
        ),
        bodyMedium: const TextStyle(
          fontSize: 14,
          height: 1.45,
          color: SpySenseColors.textSecondary,
        ),
        bodySmall: const TextStyle(
          fontSize: 12,
          height: 1.4,
          color: SpySenseColors.textMuted,
        ),
      ),
    );
  }
}
