import '../models/fitness_models.dart';
import 'workout_analytics.dart';

/// What a day of a custom split trains.
enum SplitFocus {
  rest('Rest'),
  push('Push'),
  pull('Pull'),
  legs('Legs'),
  upper('Upper'),
  lower('Lower'),
  fullBody('Full body'),
  chest('Chest'),
  back('Back'),
  shoulders('Shoulders'),
  arms('Arms'),
  core('Core'),
  cardio('Cardio'),
  custom('Custom');

  const SplitFocus(this.label);
  final String label;
}

/// One weekday of a split being built.
class CustomSplitDay {
  const CustomSplitDay({
    required this.weekday,
    required this.focus,
    this.name = '',
    this.existing = const [],
  });

  final int weekday;
  final SplitFocus focus;

  /// The day's name when [focus] is [SplitFocus.custom].
  final String name;

  /// Exercises already planned for this day, kept when its focus does not
  /// change (so editing the split never wipes work done in the day editor).
  final List<PlannedExercise> existing;

  String get label => focus == SplitFocus.custom
      ? (name.trim().isEmpty ? 'Workout' : name.trim())
      : focus.label;

  CustomSplitDay copyWith({SplitFocus? focus, String? name}) => CustomSplitDay(
    weekday: weekday,
    focus: focus ?? this.focus,
    name: name ?? this.name,
    existing: existing,
  );
}

/// Builds a week plan from a focus per day. Pure, so it is unit-tested.
abstract final class CustomSplit {
  static PlannedExercise _p(
    String id, {
    int sets = 3,
    int min = 8,
    int max = 12,
    int rest = 90,
  }) => PlannedExercise(
    exerciseId: id,
    targetSets: sets,
    targetRepsMin: min,
    targetRepsMax: max,
    restSeconds: rest,
  );

  /// A sensible starting list for each focus; every day can be changed
  /// later in the day editor.
  static List<PlannedExercise> exercisesFor(SplitFocus focus) =>
      switch (focus) {
        SplitFocus.rest || SplitFocus.custom => const [],
        SplitFocus.push => [
          _p('barbell_bench_press_medium_grip', sets: 4, min: 6, max: 10),
          _p('incline_dumbbell_press'),
          _p('dumbbell_shoulder_press'),
          _p('side_lateral_raise', min: 12, max: 15, rest: 60),
          _p('triceps_pushdown', min: 10, max: 15, rest: 60),
        ],
        SplitFocus.pull => [
          _p('wide_grip_lat_pulldown', sets: 4),
          _p('bent_over_barbell_row'),
          _p('seated_cable_rows'),
          _p('face_pull', min: 12, max: 15, rest: 60),
          _p('barbell_curl', rest: 60),
        ],
        SplitFocus.legs => [
          _p('barbell_full_squat', sets: 4, min: 6, max: 10, rest: 120),
          _p('romanian_deadlift'),
          _p('leg_press', min: 10, max: 15),
          _p('lying_leg_curls', rest: 60),
          _p('standing_calf_raises', min: 12, max: 15, rest: 45),
        ],
        SplitFocus.upper => [
          _p('barbell_bench_press_medium_grip', sets: 4, min: 6, max: 10),
          _p('bent_over_barbell_row', sets: 4),
          _p('dumbbell_shoulder_press'),
          _p('wide_grip_lat_pulldown'),
          _p('barbell_curl', rest: 60),
          _p('triceps_pushdown', rest: 60),
        ],
        SplitFocus.lower => [
          _p('barbell_full_squat', sets: 4, min: 6, max: 10, rest: 120),
          _p('romanian_deadlift'),
          _p('leg_extensions', min: 10, max: 15, rest: 60),
          _p('lying_leg_curls', rest: 60),
          _p('standing_calf_raises', min: 12, max: 15, rest: 45),
          _p('plank', sets: 3, min: 30, max: 45, rest: 45),
        ],
        SplitFocus.fullBody => [
          _p('barbell_full_squat', min: 6, max: 10, rest: 120),
          _p('barbell_bench_press_medium_grip', min: 6, max: 10),
          _p('bent_over_barbell_row'),
          _p('dumbbell_shoulder_press'),
          _p('plank', min: 30, max: 45, rest: 45),
        ],
        SplitFocus.chest => [
          _p('barbell_bench_press_medium_grip', sets: 4, min: 6, max: 10),
          _p('incline_dumbbell_press'),
          _p('dumbbell_flyes', rest: 60),
          _p('cable_crossover', min: 12, max: 15, rest: 60),
          _p('dips_chest_version', rest: 60),
        ],
        SplitFocus.back => [
          _p('pullups', min: 6, max: 10),
          _p('wide_grip_lat_pulldown'),
          _p('bent_over_barbell_row'),
          _p('one_arm_dumbbell_row'),
          _p('face_pull', min: 12, max: 15, rest: 60),
        ],
        SplitFocus.shoulders => [
          _p('dumbbell_shoulder_press', sets: 4),
          _p('side_lateral_raise', min: 12, max: 15, rest: 60),
          _p('face_pull', min: 12, max: 15, rest: 60),
          _p('upright_barbell_row'),
        ],
        SplitFocus.arms => [
          _p('barbell_curl'),
          _p('hammer_curls', rest: 60),
          _p('triceps_pushdown', rest: 60),
          _p('ez_bar_skullcrusher'),
        ],
        SplitFocus.core => [
          _p('plank', min: 30, max: 60, rest: 45),
          _p('crunches', min: 15, max: 20, rest: 45),
          _p('hanging_leg_raise', rest: 60),
          _p('russian_twist', min: 15, max: 20, rest: 45),
        ],
        SplitFocus.cardio => [
          _p('walking_treadmill', sets: 1, min: 20, max: 30, rest: 60),
          _p('rope_jumping', sets: 3, min: 60, max: 90, rest: 60),
          _p('mountain_climbers', sets: 3, min: 20, max: 30, rest: 45),
        ],
      };

