import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Builds Fit One's typography scale from bundled Barlow Semi Condensed and Manrope fonts.
abstract final class AppTypography {
  static TextTheme build(Brightness brightness) {
    final primaryColor = brightness == Brightness.dark
        ? AppColors.darkOnSurface
        : AppColors.lightOnSurface;
    final secondaryColor = brightness == Brightness.dark
        ? AppColors.darkOnSurfaceVariant
        : AppColors.lightOnSurfaceVariant;

    final base = GoogleFonts.manropeTextTheme(
      ThemeData(brightness: brightness, useMaterial3: true).textTheme,
    );

    const tabular = [FontFeature.tabularFigures()];

    return base.copyWith(
      displayLarge: GoogleFonts.barlowSemiCondensed(
        fontSize: 56,
        height: 60 / 56,
        fontWeight: FontWeight.w700,
        color: primaryColor,
        fontFeatures: tabular,
      ),
      displaySmall: GoogleFonts.barlowSemiCondensed(
        fontSize: 36,
        height: 40 / 36,
        fontWeight: FontWeight.w700,
        color: primaryColor,
        fontFeatures: tabular,
      ),
      headlineMedium: GoogleFonts.manrope(
        fontSize: 24,
        height: 32 / 24,
        fontWeight: FontWeight.w700,
        color: primaryColor,
      ),
      titleMedium: GoogleFonts.manrope(
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w600,
        color: primaryColor,
      ),
      bodyLarge: GoogleFonts.manrope(
        fontSize: 16,
        height: 24 / 16,
        fontWeight: FontWeight.w400,
        color: primaryColor,
      ),
      bodyMedium: GoogleFonts.manrope(
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w400,
        color: secondaryColor,
      ),
      labelLarge: GoogleFonts.manrope(
        fontSize: 14,
        height: 20 / 14,
        fontWeight: FontWeight.w600,
        color: primaryColor,
      ),
      labelSmall: GoogleFonts.manrope(
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        color: secondaryColor,
      ),
    );
  }
}
