import 'day_summary.dart';
import 'health_calculators.dart';

/// What a suggestion is about, so the screen can pick an icon and colour.
enum AdviceTopic { protein, water, steps, fat, carbs, calories, workout, good }

/// One thing to improve (or keep doing), in plain words.
class Advice {
  const Advice(this.topic, this.title, this.detail);

  final AdviceTopic topic;

  /// Short line, e.g. "Get 40 g more protein".
  final String title;

  /// How, e.g. "About 6 eggs, or 130 g chicken breast, or 2 scoops whey."
  final String detail;

  bool get isGood => topic == AdviceTopic.good;
}

/// Averages over the last 7 days, for the weekly summary.
class WeekTotals {
  const WeekTotals({
    required this.days,
    required this.daysWithFood,
    required this.avgCalories,
    required this.avgProteinG,
    required this.avgCarbsG,
    required this.avgFatG,
    required this.avgWaterMl,
    required this.avgSteps,
    required this.workouts,
    required this.workoutMinutes,
  });

  /// Days counted (normally 7).
  final int days;

  /// Days with at least one food logged; food averages use only these, so
  /// a day you forgot to log does not look like a day you fasted.
  final int daysWithFood;
  final double avgCalories;
  final double avgProteinG;
  final double avgCarbsG;
  final double avgFatG;

  /// Over days with any water logged.
  final int avgWaterMl;

  /// Over days with any steps.
  final int avgSteps;
  final int workouts;
  final int workoutMinutes;

  static WeekTotals from(List<DaySummary> days) {
    final fed = days.where((d) => d.meals > 0).toList();
    final watered = days.where((d) => d.waterMl > 0).toList();
    final walked = days.where((d) => d.steps > 0).toList();
    double avg(List<DaySummary> list, double Function(DaySummary) f) =>
        list.isEmpty ? 0 : list.fold(0.0, (s, d) => s + f(d)) / list.length;
    return WeekTotals(
      days: days.length,
      daysWithFood: fed.length,
      avgCalories: avg(fed, (d) => d.caloriesEaten),
      avgProteinG: avg(fed, (d) => d.proteinG),
      avgCarbsG: avg(fed, (d) => d.carbsG),
      avgFatG: avg(fed, (d) => d.fatG),
      avgWaterMl: avg(watered, (d) => d.waterMl.toDouble()).round(),
      avgSteps: avg(walked, (d) => d.steps.toDouble()).round(),
      workouts: days.fold(0, (s, d) => s + d.sessions.length),
      workoutMinutes: days.fold(0, (s, d) => s + d.workoutMinutes),
    );
  }
}

/// Turns a day or a week into a short list of things to improve, most
/// important first. Pure, so it is unit-tested.
abstract final class SummaryAdvice {
  /// Advice for one day. [dayOver] is false for today (things are still
  /// "to go"), true for a finished day.
  static List<Advice> forDay(
    DaySummary s,
    NutritionPlan plan, {
    required int stepGoal,
    required bool dayOver,
  }) {
    return _build(
      calories: s.caloriesEaten,
      proteinG: s.proteinG,
      carbsG: s.carbsG,
      fatG: s.fatG,
      waterMl: s.waterMl,
      steps: s.steps,
      hasFood: s.meals > 0,
      hasWater: s.waterMl > 0 || dayOver,
      plan: plan,
      stepGoal: stepGoal,
      finished: dayOver,
      workoutsThisWeek: null,
    );
  }

  /// Advice for the week, from daily averages.
  static List<Advice> forWeek(
    WeekTotals w,
    NutritionPlan plan, {
    required int stepGoal,
  }) {
    if (w.daysWithFood == 0 && w.avgSteps == 0 && w.avgWaterMl == 0) {
      return const [
        Advice(
          AdviceTopic.calories,
          'Log a few days to see your week',
          'Log meals, water and workouts; the weekly summary fills in as you go.',
        ),
      ];
    }
    final list = _build(
      calories: w.avgCalories,
      proteinG: w.avgProteinG,
      carbsG: w.avgCarbsG,
      fatG: w.avgFatG,
      waterMl: w.avgWaterMl,
      steps: w.avgSteps,
      hasFood: w.daysWithFood > 0,
      hasWater: w.avgWaterMl > 0,
      plan: plan,
      stepGoal: stepGoal,
      finished: true,
      workoutsThisWeek: w.workouts,
      perDay: true,
    );
    if (w.daysWithFood > 0 && w.daysWithFood < 4) {
      list.add(
        Advice(
          AdviceTopic.calories,
          'Log food on more days',
          'Food was logged on ${w.daysWithFood} of ${w.days} days, so these '
              'averages may be off. Even a rough log helps.',
        ),
      );
    }
    return list;
  }

