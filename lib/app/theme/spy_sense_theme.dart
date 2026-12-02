import 'package:flutter/material.dart';

/// Color tokens and Material 3 light theme definition for SpySense.
class SpySenseColors {
  SpySenseColors._();

  static const Color navyDeep = Color(0xFFF6F7F9);
  static const Color navySurface = Color(0xFFFFFFFF);
  static const Color cardDark = Color(0xFFFFFFFF);
  static const Color cardElevated = Color(0xFFEEF2F6);
  static const Color borderSubtle = Color(0xFFE2E8F0);

  static const Color electricBlue = Color(0xFF0F766E);
  static const Color cyanHighlight = Color(0xFF0D9488);
  static const Color violetAccent = Color(0xFF475569);
  static const Color violetSoft = Color(0xFF64748B);

  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);

  static const Color statusSuccess = Color(0xFF059669);
  static const Color statusWarning = Color(0xFFD97706);
  static const Color statusAttention = Color(0xFFDC2626);
  static const Color statusNeutral = Color(0xFF0284C7);

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFFFFFF),
      Color(0xFFF0FDFA),
    ],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      Color(0xFF0F766E),
      Color(0xFF0D9488),
    ],
  );
}

/// Configures a clean, airy daylight Material 3 theme for SpySense.
class SpySenseTheme {
  SpySenseTheme._();

  static ThemeData dark() => light();

  static ThemeData light() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: SpySenseColors.electricBlue,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFCCFBF1),
      onPrimaryContainer: Color(0xFF134E4A),
      secondary: SpySenseColors.cyanHighlight,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFD1FAE5),
      onSecondaryContainer: Color(0xFF064E3B),
      tertiary: SpySenseColors.violetAccent,
      onTertiary: Colors.white,
      tertiaryContainer: Color(0xFFE2E8F0),
      onTertiaryContainer: Color(0xFF1E293B),
      error: SpySenseColors.statusAttention,
      onError: Colors.white,
      surface: SpySenseColors.navySurface,
      onSurface: SpySenseColors.textPrimary,
      surfaceContainerHighest: SpySenseColors.cardElevated,
      onSurfaceVariant: SpySenseColors.textSecondary,
      outline: SpySenseColors.borderSubtle,
      outlineVariant: Color(0xFFE2E8F0),
      shadow: Color(0x140F172A),
      scrim: Colors.black54,
      inverseSurface: Color(0xFF0F172A),
      onInverseSurface: Colors.white,
      inversePrimary: Color(0xFF5EEAD4),
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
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
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: SpySenseColors.borderSubtle, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: SpySenseColors.electricBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: SpySenseColors.electricBlue,
          side: const BorderSide(color: SpySenseColors.borderSubtle),
          backgroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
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
