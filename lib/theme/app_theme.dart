// lib/theme/app_theme.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Clean, minimal design system for STEAMflow.
/// Soft dark background, single primary accent, no visual clutter.
class AppTheme {
  // ═══════════════════════════════════════════════════════════════════
  // COLOR PALETTE — Soft dark, one accent
  // ═══════════════════════════════════════════════════════════════════

  /// Background — soft black
  static const surfaceColor = Color(0xFF0F0F0F);
  /// Cards and surfaces — one step up
  static const cardColor = Color(0xFF18181B);
  static const cardElevated = Color(0xFF1F1F23);
  /// Borders — barely visible
  static const cardBorder = Color(0x0DFFFFFF);

  /// Primary — clear blue (buttons, links, focus)
  static const primaryColor = Color(0xFF5B8FF9);
  static const primaryLight = Color(0xFF7BA5FA);
  static const primaryDark = Color(0xFF4A7ADB);
  /// Accents — actual colors for tiles, badges, states
  static const accentBlue = Color(0xFF5B8FF9);
  static const accentPurple = Color(0xFF9D7BF2);
  static const accentYellow = Color(0xFFFBBF24);
  static const accentOrange = Color(0xFFFB923C);
  static const accentGreen = Color(0xFF34D399);
  static const accentPink = Color(0xFFF472B6);
  static const accentRed = Color(0xFFF87171);

  /// Text
  static const textPrimary = Color(0xFFFAFAFA);
  static const textSecondary = Color(0xFFA1A1AA);
  static const textTertiary = Color(0xFF71717A);

  /// Semantic
  static const successColor = Color(0xFF34D399);
  static const warningColor = Color(0xFFFBBF24);
  static const errorColor = Color(0xFFF87171);
  static const infoColor = Color(0xFF5B8FF9);

  // ═══════════════════════════════════════════════════════════════════
  // ANIMATION
  // ═══════════════════════════════════════════════════════════════════

  static const Duration fastAnimation = Duration(milliseconds: 200);
  static const Duration normalAnimation = Duration(milliseconds: 280);
  static const Duration slowAnimation = Duration(milliseconds: 360);
  static const Duration pageTransition = Duration(milliseconds: 320);

  static const Curve smoothCurve = Curves.easeOutCubic;
  static const Curve snappyCurve = Curves.easeOut;
  static const Curve bouncyCurve = Curves.easeOutBack;
  static const Curve entranceCurve = Curves.easeOutCubic;

  static const double pressedScale = 0.98;

  // ═══════════════════════════════════════════════════════════════════
  // SPACING (8pt grid)
  // ═══════════════════════════════════════════════════════════════════

  static const double spacing4 = 4.0;
  static const double spacing8 = 8.0;
  static const double spacing12 = 12.0;
  static const double spacing16 = 16.0;
  static const double spacing20 = 20.0;
  static const double spacing24 = 24.0;
  static const double spacing32 = 32.0;
  static const double spacing40 = 40.0;
  static const double spacing48 = 48.0;
  static const double spacing64 = 64.0;

  // ═══════════════════════════════════════════════════════════════════
  // RADIUS — Softer, friendlier
  // ═══════════════════════════════════════════════════════════════════

  static const double radiusSmall = 12.0;
  static const double radiusMedium = 16.0;
  static const double radiusLarge = 22.0;
  static const double radiusXLarge = 28.0;
  static const double radiusFull = 999.0;

  // ═══════════════════════════════════════════════════════════════════
  // TYPOGRAPHY — Clear hierarchy, calm weights
  // ═══════════════════════════════════════════════════════════════════

  static const TextStyle displayLarge = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.5,
    height: 1.2,
    color: textPrimary,
  );

  static const TextStyle displayMedium = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    height: 1.25,
    color: textPrimary,
  );

  static const TextStyle headlineLarge = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    height: 1.3,
    color: textPrimary,
  );

  static const TextStyle headlineMedium = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.35,
    color: textPrimary,
  );

  static const TextStyle headlineSmall = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.4,
    color: textPrimary,
  );

  static const TextStyle bodyLarge = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.5,
    color: textPrimary,
  );

  static const TextStyle bodyMedium = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.5,
    color: textPrimary,
  );

  static const TextStyle bodySmall = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.45,
    color: textSecondary,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.2,
    height: 1.35,
    color: textSecondary,
  );

  // ═══════════════════════════════════════════════════════════════════
  // THEME DATA
  // ═══════════════════════════════════════════════════════════════════

  static ThemeData build() {
    final colorScheme = ColorScheme.dark(
      primary: primaryColor,
      secondary: primaryLight,
      surface: cardColor,
      error: errorColor,
      onPrimary: Colors.white,
      onSecondary: Colors.white,
      onSurface: textPrimary,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surfaceColor,
      fontFamily: 'LeagueSpartan',
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _SmoothPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: _SmoothPageTransitionsBuilder(),
          TargetPlatform.macOS: _SmoothPageTransitionsBuilder(),
          TargetPlatform.linux: _SmoothPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
        ),
        titleTextStyle: headlineLarge,
        iconTheme: const IconThemeData(color: textPrimary, size: 24),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLarge),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMedium),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardColor,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: BorderSide(color: cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: BorderSide(color: cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMedium),
          borderSide: const BorderSide(color: primaryColor, width: 1.5),
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════
  // DECORATIONS — Minimal: no heavy borders, soft shadow only
  // ═══════════════════════════════════════════════════════════════════

  static BoxDecoration cardDecoration({
    Color? color,
    double borderRadius = radiusLarge,
  }) {
    return BoxDecoration(
      color: color ?? cardColor,
      borderRadius: BorderRadius.circular(borderRadius),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.2),
          blurRadius: 12,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  static List<BoxShadow> cardShadow({Color? tint}) {
    return [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.18),
        blurRadius: 12,
        offset: const Offset(0, 2),
      ),
      if (tint != null)
        BoxShadow(
          color: tint.withValues(alpha: 0.04),
          blurRadius: 8,
          offset: const Offset(0, 1),
        ),
    ];
  }

  static List<BoxShadow> softShadow({Color? color}) {
    return [
      BoxShadow(
        color: (color ?? primaryColor).withValues(alpha: 0.08),
        blurRadius: 20,
        offset: const Offset(0, 4),
      ),
    ];
  }

  static const double bottomNavHeight = 72.0;
  static const EdgeInsets screenPadding = EdgeInsets.all(20);
  static const EdgeInsets cardPadding = EdgeInsets.all(20);

  /// For onboarding / legacy — single gradient
  static final LinearGradient primaryGradient = LinearGradient(
    colors: [primaryColor, accentPurple],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class _SmoothPageTransitionsBuilder extends PageTransitionsBuilder {
  const _SmoothPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final opacity = Tween<double>(begin: 0, end: 1).animate(curved);
    final slide = Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(curved);
    return FadeTransition(
      opacity: opacity,
      child: SlideTransition(position: slide, child: child),
    );
  }
}
