import '../models/fitness_models.dart';
import 'health_calculators.dart';

/// Estimated calories burned in a workout, from the person's body, the sets
/// they finished (reps, load, time) and how long the session took.
///
/// Method: MET values (Compendium of Physical Activities) scaled by the
/// person's own resting rate (Mifflin-St Jeor BMR / 24 per hour, so height,
/// age and sex count, not just weight). Only the energy *above resting* is
/// counted, so it can sit next to the daily calorie target without counting
/// the resting burn twice. It is an estimate; wearables and gym machines
/// differ by 20% or more.
abstract final class WorkoutCalories {
  /// Seconds a lifter spends moving per rep (lift, lower, reset).
  static const double secondsPerRep = 4;

  /// Seconds around each set for unracking, breathing and getting set.
  static const double setupSecondsPerSet = 10;

  /// Standing rest between sets keeps the heart rate up (about 2.5 METs).
  static const double betweenSetsMet = 2.5;

  /// Time not spent in a counted set or a counted rest (warm-up steps,
  /// stretching, changing machines) in METs.
  static const double otherTimeMet = 3.0;

  /// kcal burned per MET-hour at rest for this person.
  static double restKcalPerHour(UserProfile p) =>
      HealthCalculators.calculateBmr(
        weightKg: p.weightKg,
        heightCm: p.heightCm,
        age: p.age,
        sex: p.sex,
      ) /
      24;

  /// Intensity of an exercise in METs, before any extra effort for load.
  static double baseMet(Exercise? ex, {required bool timed}) {
    if (ex == null) return 4.5;
    switch (ex.category) {
      case WorkoutCategory.cardio:
        return _cardioMet(ex.name.toLowerCase());
      case WorkoutCategory.warmup:
        return 3.5;
      case WorkoutCategory.cooldown:
        return 2.3;
      case WorkoutCategory.gym:
      case WorkoutCategory.home:
        if (timed) return 3.8; // planks and other holds
        return switch (ex.muscleGroup) {
          MuscleGroup.legs || MuscleGroup.fullBody || MuscleGroup.back => 5.0,
          MuscleGroup.chest || MuscleGroup.shoulders => 4.5,
          MuscleGroup.arms || MuscleGroup.core => 4.0,
        };
    }
  }

  static double _cardioMet(String name) {
    if (name.contains('jump rope') || name.contains('skipping')) return 11;
    if (name.contains('run') || name.contains('sprint')) return 9.8;
    if (name.contains('rowing') || name.contains('rower')) return 7.0;
    if (name.contains('cycl') || name.contains('bike')) return 7.5;
    if (name.contains('stair') || name.contains('climb')) return 8.0;
    if (name.contains('swim')) return 7.0;
    if (name.contains('elliptical')) return 5.0;
    if (name.contains('walk')) return 3.8;
    return 6.0;
  }

  /// Net kcal for one finished set.
  static double setKcal({
    required WorkoutSetLog set,
    required Exercise? exercise,
    required UserProfile profile,
  }) {
    if (!set.completed) return 0;
    final timed = set.isTimed;
    final seconds = _setSeconds(set);
    var met = baseMet(exercise, timed: timed);
    final cat = exercise?.category;
    final strength = cat == WorkoutCategory.gym || cat == WorkoutCategory.home;
    if (strength && !timed) {
      // Heavier relative to body weight costs more, up to +1.5 METs.
      final load = set.effectiveWeightKg / profile.weightKg;
      met += (load * 1.5).clamp(0.0, 1.5);
      met *= switch (set.setType) {
        SetType.warmup => 0.75,
        SetType.failure => 1.1,
        _ => 1.0,
      };
    }
    final net = (met - 1).clamp(0.0, 30.0);
    return net * restKcalPerHour(profile) * seconds / 3600;
  }

  static double _setSeconds(WorkoutSetLog s) => s.isTimed
      ? s.reps.toDouble()
      : s.reps * secondsPerRep + setupSecondsPerSet;

  /// Seconds that finished sets account for.
  static double countedSetSeconds(List<WorkoutSetLog> sets) => sets
      .where((s) => s.completed)
      .fold(0.0, (sum, s) => sum + _setSeconds(s));

  /// Net kcal for one exercise (its finished sets only).
  static double exerciseKcal({
    required String exerciseId,
    required WorkoutSession session,
    required Map<String, Exercise> exerciseById,
    required UserProfile profile,
  }) {
    final ex = exerciseById[exerciseId];
    var total = 0.0;
    for (final s in session.setLogs) {
      if (s.exerciseId == exerciseId) {
        total += setKcal(set: s, exercise: ex, profile: profile);
      }
    }
    return total;
  }

  /// Net kcal for the whole session so far (or when finished).
  ///
  /// Finished sets + rest between sets + any other session time (warm-up,
  /// stretching, setup), all above resting.
  static int sessionKcal({
    required WorkoutSession session,
    required Map<String, Exercise> exerciseById,
    required UserProfile profile,
    int? elapsedSeconds,
  }) {
    final perHour = restKcalPerHour(profile);
    var kcal = 0.0;
    for (final s in session.setLogs) {
      kcal += setKcal(
        set: s,
        exercise: exerciseById[s.exerciseId],
        profile: profile,
      );
    }
    final elapsed = (elapsedSeconds ?? session.elapsedSeconds).toDouble();
    final setSeconds = countedSetSeconds(session.setLogs);
    final rest = session.restSeconds.toDouble();
    kcal += (betweenSetsMet - 1) * perHour * rest / 3600;
    final other = elapsed - setSeconds - rest;
    if (other > 0) {
      kcal += (otherTimeMet - 1) * perHour * other / 3600;
    }
    return kcal.round();
  }
}
