import 'dart:math' as math;

import '../models/fitness_models.dart';

class SessionPrBadge {
  const SessionPrBadge({
    required this.exerciseId,
    required this.exerciseName,
    required this.label,
    required this.weightKg,
    required this.reps,
  });

  final String exerciseId;
  final String exerciseName;
  final String label;
  final double weightKg;
  final int reps;
}

class ExerciseSessionSummary {
  const ExerciseSessionSummary({
    required this.exerciseId,
    required this.exerciseName,
    required this.sets,
    required this.totalReps,
    required this.volumeKg,
    required this.bestWeightKg,
  });

  final String exerciseId;
  final String exerciseName;
  final List<WorkoutSetLog> sets;
  final int totalReps;
  final double volumeKg;
  final double bestWeightKg;
}

class SessionSummaryReport {
  const SessionSummaryReport({
    required this.durationSeconds,
    required this.activeSeconds,
    required this.restSeconds,
    required this.exerciseCount,
    required this.completedSets,
    required this.totalReps,
    required this.totalVolumeKg,
    required this.exerciseTables,
    required this.prs,
  });

  final int durationSeconds;
  final int activeSeconds;
  final int restSeconds;
  final int exerciseCount;
  final int completedSets;
  final int totalReps;
  final double totalVolumeKg;
  final List<ExerciseSessionSummary> exerciseTables;
  final List<SessionPrBadge> prs;
}

class ExerciseHistoryPoint {
  const ExerciseHistoryPoint({
    required this.sessionId,
    required this.date,
    required this.bestWeightKg,
    required this.bestE1rmKg,
    required this.volumeKg,
    required this.completedSets,
  });

  final String sessionId;
  final DateTime date;
  final double bestWeightKg;
  final double bestE1rmKg;
  final double volumeKg;
  final List<WorkoutSetLog> completedSets;
}

class ExerciseProgressReport {
  const ExerciseProgressReport({
    required this.points,
    required this.heaviestWeightKg,
    required this.mostRepsWeightKg,
    required this.mostRepsCount,
    required this.bestE1rmKg,
    required this.bestSessionVolumeKg,
  });

  final List<ExerciseHistoryPoint> points;
  final double heaviestWeightKg;
  final double mostRepsWeightKg;
  final int mostRepsCount;
  final double bestE1rmKg;
  final double bestSessionVolumeKg;
}

class WeeklyWorkoutStat {
  const WeeklyWorkoutStat({
    required this.weekStart,
    required this.label,
    required this.workoutCount,
    required this.totalVolumeKg,
  });

  final DateTime weekStart;
  final String label;
  final int workoutCount;
  final double totalVolumeKg;
}

class SplitDayTemplate {
  const SplitDayTemplate({
    required this.weekday,
    required this.dayLabel,
    required this.isRestDay,
    required this.plannedExercises,
  });

  final int weekday;
  final String dayLabel;
  final bool isRestDay;
  final List<PlannedExercise> plannedExercises;
}

class SplitProgramTemplate {
  const SplitProgramTemplate({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.days,
  });

  final String id;
  final String name;
  final String subtitle;
  final List<SplitDayTemplate> days;
}

/// Pure analytics, prefill, PR detection, and weekly split builders for workouts.
abstract final class WorkoutAnalytics {
  static const List<String> weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> weekdayShortNames = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static String dayPlanId(int weekday) => 'week_day_$weekday';

  /// Epley estimated 1-rep max: weight * (1 + reps / 30).
  static double calculateE1rm(double weightKg, int reps) {
    if (weightKg <= 0 || reps <= 0) return 0;
    if (reps == 1) return weightKg;
    return weightKg * (1.0 + (reps / 30.0));
  }

