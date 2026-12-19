import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/workout_analytics.dart';
import 'session_player_screen.dart';

/// Opens the pre-session setup sheet:
/// 1) Workout selector (defaults to today's planned day, plus any day / saved routine / empty session)
/// 2) Preview with last-session performance
/// 3) Default rest time (60 / 90 / 120 / 180 s or custom)
/// 4) Warm-up toggle (default ON)
/// 5) Start
Future<void> showStartSessionSheet(
  BuildContext context, {
  required WidgetRef ref,
  required List<Exercise> allExercises,
  WorkoutRoutine? initialRoutine,
}) async {
  final weekly = ref.read(weeklyDayPlansProvider);
  final todayPlan = ref.read(todayDayPlanProvider);
  final allRoutines = ref.read(routinesProvider);
  final sessions = ref.read(workoutSessionsProvider);
  final unitSystem = ref.read(userProfileProvider).unitSystem;
  final exById = {for (final e in allExercises) e.id: e};

  final selectable = <WorkoutRoutine>[
    for (final day in weekly)
      if (!day.isRestDay && day.effectiveExerciseIds.isNotEmpty) day,
    for (final r in allRoutines)
      if (!weekly.any((w) => w.id == r.id) && !r.isRestDay) r,
  ];

  // Empty session pseudo-choice represented by selectedId == '__empty__'
  String selectedId;
  if (initialRoutine != null && !initialRoutine.isRestDay) {
    selectedId = initialRoutine.id;
  } else if (todayPlan != null &&
      !todayPlan.isRestDay &&
      todayPlan.effectiveExerciseIds.isNotEmpty) {
    selectedId = todayPlan.id;
  } else if (selectable.isNotEmpty) {
    selectedId = selectable.first.id;
  } else {
    selectedId = '__empty__';
  }

  var defaultRest = 90;
  var includeWarmup = true;

  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final text = ctx.text;
          final selectedRoutine = selectedId == '__empty__'
              ? null
              : selectable.where((r) => r.id == selectedId).firstOrNull;
          final planned = selectedRoutine?.effectivePlannedExercises ??
              const <PlannedExercise>[];

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Start session', style: text.headlineMedium),
                    const SizedBox(height: Gap.xs),
                    Text('Which workout?', style: text.titleMedium),
                    const SizedBox(height: Gap.xs),
                    Wrap(
                      spacing: Gap.xs,
                      runSpacing: Gap.xs,
                      children: [
                        ...selectable.map((r) {
                          final wd = r.weekdays.length == 1 &&
                                  r.id.startsWith('week_day_')
                              ? '${WorkoutAnalytics.weekdayShortNames[r.weekdays.first - 1]}: ${r.displayLabel}'
                              : r.displayLabel;
                          return ChoiceChip(
                            label: Text(wd),
                            selected: selectedId == r.id,
                            onSelected: (_) =>
                                setSheetState(() => selectedId = r.id),
                          );
                        }),
                        ChoiceChip(
                          label: const Text('Empty session'),
                          selected: selectedId == '__empty__',
                          onSelected: (_) =>
                              setSheetState(() => selectedId = '__empty__'),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.md),
                    Text('Preview', style: text.titleMedium),
                    const SizedBox(height: Gap.xs),
                    if (selectedRoutine == null || planned.isEmpty)
                      Card(
                        child: Padding(
                          padding: Insets.card,
                          child: Text(
                            'Empty session — add exercises as you go once started.',
                            style: text.bodyMedium,
                          ),
                        ),
                      )
                    else
                      Card(
                        child: Column(
                          children: planned.map((p) {
                            final ex = exById[p.exerciseId];
                            final prevSets =
                                WorkoutAnalytics.findPreviousExerciseSetsForDayPlan(
                              sessions: sessions,
                              routineId: selectedRoutine.id,
                              exerciseId: p.exerciseId,
                            ).where((s) => s.completed).toList();
                            final prevSummary = prevSets.isEmpty
                                ? 'First session'
                                : 'Last: ${prevSets.map((s) => s.effectiveWeightKg > 0 ? '${UnitConverter.formatWeight(s.effectiveWeightKg, unitSystem)}×${s.reps}' : '${s.reps} reps').join(', ')}';
                            return ListTile(
                              dense: true,
                              title: Text(ex?.name ?? p.exerciseId),
                              subtitle: Text(
                                '${p.targetSets}×${p.formattedReps} · $prevSummary',
                                style: text.bodyMedium,
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    const SizedBox(height: Gap.md),
                    Text('Default rest between sets', style: text.titleMedium),
                    const SizedBox(height: Gap.xs),
                    Wrap(
                      spacing: Gap.xs,
                      children: [
                        for (final sec in [60, 90, 120, 180])
                          ChoiceChip(
                            label: Text('${sec}s'),
                            selected: defaultRest == sec,
                            onSelected: (_) =>
                                setSheetState(() => defaultRest = sec),
                          ),
                        ActionChip(
                          label: Text(
                            [60, 90, 120, 180].contains(defaultRest)
                                ? 'Custom'
                                : 'Custom (${defaultRest}s)',
                          ),
                          onPressed: () async {
                            final ctrl = TextEditingController(
                              text: '$defaultRest',
                            );
                            final customVal = await showDialog<int>(
                              context: ctx,
                              builder: (dlgCtx) => AlertDialog(
                                title: const Text('Custom rest (seconds)'),
                                content: TextField(
                                  controller: ctrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    suffixText: 'sec',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dlgCtx),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () {
                                      final v =
                                          int.tryParse(ctrl.text.trim()) ?? 90;
                                      Navigator.pop(dlgCtx, v.clamp(15, 300));
                                    },
                                    child: const Text('Set'),
                                  ),
                                ],
                              ),
                            );
                            ctrl.dispose();
                            if (customVal != null) {
                              setSheetState(() => defaultRest = customVal);
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.xs),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Dynamic warm-up before lifting'),
                      value: includeWarmup,
                      onChanged: (v) => setSheetState(() => includeWarmup = v),
                    ),
                    const SizedBox(height: Gap.md),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () async {
                          final routineId = selectedRoutine?.id ??
                              'custom_session_${DateTime.now().millisecondsSinceEpoch}';
                          final routineName = selectedRoutine == null
                              ? 'Open session'
                              : selectedRoutine.displayLabel;
                          final exercises = planned
                              .map((p) => exById[p.exerciseId])
                              .whereType<Exercise>()
                              .toList();
                          final setLogs =
                              WorkoutAnalytics.buildInitialSetLogsForSession(
                            routineId: routineId,
                            plannedExercises: planned,
                            exerciseById: exById,
                            historySessions: sessions,
                          );
                          final session = WorkoutSession(
                            id: 'session_${DateTime.now().microsecondsSinceEpoch}',
                            routineId: routineId,
                            routineName: routineName,
                            dayLabel: selectedRoutine?.displayLabel,
                            defaultRestSeconds: defaultRest,
                            startedAt: DateTime.now(),
                            setLogs: setLogs,
                          );
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          if (!context.mounted) return;
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SessionPlayerScreen(
                                session: session,
                                exercises: exercises,
                                plannedExercises: planned,
                                includeWarmup: includeWarmup,
                                sourceRoutine: selectedRoutine,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(LucideIcons.play, size: 18),
                        label: const Text('Start'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
