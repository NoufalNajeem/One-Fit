import '../models/fitness_models.dart';
import 'health_calculators.dart';

/// Calories burned in one day: walking (from steps) plus finished workouts.
///
/// Both numbers are estimates. Steps use [HealthCalculators.calculateStepCalories];
/// a workout uses the `estimatedCalories` saved when it was finished, which is
/// already net of resting burn, so adding the two does not count a minute twice
/// in any way that matters at this accuracy.
class BurnedCalories {
  const BurnedCalories({required this.stepsKcal, required this.workoutKcal});

  final int stepsKcal;
  final int workoutKcal;

  int get total => stepsKcal + workoutKcal;

  static BurnedCalories forDay({
    required DateTime day,
    required int steps,
    required double weightKg,
    required Iterable<WorkoutSession> sessions,
  }) {
    final walking = HealthCalculators.calculateStepCalories(
      steps: steps,
      weightKg: weightKg,
    ).round();
    var workout = 0;
    for (final s in sessions) {
      if (s.finishedAt == null || s.completedSets == 0) continue;
      if (!isSameDay(s.startedAt, day)) continue;
      workout += s.estimatedCalories;
    }
    return BurnedCalories(stepsKcal: walking, workoutKcal: workout);
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