  /// A plan entry for [ex] using its own defaults ("8-12 reps" -> 8 to 12).
  static PlannedExercise plannedFor(Exercise ex) {
    final nums = RegExp(r'\d+')
        .allMatches(ex.defaultReps)
        .map((m) => int.parse(m.group(0)!))
        .toList();
    var lo = 8;
    var hi = 12;
    if (!isTimedExercise(ex) && nums.isNotEmpty) {
      lo = nums.first;
      hi = nums.length > 1 ? nums[1] : nums.first;
      if (hi < lo) hi = lo;
    }
    return PlannedExercise(
      exerciseId: ex.id,
      targetSets: ex.defaultSets,
      targetRepsMin: lo,
      targetRepsMax: hi,
      restSeconds: ex.restSeconds,
    );
  }

  static bool isTimedExercise(Exercise? ex) {
    if (ex == null) return false;
    final lower = ex.defaultReps.toLowerCase();
    return ex.id == 'plank' ||
        lower.contains('sec') ||
        lower.contains('min') ||
        RegExp(r'\d+\s*s\b').hasMatch(lower);
  }

  /// Target duration in seconds for a timed exercise ("30 sec hold" -> 30,
  /// "20 min" -> 1200). Falls back to [fallback] when no number is present.
  static int timedTargetSeconds(Exercise? ex, {int fallback = 30}) {
    final text = (ex?.defaultReps ?? '').toLowerCase();
    final n = int.tryParse(RegExp(r'\d+').firstMatch(text)?.group(0) ?? '');
    if (n == null || n <= 0) return fallback;
    return text.contains('min') ? n * 60 : n;
  }

  /// "20 min", "1 min 30 s" or "45 s" for a duration in seconds.
  static String formatDuration(int seconds) {
    if (seconds < 60) return '$seconds s';
    final m = seconds ~/ 60;
    final r = seconds % 60;
    return r == 0 ? '$m min' : '$m min $r s';
  }

  /// Looks up the most recent finished session matching [routineId] and returns
  /// the recorded [WorkoutSetLog] for [exerciseId] at [setIndex], or null.
  static WorkoutSetLog? findPreviousSetForDayPlan({
    required List<WorkoutSession> sessions,
    required String routineId,
    required String exerciseId,
    required int setIndex,
  }) {
    final finished =
        sessions
            .where((s) => !s.isInProgress && s.routineId == routineId)
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    for (final session in finished) {
      for (final log in session.setLogs) {
        if (log.exerciseId == exerciseId && log.setIndex == setIndex) {
          return log;
        }
      }
    }
    return null;
  }

  /// Returns all sets for [exerciseId] from the last finished session of [routineId].
  static List<WorkoutSetLog> findPreviousExerciseSetsForDayPlan({
    required List<WorkoutSession> sessions,
    required String routineId,
    required String exerciseId,
  }) {
    final finished =
        sessions
            .where((s) => !s.isInProgress && s.routineId == routineId)
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    for (final session in finished) {
      final matching =
          session.setLogs.where((l) => l.exerciseId == exerciseId).toList()
            ..sort((a, b) => a.setIndex.compareTo(b.setIndex));
      if (matching.isNotEmpty) return matching;
    }
    return const [];
  }

  /// Builds initial [WorkoutSetLog] list prefilled from the last session of the
  /// same day plan (`routineId`). First-time sessions leave `weightKg` as null
  /// (never inventing fake weights) and use the planned target reps.
  static List<WorkoutSetLog> buildInitialSetLogsForSession({
    required String routineId,
    required List<PlannedExercise> plannedExercises,
    required Map<String, Exercise> exerciseById,
    required List<WorkoutSession> historySessions,

    /// Start each exercise with at most this many sets (the person adds more
    /// with Add set). Null uses the planned number of sets.
    int? startingSets,
  }) {
    final logs = <WorkoutSetLog>[];
    for (final planned in plannedExercises) {
      final ex = exerciseById[planned.exerciseId];
      final timed = isTimedExercise(ex);
      final defaultTargetReps = timed
          ? timedTargetSeconds(ex)
          : (planned.targetRepsMax > 0
                ? planned.targetRepsMax
                : planned.targetRepsMin);

      final count = startingSets == null
          ? planned.targetSets
          : math.min(planned.targetSets, startingSets);
      for (var i = 0; i < count; i++) {
        final prev = findPreviousSetForDayPlan(
          sessions: historySessions,
          routineId: routineId,
          exerciseId: planned.exerciseId,
          setIndex: i,
        );
        logs.add(
          WorkoutSetLog(
            exerciseId: planned.exerciseId,
            setIndex: i,
            reps: prev?.reps ?? defaultTargetReps,
            weightKg: prev?.weightKg,
            completed: false,
            setType: prev?.setType ?? SetType.working,
            isTimed: timed,
          ),
        );
      }
    }
    return logs;
  }

