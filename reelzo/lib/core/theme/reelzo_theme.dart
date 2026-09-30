import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

/// Reelzo design system — Dark Premium.
/// Cinematic near-black surfaces, violet→pink brand gradient,
/// glassmorphism, 20-24px radii, tight Inter typography.
class ReelzoTheme {
  ReelzoTheme._();

  static const String fontFamily = 'Inter';

  // ── Radii ────────────────────────────────────────────────────────────
  static const rSm = 10.0;
  static const rMd = 14.0;
  static const rLg = 20.0;
  static const rXl = 26.0;

  // ── Durations ────────────────────────────────────────────────────────
  static const fast = Duration(milliseconds: 180);
  static const normal = Duration(milliseconds: 280);
  static const slow = Duration(milliseconds: 450);

  // ── Dark (default) ───────────────────────────────────────────────────
  static ThemeData get dark {
    const bg = RzColors.background;
    const scheme = ColorScheme.dark(
      primary: RzColors.brandViolet,
      secondary: RzColors.brandPink,
      surface: RzColors.surface,
      error: RzColors.danger,
      onPrimary: Colors.white,
      onSurface: RzColors.textPrimary,
    );

    final base = ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.adaptivePlatformDensity,
    );

    return base.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: RzColors.textPrimary,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: RzColors.textPrimary),
      ),
      textTheme: _textTheme(RzColors.textPrimary, RzColors.textSecondary),
      dividerTheme:
          const DividerThemeData(color: RzColors.stroke, thickness: 1, space: 1),
      iconTheme: const IconThemeData(color: RzColors.textPrimary, size: 24),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: RzColors.backgroundElev,
        modalBackgroundColor: RzColors.backgroundElev,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(rXl)),
        ),
        showDragHandle: true,
        dragHandleColor: RzColors.textTertiary,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: RzColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(rLg)),
        ),
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: RzColors.textPrimary,
        ),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14,
          color: RzColors.textSecondary,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: RzColors.surfaceHigh,
        contentTextStyle: const TextStyle(
          fontFamily: fontFamily,
          color: RzColors.textPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rMd),
          side: const BorderSide(color: RzColors.stroke),
        ),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: RzColors.surface,
        indicatorColor: Colors.transparent,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: RzColors.textPrimary,
        unselectedLabelColor: RzColors.textSecondary,
        indicatorColor: RzColors.accent,
        labelStyle: TextStyle(
            fontFamily: fontFamily, fontWeight: FontWeight.w700, fontSize: 13.5),
        unselectedLabelStyle: TextStyle(
            fontFamily: fontFamily, fontWeight: FontWeight.w500, fontSize: 13.5),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? RzColors.brandPink
              : RzColors.surfaceHigh,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? RzColors.brandViolet
              : Colors.transparent,
        ),
        side: const BorderSide(color: RzColors.textTertiary, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: RzColors.brandPink,
        inactiveTrackColor: RzColors.surfaceHigh,
        thumbColor: Colors.white,
        overlayColor: Color(0x33EC4899),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: RzColors.brandPink,
        linearTrackColor: RzColors.surfaceHigh,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: RzColors.surface,
        side: const BorderSide(color: RzColors.stroke),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
        labelStyle: const TextStyle(
            fontFamily: fontFamily, fontSize: 12.5, color: RzColors.textPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: RzColors.surface,
        hintStyle: const TextStyle(color: RzColors.textTertiary, fontSize: 14),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: const BorderSide(color: RzColors.stroke),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: const BorderSide(color: RzColors.brandViolet, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: const BorderSide(color: RzColors.danger),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: RzColors.textSecondary,
        titleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
          color: RzColors.textPrimary,
        ),
        subtitleTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontSize: 12.5,
          color: RzColors.textSecondary,
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: _FadeThroughTransition(),
        TargetPlatform.iOS: _FadeThroughTransition(),
      }),
    );
  }

  // ── Light fallback ───────────────────────────────────────────────────
  static ThemeData get light {
    const scheme = ColorScheme.light(
      primary: Color(0xFF7C3AED),
      secondary: Color(0xFFDB2777),
      surface: RzColors.lightSurface,
      error: Color(0xFFDC2626),
    );
    final base = dark.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: RzColors.lightBackground,
      appBarTheme: dark.appBarTheme.copyWith(
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: dark.appBarTheme.titleTextStyle
            ?.copyWith(color: RzColors.lightText),
        iconTheme: const IconThemeData(color: RzColors.lightText),
      ),
      iconTheme: const IconThemeData(color: RzColors.lightText),
      dividerTheme: const DividerThemeData(color: RzColors.lightStroke),
      textTheme: _textTheme(RzColors.lightText, RzColors.lightTextSecondary),
      tabBarTheme: dark.tabBarTheme.copyWith(
        labelColor: RzColors.lightText,
        unselectedLabelColor: RzColors.lightTextSecondary,
      ),
      snackBarTheme: dark.snackBarTheme.copyWith(
        backgroundColor: const Color(0xFF1B1B26),
        contentTextStyle: const TextStyle(
            fontFamily: fontFamily, color: Colors.white, fontSize: 13.5),
      ),
      inputDecorationTheme: dark.inputDecorationTheme.copyWith(
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(rMd),
          borderSide: const BorderSide(color: RzColors.lightStroke),
        ),
      ),
      chipTheme: dark.chipTheme.copyWith(
        backgroundColor: Colors.white,
        labelStyle: dark.chipTheme.labelStyle
            ?.copyWith(color: RzColors.lightText),
      ),
      dialogTheme: dark.dialogTheme.copyWith(
        backgroundColor: Colors.white,
        titleTextStyle: (dark.dialogTheme.titleTextStyle as TextStyle?)
            ?.copyWith(color: RzColors.lightText),
        contentTextStyle: (dark.dialogTheme.contentTextStyle as TextStyle?)
            ?.copyWith(color: RzColors.lightTextSecondary),
      ),
      bottomSheetTheme: dark.bottomSheetTheme.copyWith(
        backgroundColor: Colors.white,
        modalBackgroundColor: Colors.white,
      ),
    );
    return base;
  }

  static TextTheme _textTheme(Color primary, Color secondary) {
    const f = fontFamily;
    return TextTheme(
      displaySmall: TextStyle(
          fontFamily: f,
          fontSize: 34,
          fontWeight: FontWeight.w800,
          color: primary,
          letterSpacing: -1.2),
      headlineLarge: TextStyle(
          fontFamily: f,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          color: primary,
          letterSpacing: -0.8),
      headlineMedium: TextStyle(
          fontFamily: f,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: primary,
          letterSpacing: -0.5),
      headlineSmall: TextStyle(
          fontFamily: f,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: primary,
          letterSpacing: -0.3),
      titleLarge: TextStyle(
          fontFamily: f,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: primary,
          letterSpacing: -0.2),
      titleMedium: TextStyle(
          fontFamily: f,
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: primary),
      titleSmall: TextStyle(
          fontFamily: f,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: primary),
      bodyLarge: TextStyle(
          fontFamily: f, fontSize: 15, color: primary, height: 1.45),
      bodyMedium: TextStyle(
          fontFamily: f, fontSize: 13.5, color: primary, height: 1.42),
      bodySmall: TextStyle(
          fontFamily: f, fontSize: 12, color: secondary, height: 1.38),
      labelLarge: TextStyle(
          fontFamily: f,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: primary,
          letterSpacing: 0.1),
      labelMedium: TextStyle(
          fontFamily: f,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: secondary),
      labelSmall: TextStyle(
          fontFamily: f,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: secondary,
          letterSpacing: 0.4),
    );
  }
}

/// Smooth iOS-style fade+slide shared-axis transition.
class _FadeThroughTransition extends PageTransitionsBuilder {
  const _FadeThroughTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved =
        CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.02), end: Offset.zero)
            .animate(curved),
        child: child,
      ),
    );
  }
}

/// Short-name alias for static design tokens (RzTheme.rLg etc.).
class RzTheme {
  static const String fontFamily = ReelzoTheme.fontFamily;
  static const double rSm = ReelzoTheme.rSm;
  static const double rMd = ReelzoTheme.rMd;
  static const double rLg = ReelzoTheme.rLg;
  static const double rXl = ReelzoTheme.rXl;
  static const Duration fast = ReelzoTheme.fast;
  static const Duration normal = ReelzoTheme.normal;
  static const Duration slow = ReelzoTheme.slow;
}