  static List<Advice> _build({
    required double calories,
    required double proteinG,
    required double carbsG,
    required double fatG,
    required int waterMl,
    required int steps,
    required bool hasFood,
    required bool hasWater,
    required NutritionPlan plan,
    required int stepGoal,
    required bool finished,
    required int? workoutsThisWeek,
    bool perDay = false,
  }) {
    final out = <Advice>[];
    final a = perDay ? ' a day' : '';

    if (hasFood) {
      final proteinGap = (plan.proteinGrams - proteinG).round();
      if (proteinG < plan.proteinGrams * 0.9 && proteinGap >= 5) {
        out.add(
          Advice(
            AdviceTopic.protein,
            finished
                ? 'Protein was $proteinGap g short$a'
                : 'Get $proteinGap g more protein',
            '${proteinG.round()} of ${plan.proteinGrams.round()} g. '
            '${proteinIdeas(proteinGap)}',
          ),
        );
      }
      final fatOver = (fatG - plan.fatGrams).round();
      if (fatG > plan.fatGrams * 1.1 && fatOver >= 5) {
        out.add(
          Advice(
            AdviceTopic.fat,
            'Cut fat by $fatOver g$a',
            '${fatG.round()} of ${plan.fatGrams.round()} g. Pick steamed '
                '(puttu, idli, appam) over fried, use less coconut oil, '
                'and skip extra ghee.',
          ),
        );
      }
      final carbsOver = (carbsG - plan.carbsGrams).round();
      if (carbsG > plan.carbsGrams * 1.15 && carbsOver >= 10) {
        out.add(
          Advice(
            AdviceTopic.carbs,
            'Cut carbs by $carbsOver g$a',
            '${carbsG.round()} of ${plan.carbsGrams.round()} g. Halve the '
                'rice or chapati and fill the plate with vegetables and '
                'protein; swap sweets and juice for fruit.',
          ),
        );
      }
      final kcalOver = (calories - plan.targetCalories).round();
      if (calories > plan.targetCalories * 1.1) {
        out.add(
          Advice(
            AdviceTopic.calories,
            'About $kcalOver kcal over$a',
            '${calories.round()} of ${plan.targetCalories.round()} kcal. '
                'Smaller portions at dinner and fewer snacks close the gap.',
          ),
        );
      } else if (finished && calories < plan.targetCalories * 0.75) {
        final under = (plan.targetCalories - calories).round();
        out.add(
          Advice(
            AdviceTopic.calories,
            'Ate about $under kcal too little$a',
            '${calories.round()} of ${plan.targetCalories.round()} kcal. '
                'Eating far below your target slows recovery; add a meal '
                'or a protein snack, or log everything you eat.',
          ),
        );
      }
    }

    if (hasWater) {
      final waterGap = plan.waterGoalMl - waterMl;
      if (waterMl < plan.waterGoalMl * 0.9 && waterGap >= 200) {
        final glasses = (waterGap / 250).ceil();
        out.add(
          Advice(
            AdviceTopic.water,
            finished
                ? 'Water was ${_litres(waterGap)} short$a'
                : 'Drink ${_litres(waterGap)} more water',
            '${_litres(waterMl)} of ${_litres(plan.waterGoalMl)}: about '
            '$glasses more ${glasses == 1 ? 'glass' : 'glasses'} '
            '(250 ml)${finished ? '$a.' : ' before bed.'}',
          ),
        );
      }
    }

    final stepGap = stepGoal - steps;
    if (stepGap >= 500) {
      final more = (stepGap / 500).round() * 500;
      final minutes = (more / 100).round();
      out.add(
        Advice(
          AdviceTopic.steps,
          'Walk ${_thousands(more)} more steps$a',
          '${_thousands(steps)} of ${_thousands(stepGoal)}. About $minutes '
              'minutes of brisk walking; a walk after dinner also helps '
              'blood sugar.',
        ),
      );
    }

    if (workoutsThisWeek != null && workoutsThisWeek < 3) {
      out.add(
        Advice(
          AdviceTopic.workout,
          workoutsThisWeek == 0
              ? 'No workouts this week'
              : 'Only $workoutsThisWeek '
                    '${workoutsThisWeek == 1 ? 'workout' : 'workouts'} this week',
          'Aim for 3 strength sessions a week; even 30 minutes counts.',
        ),
      );
    }

    if (out.isEmpty) {
      out.add(
        Advice(
          AdviceTopic.good,
          finished ? 'On target' : 'On track so far',
          hasFood
              ? 'Calories, protein, water and steps are where they should '
                    'be. Keep it up.'
              : 'Log your meals to get food advice too.',
        ),
      );
    }
    return out;
  }

  /// Everyday ways to get [grams] of protein: eggs, chicken or whey.
  static String proteinIdeas(int grams) {
    final eggs = (grams / 6).ceil();
    final chicken = ((grams / 0.31) / 10).round() * 10;
    final scoops = (grams / 24).ceil();
    return 'About $eggs ${eggs == 1 ? 'egg' : 'eggs'}, or $chicken g '
        'chicken breast, or $scoops ${scoops == 1 ? 'scoop' : 'scoops'} '
        'of whey.';
  }

  static String _litres(int ml) {
    final l = ml / 1000;
    final s = l.toStringAsFixed(1);
    return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s} L';
  }

  static String _thousands(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}
