import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Centralized theme — modern, premium Light theme as primary.
class AppTheme {
  AppTheme._();

  // ── Brand palette ──────────────────────────────────────────────────────────
  static const Color primaryColor = Color(0xFF007AFF); // iOS Blue / Modern Blue
  static const Color primaryVariant = Color(0xFF0056B3);
  static const Color secondaryColor = Color(0xFF34C759); // Modern Green

  // Light Theme Colors
  static const Color backgroundLight = Color(0xFFF2F2F7); // Soft gray background
  static const Color surfaceLight = Colors.white;
  static const Color onSurfaceLight = Color(0xFF1C1C1E);
  static const Color onSurfaceMutedLight = Color(0xFF8E8E93);
  static const Color borderLight = Color(0xFFE5E5EA);

  // Dark Theme Colors (Optional support)
  static const Color backgroundDark = Color(0xFF000000);
  static const Color surfaceDark = Color(0xFF1C1C1E);
  static const Color onSurfaceDark = Color(0xFFFFFFFF);
  static const Color onSurfaceMutedDark = Color(0xFF98989D);
  static const Color borderDark = Color(0xFF38383A);

  static const Color successColor = Color(0xFF34C759);
  static const Color errorColor = Color(0xFFFF3B30);

  /// Neutral fill for chips, group avatars and secondary surfaces.
  /// Referenced across five screens but never actually declared, which is one
  /// of the errors that stopped the project compiling.
  static const Color surfaceVariant = Color(0xFFE9E9EB);

  // ── Bubble colors ──────────────────────────────────────────────────────────
  static const Color ownBubble = primaryColor;
  static const Color otherBubbleLight = Color(0xFFE9E9EB);
  static const Color otherBubbleDark = Color(0xFF2C2C2E);
  static const Color ownBubbleText = Colors.white;
  static const Color otherBubbleTextLight = Colors.black;
  static const Color otherBubbleTextDark = Colors.white;

  // ── Brightness-aware accessors ────────────────────────────────────────────
  //
  // The palette above is split into explicit *Light and *Dark constants, and
  // most of the UI reached for the Light ones directly. That renders white
  // bubbles, white sheets and near-black text on a black background whenever
  // the device is in dark mode. Prefer these helpers over the raw constants
  // anywhere a BuildContext is available.

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color background(BuildContext context) =>
      isDark(context) ? backgroundDark : backgroundLight;

  static Color surface(BuildContext context) =>
      isDark(context) ? surfaceDark : surfaceLight;

  static Color onSurface(BuildContext context) =>
      isDark(context) ? onSurfaceDark : onSurfaceLight;

  static Color onSurfaceMuted(BuildContext context) =>
      isDark(context) ? onSurfaceMutedDark : onSurfaceMutedLight;

  static Color border(BuildContext context) =>
      isDark(context) ? borderDark : borderLight;

  /// Bubble fill for messages received from the other party.
  static Color otherBubble(BuildContext context) =>
      isDark(context) ? otherBubbleDark : otherBubbleLight;

  /// Text colour inside [otherBubble].
  static Color otherBubbleText(BuildContext context) =>
      isDark(context) ? otherBubbleTextDark : otherBubbleTextLight;

  // ── Gradients ─────────────────────────────────────────────────────────────
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF007AFF), Color(0xFF00C6FF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // ── TextTheme ─────────────────────────────────────────────────────────────
  static TextTheme get _textTheme => GoogleFonts.interTextTheme(
        const TextTheme(
          displayLarge: TextStyle(
              fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -1.0),
          displayMedium: TextStyle(
              fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5),
          headlineMedium: TextStyle(
              fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.5),
          titleLarge: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: -0.2),
          titleMedium: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2),
          titleSmall: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0),
          bodyLarge: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w400, letterSpacing: 0),
          bodyMedium: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w400, letterSpacing: 0),
          bodySmall: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w400, letterSpacing: 0),
          labelSmall: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.5),
        ),
      );

  // ── Light ThemeData ────────────────────────────────────────────────────────
  static ThemeData get light => ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorScheme: const ColorScheme.light(
          primary: primaryColor,
          secondary: secondaryColor,
          surface: surfaceLight,
          error: errorColor,
          onPrimary: Colors.white,
          onSecondary: Colors.white,
          onSurface: onSurfaceLight,
          onError: Colors.white,
        ),
        scaffoldBackgroundColor: backgroundLight,
        textTheme: _textTheme.apply(
          bodyColor: onSurfaceLight,
          displayColor: onSurfaceLight,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: surfaceLight,
          foregroundColor: onSurfaceLight,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          iconTheme: const IconThemeData(color: primaryColor),
          titleTextStyle: GoogleFonts.inter(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: onSurfaceLight,
            letterSpacing: -0.5,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: backgroundLight,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: primaryColor, width: 1.5),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          hintStyle: const TextStyle(color: onSurfaceMutedLight),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryColor,
            foregroundColor: Colors.white,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            textStyle: GoogleFonts.inter(
                fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        dividerTheme: const DividerThemeData(
          color: borderLight,
          thickness: 1,
          space: 1,
        ),
      );

  // ── Dark ThemeData (Optional Support) ──────────────────────────────────────
  static ThemeData get dark => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(
          primary: primaryColor,
          secondary: secondaryColor,
          surface: surfaceDark,
          error: errorColor,
          onPrimary: Colors.white,
          onSecondary: Colors.black,
          onSurface: onSurfaceDark,
          onError: Colors.white,
        ),
        scaffoldBackgroundColor: backgroundDark,
        textTheme: _textTheme.apply(
          bodyColor: onSurfaceDark,
          displayColor: onSurfaceDark,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: surfaceDark,
          foregroundColor: onSurfaceDark,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          iconTheme: const IconThemeData(color: primaryColor),
          titleTextStyle: GoogleFonts.inter(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: onSurfaceDark,
            letterSpacing: -0.5,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surfaceDark,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: primaryColor, width: 1.5),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          hintStyle: const TextStyle(color: onSurfaceMutedDark),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryColor,
            foregroundColor: Colors.white,
            elevation: 0,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            textStyle: GoogleFonts.inter(
                fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        dividerTheme: const DividerThemeData(
          color: borderDark,
          thickness: 1,
          space: 1,
        ),
      );
}
