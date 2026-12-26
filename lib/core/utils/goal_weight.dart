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
      case GoalType.fatLoss:
        // Losing fat while keeping muscle moves the scale less.
        return _downTo(weightKg - 3, weightKg, heightCm);
      case GoalType.weightGain:
        // Underweight: up to a BMI of about 20; else about 5 kg up.
        final healthy = 20 * math.pow(heightCm / 100, 2).toDouble();
        final target = weightKg < minHealthyKg(heightCm)
            ? math.max(healthy, weightKg + 3)
            : weightKg + 5;
        final ceiling = math.max(upperHealthyKg(heightCm), weightKg + 1);
        return _round(math.min(target, ceiling));
      case GoalType.lose:
        return _downTo(weightKg - 5, weightKg, heightCm);
      case GoalType.gain:
        final target = weightKg + 4;
        final ceiling = math.max(upperHealthyKg(heightCm), weightKg + 1);
        return _round(math.min(target, ceiling));
    }
  }

  static double _round(double kg) => (kg * 2).roundToDouble() / 2;

  /// [target], but never under a healthy BMI (rounded up to the next half
  /// kilo so it stays valid). Null when there is nothing healthy to lose:
  /// the person is at or under BMI 18.5 already.
  static double? _downTo(double target, double weightKg, double heightCm) {
    final floor = (minHealthyKg(heightCm) * 2).ceilToDouble() / 2;
    final value = math.max(_round(target), floor);
    return value < weightKg ? value : null;
  }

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
      case GoalType.fatLoss:
        if (currentKg / (h * h) < 18.5 ||
            currentKg <= (minHealthyKg(heightCm) * 2).ceilToDouble() / 2) {
          return const GoalWeightCheck(
            error: 'You are at or under the lowest healthy weight (BMI 18.5), so losing weight is not advised. Choose Maintain, Gain muscle or Gain weight.',
          );
        }
        if (goalKg >= currentKg) {
          return const GoalWeightCheck(
            error: 'To lose weight or fat, the goal weight must be below your weight now.',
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
      case GoalType.weightGain:
        if (goalKg <= currentKg) {
          return const GoalWeightCheck(
            error: 'To gain, the goal weight must be above your weight now.',
          );
        }
        final nowBmi = currentKg / (h * h);
        if (goal == GoalType.weightGain && nowBmi >= 25) {
          return const GoalWeightCheck(
            warning: 'Your BMI is already 25 or more. Gain muscle (smaller surplus, lifting) fits better.',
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
    GoalType.lose || GoalType.fatLoss => currentKg <= goalKg + 0.05,
    GoalType.gain || GoalType.weightGain => currentKg >= goalKg - 0.05,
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
