import '../models/fitness_models.dart';
import 'calories_burned.dart';
import 'health_calculators.dart';

/// Everything logged for one calendar day, ready to show in the Daily summary.
///
/// Pure: the caller passes in what was recorded (all logs are fine, they are
/// filtered to [day] here), so today and past days share one code path.
class DaySummary {
  const DaySummary({
    required this.day,
    required this.steps,
    required this.activeMinutes,
    required this.distanceKm,
    required this.caloriesEaten,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.meals,
    required this.waterMl,
    required this.burned,
    required this.sessions,
    required this.workoutMinutes,
    required this.weightKg,
  });

  final DateTime day;
  final int steps;
  final int activeMinutes;
  final double distanceKm;
  final double caloriesEaten;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final int meals;
  final int waterMl;
  final BurnedCalories burned;

  /// Finished sessions with at least one completed set, that started on [day].
  final List<WorkoutSession> sessions;
  final int workoutMinutes;

  /// The last weigh-in on or before [day], if any.
  final double? weightKg;

  /// Eaten minus burned.
  int get netCalories => caloriesEaten.round() - burned.total;

  bool get hasAnything =>
      steps > 0 || meals > 0 || waterMl > 0 || sessions.isNotEmpty;

  static DaySummary compute({
    required DateTime day,
    required int steps,
    required int activeMinutes,
    required Iterable<FoodLogEntry> foods,
    required Iterable<WaterLogEntry> water,
    required Iterable<WorkoutSession> sessions,
    required Iterable<WeightEntry> weights,
    required UserProfile profile,
  }) {
    bool same(DateTime a) => BurnedCalories.isSameDay(a, day);
    final dayFoods = foods.where((e) => same(e.loggedAt)).toList();
    final daySessions =
        sessions
            .where(
              (s) =>
                  s.finishedAt != null &&
                  s.completedSets > 0 &&
                  same(s.startedAt),
            )
            .toList()
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final dayKey = _key(day);
    WeightEntry? weight;
    for (final w in weights) {
      if (w.dateKey.compareTo(dayKey) <= 0 &&
          (weight == null || w.dateKey.compareTo(weight.dateKey) > 0)) {
        weight = w;
      }
    }
    return DaySummary(
      day: day,
      steps: steps,
      activeMinutes: activeMinutes,
      distanceKm: HealthCalculators.calculateStepDistanceKm(
        steps: steps,
        heightCm: profile.heightCm,
        sex: profile.sex,
      ),
      caloriesEaten: dayFoods.fold(0.0, (s, e) => s + e.calories),
      proteinG: dayFoods.fold(0.0, (s, e) => s + e.proteinG),
      carbsG: dayFoods.fold(0.0, (s, e) => s + e.carbsG),
      fatG: dayFoods.fold(0.0, (s, e) => s + e.fatG),
      meals: dayFoods.length,
      waterMl: water
          .where((e) => same(e.loggedAt))
          .fold(0, (s, e) => s + e.amountMl),
      burned: BurnedCalories.forDay(
        day: day,
        steps: steps,
        weightKg: profile.weightKg,
        sessions: daySessions,
      ),
      sessions: daySessions,
      workoutMinutes: daySessions.fold(
        0,
        (s, e) => s + (e.elapsedSeconds / 60).round(),
      ),
      weightKg: weight?.weightKg,
    );
  }

  /// The last [days] days ending on [today], newest first (today, yesterday...).
  static List<DateTime> lastDays(DateTime today, {int days = 7}) {
    final base = DateTime(today.year, today.month, today.day);
    return [
      for (var i = 0; i < days; i++)
        DateTime(base.year, base.month, base.day - i),
    ];
  }

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