  /// Progressive overload hint when starting an exercise:
  /// - If all completed working sets from last session hit >= targetRepsMax at
  ///   a non-zero uniform weight -> "+2.5 kg today" (or "+5 lb today").
  /// - Otherwise if prior sets exist -> "Aim for 1 more rep than last time".
  static String? suggestProgressiveOverload({
    required PlannedExercise planned,
    required List<WorkoutSetLog> previousSets,
    UnitSystem unitSystem = UnitSystem.metric,
  }) {
    final completed = previousSets
        .where((s) => s.completed && s.setType == SetType.working)
        .toList();
    if (completed.isEmpty) return null;

    final target = planned.targetRepsMax > 0
        ? planned.targetRepsMax
        : planned.targetRepsMin;
    final allHitTop = completed.every((s) => s.reps >= target);
    final weights = completed.map((s) => s.effectiveWeightKg).toSet();
    final hasWeighted = weights.isNotEmpty && weights.every((w) => w > 0);

    if (allHitTop && hasWeighted && weights.length == 1) {
      return unitSystem == UnitSystem.imperial
          ? '+5 lb today'
          : '+2.5 kg today';
    }
    return 'Aim for 1 more rep than last time';
  }

  /// Detects personal records beaten in [session] relative to [priorSessions].
  static List<SessionPrBadge> detectSessionPrs({
    required WorkoutSession session,
    required List<WorkoutSession> priorSessions,
    required Map<String, String> exerciseNameById,
  }) {
    final history = priorSessions
        .where((s) => s.id != session.id && !s.isInProgress)
        .toList();

    final prevBestWeight = <String, double>{};
    final prevBestE1rm = <String, double>{};
    final prevBestVolume = <String, double>{};

    for (final s in history) {
      final sessionExVol = <String, double>{};
      for (final log in s.setLogs.where((l) => l.completed)) {
        final w = log.effectiveWeightKg;
        if (w <= 0) continue;
        if (w > (prevBestWeight[log.exerciseId] ?? 0)) {
          prevBestWeight[log.exerciseId] = w;
        }
        final e1rm = calculateE1rm(w, log.reps);
        if (e1rm > (prevBestE1rm[log.exerciseId] ?? 0)) {
          prevBestE1rm[log.exerciseId] = e1rm;
        }
        sessionExVol[log.exerciseId] =
            (sessionExVol[log.exerciseId] ?? 0) + (w * log.reps);
      }
      for (final entry in sessionExVol.entries) {
        if (entry.value > (prevBestVolume[entry.key] ?? 0)) {
          prevBestVolume[entry.key] = entry.value;
        }
      }
    }

    final prs = <SessionPrBadge>[];
    final byEx = <String, List<WorkoutSetLog>>{};
    for (final log in session.setLogs.where((l) => l.completed)) {
      byEx.putIfAbsent(log.exerciseId, () => []).add(log);
    }

    for (final entry in byEx.entries) {
      final exId = entry.key;
      final exName = exerciseNameById[exId] ?? exId;
      WorkoutSetLog? topWeightSet;
      WorkoutSetLog? topE1rmSet;
      var bestE1rm = 0.0;
      var exVol = 0.0;

      for (final log in entry.value) {
        final w = log.effectiveWeightKg;
        if (w <= 0) continue;
        exVol += w * log.reps;
        if (topWeightSet == null || w > topWeightSet.effectiveWeightKg) {
          topWeightSet = log;
        }
        final e1rm = calculateE1rm(w, log.reps);
        if (e1rm > bestE1rm) {
          bestE1rm = e1rm;
          topE1rmSet = log;
        }
      }

      if (topWeightSet != null &&
          topWeightSet.effectiveWeightKg > (prevBestWeight[exId] ?? 0)) {
        prs.add(
          SessionPrBadge(
            exerciseId: exId,
            exerciseName: exName,
            label: 'New best',
            weightKg: topWeightSet.effectiveWeightKg,
            reps: topWeightSet.reps,
          ),
        );
      } else if (topE1rmSet != null && bestE1rm > (prevBestE1rm[exId] ?? 0)) {
        prs.add(
          SessionPrBadge(
            exerciseId: exId,
            exerciseName: exName,
            label: 'Best e1RM',
            weightKg: topE1rmSet.effectiveWeightKg,
            reps: topE1rmSet.reps,
          ),
        );
      } else if (exVol > 0 && exVol > (prevBestVolume[exId] ?? 0)) {
        prs.add(
          SessionPrBadge(
            exerciseId: exId,
            exerciseName: exName,
            label: 'Best volume',
            weightKg: exVol,
            reps: entry.value.length,
          ),
        );
      }
    }
    return prs;
  }

