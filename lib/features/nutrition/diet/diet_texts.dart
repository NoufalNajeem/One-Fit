import '../../../core/models/fitness_models.dart';
import '../../../core/utils/food_quantity.dart';

/// Wording shown with every diet plan.
abstract final class DietTexts {
  static const String disclaimerTitle = 'General guidance, not medical advice';

  static const String disclaimer =
      'This plan follows standard guidelines (ICMR-NIN Dietary Guidelines for '
      'Indians and WHO) and your profile. It is general information, not '
      'medical advice. If you have a medical condition such as diabetes, high '
      'blood pressure, kidney, heart or thyroid disease, are pregnant or '
      'breastfeeding, are under 18 or over 60, or take regular medicine, talk '
      'to your doctor or a registered dietitian before you start. Stop and '
      'get advice if you feel unwell.';

  static const String acknowledge =
      'I understand this is general guidance and I will check with my doctor '
      'first if I have a medical condition.';

  static const String paceNote =
      'Losing or gaining 0.25 to 0.5 kg a week is slow enough to be safe and '
      'keep muscle, and fast enough to see results.';

  static const String mealsNote =
      'How often you eat matters much less than how much you eat in total. '
      'Pick the number that fits your day.';

  /// "3 eggs (150 g)", "1.5 cup (270 g)", "225 g".
  static String portion(FoodItem food, double servings) {
    final unit = FoodQuantity.parseUnit(food.servingLabel);
    final grams = food.servingGrams * servings;
    final g = grams > 0 ? ' (${grams.round()} g)' : '';
    if (unit != null) {
      return '${FoodQuantity.trim(unit.perServing * servings)} ${unit.unit}$g';
    }
    if (grams > 0) return '${grams.round()} g';
    return '${FoodQuantity.trim(servings)} x ${food.servingLabel}';
  }

  /// One tap of the plus/minus buttons, in servings.
  static double step(FoodItem food) {
    final unit = FoodQuantity.parseUnit(food.servingLabel);
    return unit == null ? 0.5 : unit.step / unit.perServing;
  }
}
