import 'package:flutter/material.dart';

/// Reelzo Dark Premium palette.
class RzColors {
  RzColors._();

  // Core surfaces (dark)
  static const background = Color(0xFF07070D);
  static const backgroundElev = Color(0xFF0B0B14);
  static const surface = Color(0xFF10101B);
  static const surfaceHigh = Color(0xFF161624);
  static const stroke = Color(0x14FFFFFF); // 8% white hairline

  // Brand gradient
  static const brandViolet = Color(0xFF8B5CF6);
  static const brandPink = Color(0xFFEC4899);
  static const brandAmber = Color(0xFFF59E0B);
  static const accent = Color(0xFFA78BFA);
  static const accentPink = Color(0xFFF472B6);

  // Text
  static const textPrimary = Color(0xFFF5F5FA);
  static const textSecondary = Color(0xFF9CA3AF);
  static const textTertiary = Color(0xFF5B6070);

  // Semantic
  static const success = Color(0xFF34D399);
  static const danger = Color(0xFFF87171);
  static const warning = Color(0xFFFBBF24);
  static const info = Color(0xFF60A5FA);
  static const online = Color(0xFF22C55E);

  // Light surfaces
  static const lightBackground = Color(0xFFFAFAFC);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightText = Color(0xFF14141C);
  static const lightTextSecondary = Color(0xFF5C6270);
  static const lightStroke = Color(0x12000000);

  // Gradients
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandViolet, brandPink],
  );
  static const brandTriGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandViolet, brandPink, brandAmber],
  );
  static const storyRing = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [brandAmber, brandPink, brandViolet],
  );
  static const liveGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF4E6A), brandPink],
  );
  static const goldGradient = LinearGradient(
    colors: [Color(0xFFFDE68A), Color(0xFFF59E0B)],
  );

  /// Brand gradient at reduced alpha (for tinted surfaces).
  static LinearGradient brandTint(double a) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [brandViolet.withValues(alpha: a), brandPink.withValues(alpha: a)],
      );
}