  static SessionSummaryReport computeSessionSummary({
    required WorkoutSession session,
    required List<WorkoutSession> allSessions,
    required Map<String, String> exerciseNameById,
  }) {
    final orderedIds = <String>[];
    for (final s in session.setLogs) {
      if (!orderedIds.contains(s.exerciseId)) orderedIds.add(s.exerciseId);
    }

    final tables = <ExerciseSessionSummary>[];
    for (final exId in orderedIds) {
      final exSets = session.setLogs.where((l) => l.exerciseId == exId).toList()
        ..sort((a, b) => a.setIndex.compareTo(b.setIndex));
      final completed = exSets.where((l) => l.completed).toList();
      final totalReps = completed
          .where((l) => !l.isTimed)
          .fold(0, (s, l) => s + l.reps);
      final vol = completed.fold(
        0.0,
        (s, l) => s + (l.reps * l.effectiveWeightKg),
      );
      final bestW = completed.fold(
        0.0,
        (m, l) => math.max(m, l.effectiveWeightKg),
      );
      tables.add(
        ExerciseSessionSummary(
          exerciseId: exId,
          exerciseName: exerciseNameById[exId] ?? exId,
          sets: exSets,
          totalReps: totalReps,
          volumeKg: vol,
          bestWeightKg: bestW,
        ),
      );
    }

    final prs = detectSessionPrs(
      session: session,
      priorSessions: allSessions,
      exerciseNameById: exerciseNameById,
    );

    return SessionSummaryReport(
      durationSeconds: session.elapsedSeconds,
      activeSeconds: session.activeSeconds,
      restSeconds: session.restSeconds,
      exerciseCount: orderedIds.length,
      completedSets: session.completedSets,
      totalReps: session.totalReps,
      totalVolumeKg: session.totalVolumeKg,
      exerciseTables: tables,
      prs: prs,
    );
  }