  /// The focus a saved day label stands for ("push day" is push).
  static SplitFocus focusFor(String label, {required bool isRestDay}) {
    if (isRestDay) return SplitFocus.rest;
    final l = label.trim().toLowerCase().replaceAll(RegExp(r'\s*day$'), '');
    for (final f in SplitFocus.values) {
      if (f == SplitFocus.custom || f == SplitFocus.rest) continue;
      final name = f.label.toLowerCase();
      // "leg day" is Legs, "arm day" is Arms.
      if (l == name || '${l}s' == name) return f;
    }
    if (l == 'full body' || l == 'fullbody') return SplitFocus.fullBody;
    return SplitFocus.custom;
  }

  /// The current week as editable days.
  static List<CustomSplitDay> fromWeek(List<WorkoutRoutine> week) => [
    for (var i = 0; i < 7; i++)
      () {
        final r = i < week.length ? week[i] : null;
        final rest = r == null || r.isRestDay;
        final focus = r == null
            ? SplitFocus.rest
            : focusFor(r.displayLabel, isRestDay: rest);
        return CustomSplitDay(
          weekday: i + 1,
          focus: focus,
          name: focus == SplitFocus.custom ? r!.displayLabel : '',
          existing: rest ? const [] : r.effectivePlannedExercises,
        );
      }(),
  ];

  static int trainingDays(List<CustomSplitDay> days) =>
      days.where((d) => d.focus != SplitFocus.rest).length;

  static String summary(List<CustomSplitDay> days) {
    final t = trainingDays(days);
    final r = days.length - t;
    return '$t training day${t == 1 ? '' : 's'}, $r rest day${r == 1 ? '' : 's'}';
  }

  /// The plan to save. A day keeps its planned exercises when it already
  /// had some for the same label; otherwise it gets the focus's list.
  static SplitProgramTemplate build(
    List<CustomSplitDay> days, {
    Map<int, String> previousLabels = const {},
  }) => SplitProgramTemplate(
    id: 'split_custom',
    name: 'Custom split',
    subtitle: summary(days),
    days: [
      for (final d in days)
        SplitDayTemplate(
          weekday: d.weekday,
          dayLabel: d.focus == SplitFocus.rest ? 'Rest day' : d.label,
          isRestDay: d.focus == SplitFocus.rest,
          plannedExercises: d.focus == SplitFocus.rest
              ? const []
              : (d.existing.isNotEmpty &&
                    previousLabels[d.weekday]?.toLowerCase() ==
                        d.label.toLowerCase())
              ? d.existing
              : exercisesFor(d.focus),
        ),
    ],
  );
}
