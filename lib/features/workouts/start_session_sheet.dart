import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/workout_analytics.dart';
import 'session_player_screen.dart';
import '../../core/utils/haptics.dart';

/// Opens the "Start workout" choices:
/// 1) Custom workout: no plan, no day. Pick exercises and sets as you go.
/// 2) A planned day or saved routine.
///
/// Passing [initialRoutine] skips the choices and opens that routine.
/// Either way the session opens on a ready screen; nothing is timed or stored
/// until the person presses Start there.
Future<void> showStartSessionSheet(
  BuildContext context, {
  required WidgetRef ref,
  required List<Exercise> allExercises,
  WorkoutRoutine? initialRoutine,
}) async {
  if (initialRoutine != null && !initialRoutine.isRestDay) {
    await openSession(
      context,
      ref: ref,
      allExercises: allExercises,
      routine: initialRoutine,
    );
    return;
  }

  final weekly = ref.read(weeklyDayPlansProvider);
  final todayPlan = ref.read(todayDayPlanProvider);
  final allRoutines = ref.read(routinesProvider);

  final plans = <WorkoutRoutine>[
    for (final day in weekly)
      if (!day.isRestDay && day.effectiveExerciseIds.isNotEmpty) day,
    for (final r in allRoutines)
      if (!weekly.any((w) => w.id == r.id) &&
          !r.isRestDay &&
          r.effectiveExerciseIds.isNotEmpty)
        r,
  ];
  // Today's plan first.
  plans.sort((a, b) {
    final at = a.id == todayPlan?.id ? 0 : 1;
    final bt = b.id == todayPlan?.id ? 0 : 1;
    return at.compareTo(bt);
  });
  final exById = {for (final e in allExercises) e.id: e};

  final choice = await showModalBottomSheet<Object>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      final text = sheetCtx.text;
      final fit = sheetCtx.fit;
      return SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
          children: [
            Text('Start workout', style: text.headlineMedium),
            const SizedBox(height: Gap.sm),
            Card(
              color: sheetCtx.colors.primaryContainer,
              child: ListTile(
                contentPadding: Insets.card,
                leading: Icon(LucideIcons.dumbbell, color: fit.accentText),
                title: Text('Custom workout', style: text.titleMedium),
                subtitle: Text(
                  'No plan needed. Pick any exercises and add sets as you go.',
                  style: text.bodyMedium,
                ),
                trailing: const Icon(LucideIcons.chevronRight, size: 18),
                onTap: () {
                  Haptics.selection();
                  Navigator.pop(sheetCtx, _customChoice);
                },
              ),
            ),
            if (plans.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              Text('Or follow a plan', style: text.titleMedium),
              const SizedBox(height: Gap.xs),
              for (final r in plans)
                Card(
                  child: ListTile(
                    contentPadding: Insets.card,
                    title: Text(_planTitle(r, todayPlan)),
                    subtitle: Text(
                      _planSubtitle(r, exById),
                      style: text.bodyMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(LucideIcons.chevronRight, size: 18),
                    onTap: () {
                      Haptics.selection();
                      Navigator.pop(sheetCtx, r);
                    },
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );

  // Swiping the sheet away returns null: start nothing.
  if (choice == null || !context.mounted) return;
  await openSession(
    context,
    ref: ref,
    allExercises: allExercises,
    routine: choice is WorkoutRoutine ? choice : null,
  );
}

/// Marks the "Custom workout" choice (no routine).
const Object _customChoice = Object();

String _planTitle(WorkoutRoutine r, WorkoutRoutine? today) {
  final isDay = r.weekdays.length == 1 && r.id.startsWith('week_day_');
  final label = isDay
      ? '${WorkoutAnalytics.weekdayShortNames[r.weekdays.first - 1]}: ${r.displayLabel}'
      : r.displayLabel;
  return r.id == today?.id ? '$label (today)' : label;
}

String _planSubtitle(WorkoutRoutine r, Map<String, Exercise> byId) {
  final names = r.effectiveExerciseIds
      .map((id) => byId[id]?.name)
      .whereType<String>()
      .toList();
  if (names.isEmpty) return '${r.effectiveExerciseIds.length} exercises';
  return names.join(', ');
}

/// Opens the session player on its ready screen for [routine], or for a
/// custom (empty) workout when [routine] is null.
Future<void> openSession(
  BuildContext context, {
  required WidgetRef ref,
  required List<Exercise> allExercises,
  WorkoutRoutine? routine,
}) async {
  final exById = {for (final e in allExercises) e.id: e};
  final sessions = ref.read(workoutSessionsProvider);
  final planned =
      routine?.effectivePlannedExercises ?? const <PlannedExercise>[];
  final routineId =
      routine?.id ?? 'custom_session_${DateTime.now().millisecondsSinceEpoch}';
  final exercises = planned
      .map((p) => exById[p.exerciseId])
      .whereType<Exercise>()
      .toList();
  final session = WorkoutSession(
    id: 'session_${DateTime.now().microsecondsSinceEpoch}',
    routineId: routineId,
    routineName: routine?.displayLabel ?? 'Custom workout',
    dayLabel: routine?.displayLabel,
    startedAt: DateTime.now(),
    setLogs: WorkoutAnalytics.buildInitialSetLogsForSession(
      routineId: routineId,
      plannedExercises: planned,
      exerciseById: exById,
      historySessions: sessions,
      startingSets: 1,
    ),
  );
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SessionPlayerScreen(
        session: session,
        exercises: exercises,
        plannedExercises: planned,
        sourceRoutine: routine,
      ),
    ),
  );
}

/// Goes back into an unfinished [session] where it was left: same
/// exercises, same part, and the clock (which kept running) continues.
Future<void> resumeSession(
  BuildContext context,
  WidgetRef ref,
  WorkoutSession session,
  List<Exercise> allExercises,
) async {
  final byId = {for (final e in allExercises) e.id: e};
  final ids = session.exerciseOrder.isNotEmpty
      ? session.exerciseOrder
      : session.setLogs.map((s) => s.exerciseId).toSet().toList();
  final exercises = ids.map((id) => byId[id]).whereType<Exercise>().toList();

  // The plan this session came from (if any) keeps its set and rep targets.
  WorkoutRoutine? source;
  for (final r in [
    ...ref.read(weeklyDayPlansProvider),
    ...ref.read(routinesProvider),
  ]) {
    if (r.id == session.routineId) {
      source = r;
      break;
    }
  }
  final targets = {
    for (final p in source?.effectivePlannedExercises ?? <PlannedExercise>[])
      p.exerciseId: p,
  };
  final planned = [
    for (final e in exercises) targets[e.id] ?? WorkoutAnalytics.plannedFor(e),
  ];

  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SessionPlayerScreen(
        session: session,
        exercises: exercises,
        plannedExercises: planned,
        sourceRoutine: source,
        includeWarmup: false,
        resume: true,
      ),
    ),
  );
}