  static ExerciseProgressReport computeExerciseProgress({
    required String exerciseId,
    required List<WorkoutSession> sessions,
  }) {
    final finished = sessions.where((s) => !s.isInProgress).toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));

    final points = <ExerciseHistoryPoint>[];
    var heaviest = 0.0;
    var mostRepsWeight = 0.0;
    var mostRepsCount = 0;
    var bestE1rm = 0.0;
    var bestVol = 0.0;

    for (final s in finished) {
      final exSets =
          s.setLogs
              .where((l) => l.exerciseId == exerciseId && l.completed)
              .toList()
            ..sort((a, b) => a.setIndex.compareTo(b.setIndex));
      if (exSets.isEmpty) continue;

      var sessWeight = 0.0;
      var sessE1rm = 0.0;
      var sessVol = 0.0;

      for (final log in exSets) {
        final w = log.effectiveWeightKg;
        if (w > sessWeight) sessWeight = w;
        if (w > heaviest) heaviest = w;
        if (log.reps > mostRepsCount ||
            (log.reps == mostRepsCount && w > mostRepsWeight)) {
          mostRepsCount = log.reps;
          mostRepsWeight = w;
        }
        final e1rm = calculateE1rm(w, log.reps);
        if (e1rm > sessE1rm) sessE1rm = e1rm;
        if (e1rm > bestE1rm) bestE1rm = e1rm;
        sessVol += w * log.reps;
      }
      if (sessVol > bestVol) bestVol = sessVol;

      points.add(
        ExerciseHistoryPoint(
          sessionId: s.id,
          date: s.startedAt,
          bestWeightKg: sessWeight,
          bestE1rmKg: sessE1rm,
          volumeKg: sessVol,
          completedSets: exSets,
        ),
      );
    }

    return ExerciseProgressReport(
      points: points,
      heaviestWeightKg: heaviest,
      mostRepsWeightKg: mostRepsWeight,
      mostRepsCount: mostRepsCount,
      bestE1rmKg: bestE1rm,
      bestSessionVolumeKg: bestVol,
    );
  }

  static List<WeeklyWorkoutStat> computeWeeklyWorkoutStats({
    required List<WorkoutSession> sessions,
    required DateTime today,
    int weeks = 6,
  }) {
    final finished = sessions.where((s) => !s.isInProgress).toList();
    final todayMidnight = DateTime(today.year, today.month, today.day);
    final thisMonday = todayMidnight.subtract(
      Duration(days: today.weekday - 1),
    );

    final stats = <WeeklyWorkoutStat>[];
    for (var i = weeks - 1; i >= 0; i--) {
      final weekStart = thisMonday.subtract(Duration(days: i * 7));
      final weekEnd = weekStart.add(const Duration(days: 7));
      final inWeek = finished.where((s) {
        final d = DateTime(
          s.startedAt.year,
          s.startedAt.month,
          s.startedAt.day,
        );
        return !d.isBefore(weekStart) && d.isBefore(weekEnd);
      }).toList();
      final totalVol = inWeek.fold(0.0, (sum, s) => sum + s.totalVolumeKg);
      stats.add(
        WeeklyWorkoutStat(
          weekStart: weekStart,
          label: '${weekStart.day}/${weekStart.month}',
          workoutCount: inWeek.length,
          totalVolumeKg: totalVol,
        ),
      );
    }
    return stats;
  }

  /// Four ready-to-apply weekly splits matching bundled exercises.
  static List<SplitProgramTemplate> starterSplitTemplates() {
    PlannedExercise p(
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

    return [
      SplitProgramTemplate(
        id: 'split_ppl',
        name: 'Push / Pull / Legs',
        subtitle: '6 training days, Sunday rest',
        days: [
          SplitDayTemplate(
            weekday: 1,
            dayLabel: 'Push',
            isRestDay: false,
            plannedExercises: [
              p('barbell_bench_press_medium_grip', sets: 4, min: 6, max: 10),
              p('incline_dumbbell_press'),
              p('dumbbell_shoulder_press'),
              p('triceps_pushdown'),
            ],
          ),
          SplitDayTemplate(
            weekday: 2,
            dayLabel: 'Pull',
            isRestDay: false,
            plannedExercises: [
              p('wide_grip_lat_pulldown', sets: 4, min: 8, max: 12),
              p('bent_over_barbell_row'),
              p('face_pull', min: 12, max: 15, rest: 60),
              p('barbell_curl'),
            ],
          ),
          SplitDayTemplate(
            weekday: 3,
            dayLabel: 'Legs',
            isRestDay: false,
            plannedExercises: [
              p('barbell_full_squat', sets: 4, min: 6, max: 10, rest: 120),
              p('romanian_deadlift', sets: 3, min: 8, max: 10),
              p('leg_press'),
              p('lying_leg_curls'),
            ],
          ),
          SplitDayTemplate(
            weekday: 4,
            dayLabel: 'Push',
            isRestDay: false,
            plannedExercises: [
              p('incline_dumbbell_press', sets: 4, min: 8, max: 12),
              p('dumbbell_flyes'),
              p('side_lateral_raise', min: 12, max: 15, rest: 60),
              p('ez_bar_skullcrusher'),
            ],
          ),
          SplitDayTemplate(
            weekday: 5,
            dayLabel: 'Pull',
            isRestDay: false,
            plannedExercises: [
              p('pullups', sets: 3, min: 6, max: 10),
              p('seated_cable_rows'),
              p('one_arm_dumbbell_row'),
              p('hammer_curls'),
            ],
          ),
          SplitDayTemplate(
            weekday: 6,
            dayLabel: 'Legs + Core',
            isRestDay: false,
            plannedExercises: [
              p('barbell_full_squat', sets: 3, min: 8, max: 10, rest: 120),
              p('bodyweight_walking_lunge'),
              p('hanging_leg_raise', min: 10, max: 15, rest: 60),
              p('plank', min: 30, max: 60, rest: 60),
            ],
          ),
          const SplitDayTemplate(
            weekday: 7,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
        ],
      ),
      SplitProgramTemplate(
        id: 'split_upper_lower',
        name: 'Upper / Lower (4 days)',
        subtitle: 'Mon/Thu Upper, Tue/Fri Lower, Wed/Sat/Sun rest',
        days: [
          SplitDayTemplate(
            weekday: 1,
            dayLabel: 'Upper A',
            isRestDay: false,
            plannedExercises: [
              p('barbell_bench_press_medium_grip', sets: 4, min: 6, max: 10),
              p('bent_over_barbell_row', sets: 4, min: 8, max: 10),
              p('dumbbell_shoulder_press'),
              p('triceps_pushdown'),
            ],
          ),
          SplitDayTemplate(
            weekday: 2,
            dayLabel: 'Lower A',
            isRestDay: false,
            plannedExercises: [
              p('barbell_full_squat', sets: 4, min: 6, max: 10, rest: 120),
              p('romanian_deadlift'),
              p('leg_press'),
              p('plank', min: 30, max: 60, rest: 60),
            ],
          ),
          const SplitDayTemplate(
            weekday: 3,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
          SplitDayTemplate(
            weekday: 4,
            dayLabel: 'Upper B',
            isRestDay: false,
            plannedExercises: [
              p('incline_dumbbell_press'),
              p('wide_grip_lat_pulldown'),
              p('side_lateral_raise', min: 12, max: 15, rest: 60),
              p('barbell_curl'),
            ],
          ),
          SplitDayTemplate(
            weekday: 5,
            dayLabel: 'Lower B',
            isRestDay: false,
            plannedExercises: [
              p('romanian_deadlift', sets: 4, min: 8, max: 10, rest: 120),
              p('bodyweight_walking_lunge'),
              p('lying_leg_curls'),
              p('hanging_leg_raise', min: 10, max: 15, rest: 60),
            ],
          ),
          const SplitDayTemplate(
            weekday: 6,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
          const SplitDayTemplate(
            weekday: 7,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
        ],
      ),
      SplitProgramTemplate(
        id: 'split_bro',
        name: 'Bro split (5 days)',
        subtitle: 'Chest, Back, Shoulders, Arms, Legs',
        days: [
          SplitDayTemplate(
            weekday: 1,
            dayLabel: 'Chest',
            isRestDay: false,
            plannedExercises: [
              p('barbell_bench_press_medium_grip', sets: 4, min: 6, max: 10),
              p('incline_dumbbell_press'),
              p('dumbbell_flyes'),
              p('cable_crossover', min: 12, max: 15, rest: 60),
            ],
          ),
          SplitDayTemplate(
            weekday: 2,
            dayLabel: 'Back',
            isRestDay: false,
            plannedExercises: [
              p('wide_grip_lat_pulldown', sets: 4, min: 8, max: 12),
              p('bent_over_barbell_row'),
              p('seated_cable_rows'),
              p('face_pull', min: 12, max: 15, rest: 60),
            ],
          ),
          SplitDayTemplate(
            weekday: 3,
            dayLabel: 'Shoulders',
            isRestDay: false,
            plannedExercises: [
              p('dumbbell_shoulder_press', sets: 4, min: 8, max: 12),
              p('side_lateral_raise', min: 12, max: 15, rest: 60),
              p('face_pull', min: 12, max: 15, rest: 60),
            ],
          ),
          SplitDayTemplate(
            weekday: 4,
            dayLabel: 'Arms',
            isRestDay: false,
            plannedExercises: [
              p('barbell_curl'),
              p('hammer_curls'),
              p('ez_bar_skullcrusher'),
              p('triceps_pushdown'),
            ],
          ),
          SplitDayTemplate(
            weekday: 5,
            dayLabel: 'Legs',
            isRestDay: false,
            plannedExercises: [
              p('barbell_full_squat', sets: 4, min: 6, max: 10, rest: 120),
              p('leg_press'),
              p('romanian_deadlift'),
              p('lying_leg_curls'),
            ],
          ),
          const SplitDayTemplate(
            weekday: 6,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
          const SplitDayTemplate(
            weekday: 7,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
        ],
      ),
      SplitProgramTemplate(
        id: 'split_full_body',
        name: 'Full body 3x/week',
        subtitle: 'Mon/Wed/Fri balanced strength + 4 rest days',
        days: [
          SplitDayTemplate(
            weekday: 1,
            dayLabel: 'Full body A',
            isRestDay: false,
            plannedExercises: [
              p('barbell_full_squat'),
              p('barbell_bench_press_medium_grip'),
              p('seated_cable_rows'),
              p('plank', min: 30, max: 60, rest: 60),
            ],
          ),
          const SplitDayTemplate(
            weekday: 2,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
          SplitDayTemplate(
            weekday: 3,
            dayLabel: 'Full body B',
            isRestDay: false,
            plannedExercises: [
              p('romanian_deadlift'),
              p('dumbbell_shoulder_press'),
              p('wide_grip_lat_pulldown'),
              p('crunches', min: 15, max: 20, rest: 60),
            ],
          ),
          const SplitDayTemplate(
            weekday: 4,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
          SplitDayTemplate(
            weekday: 5,
            dayLabel: 'Full body C',
            isRestDay: false,
            plannedExercises: [
              p('leg_press'),
              p('pushups', min: 10, max: 15, rest: 60),
              p('one_arm_dumbbell_row'),
              p('glute_bridge', min: 12, max: 15, rest: 60),
            ],
          ),
          const SplitDayTemplate(
            weekday: 6,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
          const SplitDayTemplate(
            weekday: 7,
            dayLabel: 'Rest day',
            isRestDay: true,
            plannedExercises: [],
          ),
        ],
      ),
    ];
  }

  /// Label for the daily summary notification: the plan for the day after the
  /// notification fires ("Tomorrow: Legs", "Tomorrow: Rest day").
  /// [plans] holds seven day plans, Monday first.
  static String nextWorkoutSummaryLabel({
    required List<WorkoutRoutine> plans,
    required DateTime now,
    required int summaryHour,
  }) {
    if (plans.length != 7) return 'your next workout';
    final fires = now.hour < summaryHour
        ? now
        : now.add(const Duration(days: 1));
    final next =
        plans[fires.weekday % 7]; // weekday 1..7 -> index of following day
    final label = next.isRestDay ? 'Rest day' : next.displayLabel;
    return 'Tomorrow: $label';
  }
}
