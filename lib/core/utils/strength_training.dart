import '../models/fitness_models.dart';

/// The "Strength training" list: gym and home exercises that build muscle
/// against resistance (weights, machines, cables, bands or body weight),
/// without jumps, sprints and other cardio drills.
abstract final class StrengthTraining {
  static final RegExp _notStrength = RegExp(
    r'\bjump|sprint|skip|jumping jack|mountain climber|air bike|'
    r'battling rope|\bhop\b|hop-|burpee|leap|rocket|stride|cone|run release',
    caseSensitive: false,
  );

  static bool isStrength(Exercise e) =>
      (e.category == WorkoutCategory.gym ||
          e.category == WorkoutCategory.home) &&
      !_notStrength.hasMatch(e.name);

  /// [items] split by body part, in the usual order (chest, back, legs...),
  /// keeping each part's own order. Empty parts are left out.
  static List<(MuscleGroup, List<Exercise>)> byBodyPart(List<Exercise> items) {
    return [
      for (final m in MuscleGroup.values)
        if (items.any((e) => e.muscleGroup == m))
          (m, items.where((e) => e.muscleGroup == m).toList()),
    ];
  }
}
