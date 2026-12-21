import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/workout_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

List<Exercise> _load() =>
    (jsonDecode(File('assets/data/exercises.json').readAsStringSync()) as List)
        .whereType<Map>()
        .map(Exercise.fromMap)
        .toList();

void main() {
  final all = _load();
  List<Exercise> inCat(WorkoutCategory c) =>
      all.where((e) => e.category == c).toList();

  test('ids are unique and every entry has instructions and a real image', () {
    final ids = all.map((e) => e.id).toList();
    expect(ids.toSet().length, ids.length);
    for (final e in all) {
      expect(e.instructions, isNotEmpty, reason: e.id);
      // The one conceptual step (light ramp-up sets) has no picture.
      if (e.id != 'wu_light_first_sets') {
        expect(e.imageAssetPaths, isNotEmpty, reason: e.id);
      }
      for (final path in e.imageAssetPaths) {
        expect(File(path).existsSync(), isTrue, reason: '${e.id}: $path');
      }
    }
  });

  test(
    'original exercises are still there (saved plans and history use them)',
    () {
      final ids = all.map((e) => e.id).toSet();
      for (final id in [
        'barbell_bench_press_medium_grip',
        'barbell_full_squat',
        'pushups',
        'plank',
        'wu_light_cardio',
        'cd_chest_stretch',
      ]) {
        expect(ids, contains(id));
      }
    },
  );

  test('gym library covers every body part with plenty of choice', () {
    final gym = inCat(WorkoutCategory.gym);
    expect(gym.length, greaterThanOrEqualTo(150));
    for (final m in [
      MuscleGroup.chest,
      MuscleGroup.back,
      MuscleGroup.legs,
      MuscleGroup.shoulders,
      MuscleGroup.arms,
      MuscleGroup.core,
    ]) {
      expect(
        gym.where((e) => e.muscleGroup == m).length,
        greaterThanOrEqualTo(15),
        reason: m.label,
      );
    }
  });

  test(
    'every level has exercises, including Advanced (filter is never empty)',
    () {
      final gym = inCat(WorkoutCategory.gym);
      for (final d in DifficultyLevel.values) {
        expect(
          gym.where((e) => e.difficulty == d),
          isNotEmpty,
          reason: d.label,
        );
      }
      expect(
        all.where((e) => e.difficulty == DifficultyLevel.advanced).length,
        greaterThanOrEqualTo(15),
      );
    },
  );

  test('home, cardio, warm-up and stretch libraries are populated', () {
    expect(inCat(WorkoutCategory.home).length, greaterThanOrEqualTo(30));
    expect(inCat(WorkoutCategory.cardio).length, greaterThanOrEqualTo(10));
    expect(inCat(WorkoutCategory.warmup).length, greaterThanOrEqualTo(8));
    final stretches = inCat(WorkoutCategory.cooldown);
    expect(stretches.length, greaterThanOrEqualTo(60));
    for (final m in [
      MuscleGroup.chest,
      MuscleGroup.back,
      MuscleGroup.legs,
      MuscleGroup.shoulders,
      MuscleGroup.arms,
      MuscleGroup.core,
    ]) {
      expect(
        stretches.where((e) => e.muscleGroup == m).length,
        greaterThanOrEqualTo(4),
        reason: 'stretches for ${m.label}',
      );
    }
  });

  test('cardio and stretches are timed; durations convert to seconds', () {
    final cardio = inCat(WorkoutCategory.cardio).first;
    expect(WorkoutAnalytics.isTimedExercise(cardio), isTrue);
    expect(WorkoutAnalytics.timedTargetSeconds(cardio), 20 * 60);

    final stretch = inCat(WorkoutCategory.cooldown)
        .firstWhere((e) => e.defaultReps == '30 sec hold');
    expect(WorkoutAnalytics.isTimedExercise(stretch), isTrue);
    expect(WorkoutAnalytics.timedTargetSeconds(stretch), 30);

    final bench = all.firstWhere(
      (e) => e.id == 'barbell_bench_press_medium_grip',
    );
    expect(WorkoutAnalytics.isTimedExercise(bench), isFalse);
  });

  test('duration formatting', () {
    expect(WorkoutAnalytics.formatDuration(45), '45 s');
    expect(WorkoutAnalytics.formatDuration(1200), '20 min');
    expect(WorkoutAnalytics.formatDuration(90), '1 min 30 s');
  });

  test('cool-down gives a stretch for each muscle trained', () {
    final back = all.firstWhere(
      (e) =>
          e.category == WorkoutCategory.gym &&
          e.muscleGroup == MuscleGroup.back,
    );
    final biceps = all.firstWhere(
      (e) =>
          e.category == WorkoutCategory.gym &&
          e.muscleGroup == MuscleGroup.arms,
    );
    final plan = HealthCalculators.selectWarmupAndCooldown(
      allExercises: all,
      routineExercises: [back, biceps],
    );
    expect(plan.cooldowns.any((c) => c.targetsAny({MuscleGroup.back})), isTrue);
    expect(plan.cooldowns.any((c) => c.targetsAny({MuscleGroup.arms})), isTrue);
    expect(plan.cooldowns.length, lessThanOrEqualTo(5));
    expect(plan.warmups, isNotEmpty);
  });

  test('only warm-ups are excluded from plans; cardio and stretches can be planned', () {
    expect(WorkoutCategory.gym.isPlannable, isTrue);
    expect(WorkoutCategory.cardio.isPlannable, isTrue);
    expect(WorkoutCategory.cooldown.isPlannable, isTrue);
    expect(WorkoutCategory.warmup.isPlannable, isFalse);
  });
}
