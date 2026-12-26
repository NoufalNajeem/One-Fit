import '../models/fitness_models.dart';
import 'health_calculators.dart';

/// Pure helpers for the meal builder: turning a food into a meal item and
/// adding up a meal.
abstract final class MealBuilder {
  static const double minServings = 0.25;
  static const double maxServings = 8;

  /// The − / + buttons move by half a serving; any amount can be typed.
  static const double servingStep = 0.5;

  /// Keeps servings between 0.25x and 8x, to the nearest 0.05 (so a typed
  /// 0.25 or 1.3 stays as typed).
  static double clampServings(double v) {
    final rounded = (v * 20).round() / 20;
    return rounded.clamp(minServings, maxServings).toDouble();
  }

  /// A meal item for [servings] of [food], with the oil adjustment applied
  /// when the dish supports it (same maths as logging a single food).
  static DietMealItem item(
    FoodItem food, {
    double servings = 1,
    OilLevel? oilLevel,
  }) {
    final s = clampServings(servings);
    final oil = food.supportsOilLevel ? (oilLevel ?? OilLevel.normal) : null;
    final m = HealthCalculators.applyOilLevel(food, oil, servings: s);
    return DietMealItem(
      foodId: food.id,
      foodName: food.name,
      servingLabel:
          '${food.servingLabel}${oil != null ? ' (${oil.label})' : ''}',
      servings: s,
      oilLevel: oil,
      calories: m.calories,
      proteinG: m.proteinG,
      carbsG: m.carbsG,
      fatG: m.fatG,
      proteinQuality: food.proteinQuality,
    );
  }

  /// The same item with new servings and/or oil, recomputed from [food].
  static DietMealItem update(
    DietMealItem current,
    FoodItem food, {
    double? servings,
    OilLevel? oilLevel,
  }) => item(
    food,
    servings: servings ?? current.servings,
    oilLevel: oilLevel ?? current.oilLevel,
  );

  /// Rescales a stored item to new servings without the food (used when the
  /// food is no longer in the catalog, e.g. a deleted custom food).
  static DietMealItem rescale(DietMealItem i, double servings) {
    final s = clampServings(servings);
    final f = i.servings == 0 ? 0.0 : s / i.servings;
    return DietMealItem(
      foodId: i.foodId,
      foodName: i.foodName,
      servingLabel: i.servingLabel,
      servings: s,
      oilLevel: i.oilLevel,
      calories: i.calories * f,
      proteinG: i.proteinG * f,
      carbsG: i.carbsG * f,
      fatG: i.fatG * f,
      proteinQuality: i.proteinQuality,
    );
  }

  static MealTotals totals(List<DietMealItem> items) {
    var kcal = 0.0, p = 0.0, c = 0.0, f = 0.0;
    var quality = ProteinQuality.incomplete;
    for (final i in items) {
      kcal += i.calories;
      p += i.proteinG;
      c += i.carbsG;
      f += i.fatG;
      if (i.proteinQuality == ProteinQuality.complete) {
        quality = ProteinQuality.complete;
      } else if (i.proteinQuality == ProteinQuality.complementary &&
          quality != ProteinQuality.complete) {
        quality = ProteinQuality.complementary;
      }
    }
    return MealTotals(
      calories: kcal,
      proteinG: p,
      carbsG: c,
      fatG: f,
      proteinQuality: items.isEmpty ? null : quality,
    );
  }

  /// "1x", "1.5x", "0.25x".
  static String servingsLabel(double s) =>
      '${s.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}x';
}

class MealTotals {
  const MealTotals({
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.proteinQuality,
  });

  final double calories;
  final double proteinG;
  final double carbsG;
  final double fatG;

  /// Best protein quality in the meal; null for an empty meal.
  final ProteinQuality? proteinQuality;

  bool get hasCompleteProtein => proteinQuality == ProteinQuality.complete;
}
