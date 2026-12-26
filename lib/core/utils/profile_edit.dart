import '../models/fitness_models.dart';
import 'goal_weight.dart';
import 'health_calculators.dart';

/// Pure rules for editing the profile after setup.
///
/// Everything the app calculates (BMR, TDEE, calories, protein, water, diet
/// targets, BMI) is derived from [UserProfile], so a saved edit is picked up
/// everywhere at once. This class only decides what has to change *with* the
/// edit so the stored profile stays consistent.
abstract final class ProfileEdit {
  /// A message when [draft] cannot be saved, else null.
  static String? validate(UserProfile draft) {
    if (draft.heightCm < HealthCalculators.minHeightCm ||
        draft.heightCm > HealthCalculators.maxHeightCm) {
      return 'Height must be between ${HealthCalculators.minHeightCm.round()} and ${HealthCalculators.maxHeightCm.round()} cm.';
    }
    if (draft.weightKg < HealthCalculators.minWeightKg ||
        draft.weightKg > HealthCalculators.maxWeightKg) {
      return 'Weight must be between ${HealthCalculators.minWeightKg.round()} and ${HealthCalculators.maxWeightKg.round()} kg.';
    }
    final goal = draft.goalWeightKg;
    if (draft.goalType != GoalType.maintain) {
      // Without a goal weight the check still catches a losing goal at the
      // lowest healthy weight.
      return GoalWeight.check(
        goal: draft.goalType,
        currentKg: draft.weightKg,
        goalKg:
            goal ??
            GoalWeight.suggest(
              goal: draft.goalType,
              weightKg: draft.weightKg,
              heightCm: draft.heightCm,
            ) ??
            draft.weightKg,
        heightCm: draft.heightCm,
      ).error;
    }
    return null;
  }

  /// The profile to store: [edited] with the knock-on changes applied.
  ///
  /// - A blank name becomes "Athlete".
  /// - Changing goal, pace, weight or height drops the weekly calorie tweak,
  ///   because it was tuned to the old numbers.
  /// - Maintenance has no goal weight; a lose/gain goal always gets one that
  ///   points the right way (kept if still valid, else a fresh suggestion).
  static UserProfile normalise(UserProfile original, UserProfile edited) {
    var next = edited.copyWith(
      name: edited.name.trim().isEmpty ? 'Athlete' : edited.name.trim(),
      goalPace: GoalPace.fitFor(edited.goalType, edited.goalPace),
    );

    // Keep the Recomp goal in step with the goal chosen here, so protein,
    // calories and the Recomp tab never point in different directions.
    if (original.goalType != next.goalType) {
      next = switch (next.goalType) {
        // Lose fat and Gain muscle are the Recomp tab's cut and lean bulk;
        // plain weight loss or gain has no body-composition goal.
        GoalType.fatLoss => next.copyWith(bodyGoal: BodyGoal.cut),
        GoalType.gain => next.copyWith(bodyGoal: BodyGoal.leanBulk),
        GoalType.lose ||
        GoalType.weightGain => next.copyWith(clearBodyGoal: true),
        GoalType.maintain =>
          next.bodyGoal == BodyGoal.recomp
              ? next
              : next.copyWith(clearBodyGoal: true),
      };
    }

    final goalChanged =
        original.goalType != next.goalType ||
        original.goalPace != next.goalPace;
    final bodyChanged =
        original.weightKg != next.weightKg ||
        original.heightCm != next.heightCm;
    if (goalChanged || bodyChanged) {
      next = next.copyWith(calorieAdjustmentKcal: 0);
    }

    if (next.goalType == GoalType.maintain) {
      return next.copyWith(clearGoalWeight: true);
    }
    final goal = next.goalWeightKg;
    final valid =
        goal != null &&
        GoalWeight.check(
          goal: next.goalType,
          currentKg: next.weightKg,
          goalKg: goal,
          heightCm: next.heightCm,
        ).isValid;
    if (!valid) {
      final suggested = GoalWeight.suggest(
        goal: next.goalType,
        weightKg: next.weightKg,
        heightCm: next.heightCm,
      );
      return suggested == null
          ? next.copyWith(clearGoalWeight: true)
          : next.copyWith(goalWeightKg: suggested);
    }
    return next;
  }

  /// True when anything the user can edit here differs.
  static bool changed(UserProfile a, UserProfile b) =>
      a.name != b.name ||
      a.sex != b.sex ||
      a.birthYear != b.birthYear ||
      a.birthDate != b.birthDate ||
      a.heightCm != b.heightCm ||
      a.weightKg != b.weightKg ||
      a.activityLevel != b.activityLevel ||
      a.goalType != b.goalType ||
      a.goalPace != b.goalPace ||
      a.goalWeightKg != b.goalWeightKg ||
      a.unitSystem != b.unitSystem;
}
