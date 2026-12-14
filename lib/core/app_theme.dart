import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Centralized glassmorphism design tokens, palettes, radii, blurs, and shadows.
class AppTheme {
  // Core gradient mesh colors (dark mode)
  static const Color meshIndigo = Color(0xFF1A237E);
  static const Color meshViolet = Color(0xFF5E35B1);
  static const Color meshTeal = Color(0xFF00ACC1);

  // Light glass mesh colors
  static const Color lightMeshIndigo = Color(0xFFDCE3FF);
  static const Color lightMeshViolet = Color(0xFFE9E0FF);
  static const Color lightMeshTeal = Color(0xFFD2F3F7);

  // Accent & semantic colors
  static const Color primaryAmber = Color(0xFFFFB300);
  static const Color primaryAmberDeep = Color(0xFFFF8F00);
  static const Color infoTeal = Color(0xFF26C6DA);
  static const Color successGreen = Color(0xFF4ADE80);
  static const Color successGreenDark = Color(0xFF16A34A);
  static const Color errorCoral = Color(0xFFFF6E40);
  static const Color dangerRed = Color(0xFFEF4444);
  static const Color warningAmber = Color(0xFFF59E0B);

  // Radii & spacing
  static const double radiusCard = 24.0;
  static const double radiusInput = 16.0;
  static const double radiusChip = 30.0;
  static const double blurSigma = 20.0;
  static const double blurSigmaLight = 18.0;

  static const Duration motionDuration = Duration(milliseconds: 250);
  static const Curve motionCurve = Curves.easeOut;

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  // Text colors tuned for WCAG AA over frosted blur
  static Color textPrimary(BuildContext context) =>
      isDark(context) ? Colors.white : const Color(0xFF0F172A);

  static Color textSecondary(BuildContext context) =>
      isDark(context) ? Colors.white70 : const Color(0xFF334155);

  static Color textMuted(BuildContext context) => isDark(context)
      ? Colors.white.withValues(alpha: 0.56)
      : const Color(0xFF64748B);

  // Glass surface fills & borders
  static Color glassFill(BuildContext context, {double opacity = 0.14}) =>
      isDark(context)
          ? Colors.white.withValues(alpha: opacity)
          : Colors.white.withValues(alpha: (opacity + 0.50).clamp(0.55, 0.85));

  static Color glassTintLayer(BuildContext context) => isDark(context)
      ? const Color(0xFF0B1026).withValues(alpha: 0.34)
      : Colors.white.withValues(alpha: 0.24);

  static Color glassBorder(BuildContext context) => isDark(context)
      ? Colors.white.withValues(alpha: 0.25)
      : Colors.white.withValues(alpha: 0.78);

