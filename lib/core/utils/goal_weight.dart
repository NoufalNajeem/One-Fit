import 'dart:math' as math;

import '../models/fitness_models.dart';
import 'health_calculators.dart';

/// Result of checking a goal weight against the chosen goal.
class GoalWeightCheck {
  const GoalWeightCheck({this.error, this.warning});

  /// Blocks the plan (wrong direction, or an unsafe low weight).
  final String? error;

  /// Allowed, but worth a second look.
  final String? warning;

  bool get isValid => error == null;
}

/// Pure rules for goal weight: suggestions, safety limits and timelines.
abstract final class GoalWeight {
  /// Lowest weight with BMI 18.5 for [heightCm].
  static double minHealthyKg(double heightCm) {
    final h = HealthCalculators.clampHeightCm(heightCm) / 100;
    return 18.5 * h * h;
  }

  /// Weight at BMI 25 for [heightCm].
  static double upperHealthyKg(double heightCm) {
    final h = HealthCalculators.clampHeightCm(heightCm) / 100;
    return 25 * h * h;
  }

  /// A sensible starting point: about 5 kg down (never below BMI 18.5), or
  /// about 4 kg up (never past BMI 25). Null for maintenance.
  static double? suggest({
    required GoalType goal,
    required double weightKg,
    required double heightCm,
  }) {
    switch (goal) {
      case GoalType.maintain:
        return null;
      case GoalType.lose:
        final target = weightKg - 5;
        final floor = minHealthyKg(heightCm);
        final value = math.max(target, floor);
        // Already near or under the floor: nothing sensible to lose.
        return value < weightKg ? _round(value) : _round(weightKg - 1);
      case GoalType.gain:
        final target = weightKg + 4;
        final ceiling = math.max(upperHealthyKg(heightCm), weightKg + 1);
        return _round(math.min(target, ceiling));
    }
  }

  static double _round(double kg) => (kg * 2).roundToDouble() / 2;

  static GoalWeightCheck check({
    required GoalType goal,
    required double currentKg,
    required double goalKg,
    required double heightCm,
  }) {
    final h = HealthCalculators.clampHeightCm(heightCm) / 100;
    final bmi = goalKg / (h * h);
    switch (goal) {
      case GoalType.maintain:
        return const GoalWeightCheck();
      case GoalType.lose:
        if (goalKg >= currentKg) {
          return const GoalWeightCheck(
            error:
                'For fat loss, the goal weight must be below your weight now.',
          );
        }
        if (bmi < 18.5) {
          return GoalWeightCheck(
            error:
                'That is below a healthy BMI (18.5). '
                'Choose ${minHealthyKg(heightCm).ceil()} kg or more.',
          );
        }
        if (currentKg - goalKg > 30) {
          return const GoalWeightCheck(
            warning: 'That is a long journey. Aim for the first 10 kg and reset the goal from there.',
          );
        }
        return const GoalWeightCheck();
      case GoalType.gain:
        if (goalKg <= currentKg) {
          return const GoalWeightCheck(
            error: 'For muscle gain, the goal weight must be above your weight now.',
          );
        }
        if (bmi > 25) {
          return const GoalWeightCheck(
            warning: 'Above a BMI of 25, extra weight is mostly fat. Consider a smaller target.',
          );
        }
        return const GoalWeightCheck();
    }
  }

  /// Weeks to reach [goalKg] at [pace]'s calorie change (about 7,700 kcal per
  /// kg). Null for maintenance or when the goal is already reached.
  static int? weeksToGoal({
    required GoalType goal,
    required double currentKg,
    required double goalKg,
    required GoalPace pace,
  }) {
    if (goal == GoalType.maintain) return null;
    final diff = (goalKg - currentKg).abs();
    if (diff < 0.25) return null;
    final kgPerWeek = pace.kcalFor(goal) * 7 / 7700;
    return (diff / kgPerWeek).ceil();
  }

  /// True once the goal has been reached (or passed).
  static bool reached({
    required GoalType goal,
    required double currentKg,
    required double goalKg,
  }) => switch (goal) {
    GoalType.lose => currentKg <= goalKg + 0.05,
    GoalType.gain => currentKg >= goalKg - 0.05,
    GoalType.maintain => false,
  };

  /// 0..1 progress from [startKg] to [goalKg].
  static double progress({
    required double startKg,
    required double currentKg,
    required double goalKg,
  }) {
    final total = goalKg - startKg;
    if (total.abs() < 0.01) return 1;
    return ((currentKg - startKg) / total).clamp(0.0, 1.0);
  }

  /// How full the Weight ring on Today is.
  ///
  /// Losing weight: full on the first weigh-in, shrinking to empty at the
  /// goal. Gaining weight: empty on the first weigh-in, growing to full at the
  /// goal. With no goal (or start equal to goal) the ring stays full.
  static double ringFill({
    required double startKg,
    required double currentKg,
    required double? goalKg,
  }) {
    if (goalKg == null || (goalKg - startKg).abs() < 0.01) return 1;
    final done = progress(
      startKg: startKg,
      currentKg: currentKg,
      goalKg: goalKg,
    );
    return goalKg < startKg ? 1 - done : done;
  }
}
