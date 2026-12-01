import 'package:flutter/material.dart';

/// Color tokens and Material 3 theme definition for SpySense.
class SpySenseColors {
  SpySenseColors._();

  static const Color navyDeep = Color(0xFF050A18);
  static const Color navySurface = Color(0xFF0B132B);
  static const Color cardDark = Color(0xFF111C38);
  static const Color cardElevated = Color(0xFF172549);
  static const Color borderSubtle = Color(0xFF223461);

  static const Color electricBlue = Color(0xFF2979FF);
  static const Color cyanHighlight = Color(0xFF00E5FF);
  static const Color violetAccent = Color(0xFF7C3AED);
  static const Color violetSoft = Color(0xFFA78BFA);

  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  static const Color statusSuccess = Color(0xFF10B981);
  static const Color statusWarning = Color(0xFFF59E0B);
  static const Color statusAttention = Color(0xFFEF4444);
  static const Color statusNeutral = Color(0xFF38BDF8);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF16244D),
      Color(0xFF1D1B4B),
      Color(0xFF0F294A),
    ],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      electricBlue,
      cyanHighlight,
      violetAccent,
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
      onPrimary: Colors.white,
      primaryContainer: Color(0xFF132F66),
      onPrimaryContainer: Color(0xFFD8E6FF),
      secondary: SpySenseColors.cyanHighlight,
      onSecondary: Color(0xFF002026),
      secondaryContainer: Color(0xFF0D3648),
      onSecondaryContainer: Color(0xFFBDF7FF),
      tertiary: SpySenseColors.violetAccent,
      onTertiary: Colors.white,
      tertiaryContainer: Color(0xFF2B1C57),
      onTertiaryContainer: Color(0xFFE9DDFF),
      error: SpySenseColors.statusAttention,
      onError: Colors.white,
      surface: SpySenseColors.navySurface,
      onSurface: SpySenseColors.textPrimary,
      surfaceContainerHighest: SpySenseColors.cardElevated,
      onSurfaceVariant: SpySenseColors.textSecondary,
      outline: SpySenseColors.borderSubtle,
      outlineVariant: Color(0xFF1A284C),
      shadow: Colors.black,
      scrim: Colors.black87,
      inverseSurface: SpySenseColors.textPrimary,
      onInverseSurface: SpySenseColors.navyDeep,
      inversePrimary: SpySenseColors.electricBlue,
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
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SpySenseColors.cyanHighlight,
          side: const BorderSide(color: SpySenseColors.borderSubtle),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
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