  static LinearGradient glassHighlightGradient(
    BuildContext context, {
    double opacity = 0.15,
  }) {
    final dark = isDark(context);
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: dark
          ? [
              Colors.white.withValues(alpha: opacity + 0.06),
              Colors.white.withValues(alpha: opacity * 0.65),
            ]
          : [
              Colors.white.withValues(alpha: 0.82),
              Colors.white.withValues(alpha: 0.56),
            ],
    );
  }

  static List<BoxShadow> glassShadow(BuildContext context) => [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark(context) ? 0.15 : 0.08),
          blurRadius: 30,
          offset: const Offset(0, 10),
        ),
      ];

  static Color statusColor(String status) {
    return switch (status) {
      'Draft' => const Color(0xFF94A3B8),
      'Pending Approval' => warningAmber,
      'Approved' => infoTeal,
      'Ordered' => const Color(0xFF60A5FA),
      'Partially Received' => primaryAmber,
      'Received' || 'Active' => successGreen,
      'Cancelled' || 'Rejected' || 'Disabled' => errorCoral,
      'Pending' => warningAmber,
      _ => infoTeal,
    };
  }

  static TextTheme _textTheme(Brightness brightness) {
    final base = brightness == Brightness.dark
        ? ThemeData.dark().textTheme
        : ThemeData.light().textTheme;
    final inter = base.apply(fontFamily: GoogleFonts.inter().fontFamily);
    final primaryColor =
        brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A);
    final secondaryColor = brightness == Brightness.dark
        ? Colors.white70
        : const Color(0xFF334155);

    return inter.copyWith(
      headlineLarge: inter.headlineLarge?.copyWith(
        color: primaryColor,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      headlineMedium: inter.headlineMedium?.copyWith(
        color: primaryColor,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
      headlineSmall: inter.headlineSmall?.copyWith(
        color: primaryColor,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: inter.titleLarge?.copyWith(
        color: primaryColor,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: inter.titleMedium?.copyWith(
        color: primaryColor,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: inter.bodyLarge?.copyWith(color: primaryColor),
      bodyMedium: inter.bodyMedium?.copyWith(color: secondaryColor),
      bodySmall: inter.bodySmall?.copyWith(color: secondaryColor),
    );
  }

  static ThemeData buildTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: meshIndigo,
      primary: primaryAmber,
      onPrimary: const Color(0xFF1A1400),
      secondary: infoTeal,
      onSecondary: const Color(0xFF001F24),
      error: errorCoral,
      brightness: brightness,
    );

    final textTheme = _textTheme(brightness);
    final fieldFill = dark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.white.withValues(alpha: 0.70);
    final fieldBorder = BorderSide(
      color: dark
          ? Colors.white.withValues(alpha: 0.24)
          : Colors.white.withValues(alpha: 0.85),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: dark ? Colors.white : const Color(0xFF0F172A),
      ),
      iconTheme: IconThemeData(
        color: dark ? Colors.white : const Color(0xFF0F172A),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fieldFill,
        labelStyle: TextStyle(
          color: dark ? Colors.white70 : const Color(0xFF334155),
          fontWeight: FontWeight.w500,
        ),
        floatingLabelStyle: TextStyle(
          color: dark ? primaryAmber : meshIndigo,
          fontWeight: FontWeight.w600,
        ),
        hintStyle: TextStyle(
          color: dark
              ? Colors.white.withValues(alpha: 0.45)
              : const Color(0xFF64748B),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: fieldBorder,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: fieldBorder,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: BorderSide(
            color: dark ? primaryAmber : meshIndigo,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: const BorderSide(color: errorCoral, width: 1.4),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusInput),
          borderSide: const BorderSide(color: errorCoral, width: 1.8),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dark
            ? const Color(0xFF1A2246).withValues(alpha: 0.90)
            : Colors.white.withValues(alpha: 0.92),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.25)
                : Colors.white.withValues(alpha: 0.90),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: dark
            ? const Color(0xFF1E274E).withValues(alpha: 0.95)
            : Colors.white.withValues(alpha: 0.95),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.24)
                : Colors.white,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dark
            ? const Color(0xFF182042).withValues(alpha: 0.94)
            : Colors.white.withValues(alpha: 0.94),
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: dark
            ? Colors.white.withValues(alpha: 0.16)
            : const Color(0xFF94A3B8).withValues(alpha: 0.28),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryAmber;
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(const Color(0xFF1A1400)),
        side: BorderSide(
          color: dark ? Colors.white70 : const Color(0xFF475569),
          width: 1.6,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryAmber;
          return dark ? Colors.white70 : const Color(0xFF64748B);
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primaryAmber.withValues(alpha: 0.38);
          }
          return dark
              ? Colors.white.withValues(alpha: 0.14)
              : const Color(0xFFCBD5E1);
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryAmber,
          foregroundColor: const Color(0xFF1A1400),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusInput),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: dark ? Colors.white : const Color(0xFF0F172A),
          minimumSize: const Size(0, 48),
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.28)
                : const Color(0xFF94A3B8),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusInput),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
