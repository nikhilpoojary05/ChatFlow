import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Centralized theme — modern, premium Light theme as primary.
class AppTheme {
  AppTheme._();

  // ── Brand palette — "Deep Current" ─────────────────────────────────────────
  //
  // The old palette was the iOS system blue on system greys: correct, and
  // completely anonymous. This one commits to a direction. Cool near-black
  // neutrals keep message content the only bright thing on screen, one
  // confident blue carries identity and action, and a single warm amber is
  // reserved for things that actually need the user — unread counts, missed
  // calls, offline warnings. Because nothing else in the app is warm, that one
  // colour does most of the hierarchy work on its own.

  static const Color primaryColor = Color(0xFF2E7CF6);
  static const Color primaryVariant = Color(0xFF1B5FD0);
  static const Color primaryBright = Color(0xFF22D3EE); // gradient terminus
  static const Color secondaryColor = Color(0xFF22D3EE);

  // ── Accents ────────────────────────────────────────────────────────────
  //
  // Settings rows, attachment types and group avatars need to be
  // distinguishable at a glance, which is a legitimate use for colour. They
  // were reaching for raw Material swatches (Colors.blue, Colors.teal,
  // Colors.blueGrey), which are tuned for a different palette entirely and
  // looked muddy against these neutrals. These six are pitched at a matching
  // saturation and lightness, so a screen full of them reads as one family
  // rather than a paint chart.
  static const Color accentViolet = Color(0xFF8B5CF6);
  static const Color accentTeal = Color(0xFF14B8A6);
  static const Color accentRose = Color(0xFFF43F7E);
  static const Color accentLime = Color(0xFF84CC16);
  static const Color accentIndigo = Color(0xFF6366F1);
  static const Color accentCoral = Color(0xFFFB7185);

  /// Reserved for things awaiting the user. Never decorative.
  static const Color attentionColor = Color(0xFFFFB020);

  // Light Theme Colors
  static const Color backgroundLight = Color(0xFFF4F6FA);
  static const Color surfaceLight = Colors.white;
  static const Color onSurfaceLight = Color(0xFF10141A);
  static const Color onSurfaceMutedLight = Color(0xFF6B7787);
  static const Color borderLight = Color(0xFFE2E7EF);

  // Dark Theme Colors
  static const Color backgroundDark = Color(0xFF0A0C10);
  static const Color surfaceDark = Color(0xFF12161C);
  static const Color onSurfaceDark = Color(0xFFF2F5F8);
  static const Color onSurfaceMutedDark = Color(0xFF8A94A3);
  static const Color borderDark = Color(0xFF242A33);

  static const Color successColor = Color(0xFF22C55E);
  static const Color errorColor = Color(0xFFF0475A);

  /// Neutral fill for chips, group avatars and secondary surfaces.
  static const Color surfaceVariant = Color(0xFFE7ECF4);
  static const Color surfaceVariantDark = Color(0xFF1A1F27);

  // ── Bubble colors ──────────────────────────────────────────────────────────
  static const Color ownBubble = primaryColor;
  static const Color otherBubbleLight = Color(0xFFEAEFF7);
  static const Color otherBubbleDark = Color(0xFF232B36);
  static const Color ownBubbleText = Colors.white;
  static const Color otherBubbleTextLight = Color(0xFF10141A);
  static const Color otherBubbleTextDark = Color(0xFFF2F5F8);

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

  /// Neutral fill that follows the active theme.
  static Color variant(BuildContext context) =>
      isDark(context) ? surfaceVariantDark : surfaceVariant;

  /// Bubble fill for messages received from the other party.
  static Color otherBubble(BuildContext context) =>
      isDark(context) ? otherBubbleDark : otherBubbleLight;

  /// Text colour inside [otherBubble].
  static Color otherBubbleText(BuildContext context) =>
      isDark(context) ? otherBubbleTextDark : otherBubbleTextLight;

  // ── Gradients ─────────────────────────────────────────────────────────────
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryColor, primaryBright],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Deeper variant for large fills — profile headers, call backdrops — where
  /// the bubble gradient would be too bright across a whole band.
  static const LinearGradient headerGradient = LinearGradient(
    colors: [Color(0xFF1B5FD0), primaryColor, primaryBright],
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
          // Was missing, so anything asking for it silently got Material's
          // 36px/regular default instead of a size from this scale.
          displaySmall: TextStyle(
              fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -0.5),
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
