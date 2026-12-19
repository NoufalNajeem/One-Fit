import 'dart:ui';

/// Raw color palette constants for Fit One.
///
/// This is the ONLY file in `lib/` allowed to contain `Color(0x...)` literals.
abstract final class AppColors {
  // Brand primary & accessible on-orange ink
  static const Color orange = Color(0xFFFF6B2C);
  static const Color onOrange = Color(0xFF1A0B03);

  // Dark theme surfaces & ink
  static const Color darkSurface = Color(0xFF0D0F14);
  static const Color darkSurfaceContainer = Color(0xFF161A22);
  static const Color darkSurfaceContainerHigh = Color(0xFF1F2530);
  static const Color darkOnSurface = Color(0xFFF3F4F6);
  static const Color darkOnSurfaceVariant = Color(0xFF9AA3B2);
  static const Color darkOutlineVariant = Color(0xFF262C38);
  static const Color darkRingTrack = Color(0xFF262C38);
  static const Color darkAccentText = Color(0xFFFF8F50);

  // Light theme surfaces & ink
  static const Color lightSurface = Color(0xFFF8F9FB);
  static const Color lightSurfaceContainer = Color(0xFFFFFFFF);
  static const Color lightSurfaceContainerHigh = Color(0xFFEEF1F6);
  static const Color lightOnSurface = Color(0xFF111318);
  static const Color lightOnSurfaceVariant = Color(0xFF5B6472);
  static const Color lightOutlineVariant = Color(0xFFE3E7EE);
  static const Color lightRingTrack = Color(0xFFE3E7EE);
  static const Color lightAccentText = Color(0xFFC2410C);

  // Semantic metric colors — dark theme
  static const Color darkSteps = Color(0xFF22C55E);
  static const Color darkWater = Color(0xFF2EC4B6);
  static const Color darkCarbs = Color(0xFF3B82F6);
  static const Color darkFat = Color(0xFFF59E0B);
  static const Color darkError = Color(0xFFF87171);

  // Semantic metric colors — light theme
  static const Color lightSteps = Color(0xFF16A34A);
  static const Color lightWater = Color(0xFF0E9F92);
  static const Color lightCarbs = Color(0xFF2563EB);
  static const Color lightFat = Color(0xFFD97706);
  static const Color lightError = Color(0xFFDC2626);

  // Soft hero surface tints
  static const Color darkHeroTint = Color(0x33FF6B2C);
  static const Color lightHeroTint = Color(0x1FFF6B2C);
  static const Color lightCardShadow = Color(0x0F111318);
}
