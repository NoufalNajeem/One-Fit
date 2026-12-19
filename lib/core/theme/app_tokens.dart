import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Brand and semantic tokens that Material 3 [ColorScheme] does not provide.
@immutable
class FitTokens extends ThemeExtension<FitTokens> {
  const FitTokens({
    required this.steps,
    required this.water,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.calories,
    required this.ringTrack,
    required this.accentText,
    required this.heroGradient,
    required this.success,
    required this.warning,
  });

  final Color steps;
  final Color water;
  final Color protein;
  final Color carbs;
  final Color fat;
  final Color calories;
  final Color ringTrack;
  final Color accentText;
  final Gradient heroGradient;
  final Color success;
  final Color warning;

  static const FitTokens dark = FitTokens(
    steps: AppColors.darkSteps,
    water: AppColors.darkWater,
    protein: AppColors.orange,
    carbs: AppColors.darkCarbs,
    fat: AppColors.darkFat,
    calories: AppColors.orange,
    ringTrack: AppColors.darkRingTrack,
    accentText: AppColors.darkAccentText,
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [AppColors.darkHeroTint, AppColors.darkSurfaceContainer],
    ),
    success: AppColors.darkSteps,
    warning: AppColors.darkFat,
  );

  static const FitTokens light = FitTokens(
    steps: AppColors.lightSteps,
    water: AppColors.lightWater,
    protein: AppColors.orange,
    carbs: AppColors.lightCarbs,
    fat: AppColors.lightFat,
    calories: AppColors.orange,
    ringTrack: AppColors.lightRingTrack,
    accentText: AppColors.lightAccentText,
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [AppColors.lightHeroTint, AppColors.lightSurfaceContainer],
    ),
    success: AppColors.lightSteps,
    warning: AppColors.lightFat,
  );

  @override
  FitTokens copyWith({
    Color? steps,
    Color? water,
    Color? protein,
    Color? carbs,
    Color? fat,
    Color? calories,
    Color? ringTrack,
    Color? accentText,
    Gradient? heroGradient,
    Color? success,
    Color? warning,
  }) {
    return FitTokens(
      steps: steps ?? this.steps,
      water: water ?? this.water,
      protein: protein ?? this.protein,
      carbs: carbs ?? this.carbs,
      fat: fat ?? this.fat,
      calories: calories ?? this.calories,
      ringTrack: ringTrack ?? this.ringTrack,
      accentText: accentText ?? this.accentText,
      heroGradient: heroGradient ?? this.heroGradient,
      success: success ?? this.success,
      warning: warning ?? this.warning,
    );
  }

  @override
  FitTokens lerp(FitTokens? other, double t) {
    if (other == null) return this;
    return FitTokens(
      steps: Color.lerp(steps, other.steps, t)!,
      water: Color.lerp(water, other.water, t)!,
      protein: Color.lerp(protein, other.protein, t)!,
      carbs: Color.lerp(carbs, other.carbs, t)!,
      fat: Color.lerp(fat, other.fat, t)!,
      calories: Color.lerp(calories, other.calories, t)!,
      ringTrack: Color.lerp(ringTrack, other.ringTrack, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      heroGradient: Gradient.lerp(heroGradient, other.heroGradient, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
    );
  }
}

extension FitThemeX on BuildContext {
  FitTokens get fit => Theme.of(this).extension<FitTokens>()!;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
}
