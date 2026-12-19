import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/workout_analytics.dart';
import 'exercise_progress_sheet.dart';
import 'session_player_screen.dart';
import 'session_summary_sheet.dart';
import 'start_session_sheet.dart';
import 'weekly_plan_editor_sheet.dart';

enum _WorkoutView { gym, home, weekly, history }

class WorkoutsScreen extends ConsumerStatefulWidget {
  const WorkoutsScreen({super.key});

  @override
  ConsumerState<WorkoutsScreen> createState() => _WorkoutsScreenState();
}

class _WorkoutsScreenState extends ConsumerState<WorkoutsScreen> {
  _WorkoutView _view = _WorkoutView.gym;
  MuscleGroup? _muscleFilter;
  DifficultyLevel? _difficultyFilter;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final exercisesAsync = ref.watch(bundledExercisesProvider);
    final routines = ref.watch(routinesProvider);
    final weeklyPlans = ref.watch(weeklyDayPlansProvider);
    final sessions = ref.watch(workoutSessionsProvider);
    final activeSession = ref.watch(activeWorkoutSessionProvider);
    final todayWeekday = DateTime.now().weekday;
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Workouts'),
        actions: [
          TextButton.icon(
            onPressed: () => showStarterSplitPickerSheet(context, ref),
            icon: const Icon(LucideIcons.calendarDays, size: 16),
            label: const Text('Splits'),
          ),
          IconButton(
            tooltip: 'New custom routine',
            onPressed: () {
              final list = (exercisesAsync.value ?? const <Exercise>[])
                  .where((e) =>
                      e.category == WorkoutCategory.gym ||
                      e.category == WorkoutCategory.home)
                  .toList();
              _showRoutineBuilder(context, list);
            },
            icon: const Icon(LucideIcons.plus, size: 20),
          ),
        ],
      ),
      body: Column(
        children: [
          if (exercisesAsync.hasValue)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.xs),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 40,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: 7,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: Gap.xxs),
                            itemBuilder: (_, idx) {
                              final wd = idx + 1;
                              final isToday = wd == todayWeekday;
                              final plan = weeklyPlans[idx];
                              return Tooltip(
                                message:
                                    '${WorkoutAnalytics.weekdayNames[idx]}: ${plan.isRestDay ? 'Rest' : plan.displayLabel}',
                                child: ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    WorkoutAnalytics.weekdayShortNames[idx],
                                  ),
                                  selected: isToday,
                                  onSelected: (_) => showDayPlanEditorSheet(
                                    context,
                                    ref: ref,
                                    weekday: wd,
                                    allExercises: exercisesAsync.value!,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: Gap.xs),
                      FilledButton.icon(
                        onPressed: () => showStartSessionSheet(
                          context,
                          ref: ref,
                          allExercises: exercisesAsync.value!,
                        ),
                        icon: const Icon(LucideIcons.play, size: 16),
                        label: const Text('Start session'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (activeSession != null && exercisesAsync.hasValue)
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.xs),
              child: Card(
                child: ListTile(
                  contentPadding: Insets.card,
                  leading: Icon(LucideIcons.play, color: fit.steps),
                  title: Text(
                    'Continue: ${activeSession.routineName}',
                    style: text.titleMedium,
                  ),
                  subtitle: Text(
                    '${activeSession.completedSets} of ${activeSession.setLogs.length} sets done',
                    style: text.bodyMedium,
                  ),
                  trailing: FilledButton(
                    onPressed: () => _resumeSession(
                      context,
                      activeSession,
                      exercisesAsync.value!,
                    ),
                    child: const Text('Resume'),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.sm),
            child: SegmentedButton<_WorkoutView>(
              segments: const [
                ButtonSegment(
                  value: _WorkoutView.gym,
                  label: Text('Gym'),
                ),
                ButtonSegment(
                  value: _WorkoutView.home,
                  label: Text('Home'),
                ),
                ButtonSegment(
                  value: _WorkoutView.weekly,
                  label: Text('Week'),
                ),
                ButtonSegment(
                  value: _WorkoutView.history,
                  label: Text('History'),
                ),
              ],
              selected: {_view},
              onSelectionChanged: (s) => setState(() => _view = s.first),
            ),
          ),
          if (_view == _WorkoutView.gym || _view == _WorkoutView.home) ...[
            Padding(
              padding: Insets.screen,
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Search exercises or equipment...',
                  prefixIcon: Icon(LucideIcons.search),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            const SizedBox(height: Gap.xs),
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: Insets.screen,
                children: [
                  ChoiceChip(
                    label: const Text('All muscles'),
                    selected: _muscleFilter == null,
                    onSelected: (_) => setState(() => _muscleFilter = null),
                  ),
                  const SizedBox(width: Gap.xs),
                  ...MuscleGroup.values.map(
                    (m) => Padding(
                      padding: const EdgeInsets.only(right: Gap.xs),
                      child: ChoiceChip(
                        label: Text(m.label),
                        selected: _muscleFilter == m,
                        onSelected: (_) => setState(
                          () => _muscleFilter = _muscleFilter == m ? null : m,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: Insets.screen,
                children: DifficultyLevel.values
                    .map(
                      (d) => Padding(
                        padding: const EdgeInsets.only(right: Gap.xs),
                        child: FilterChip(
                          label: Text(d.label),
                          selected: _difficultyFilter == d,
                          onSelected: (_) => setState(
                            () => _difficultyFilter =
                                _difficultyFilter == d ? null : d,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
          const SizedBox(height: Gap.xs),
          Expanded(
            child: exercisesAsync.when(
              loading: () => _buildLoadingSkeleton(context),
              error: (err, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Could not load exercises.', style: text.titleMedium),
                    const SizedBox(height: Gap.sm),
                    FilledButton.tonal(
                      onPressed: () => ref.invalidate(bundledExercisesProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              data: (allExercises) {
                if (_view == _WorkoutView.weekly) {
                  return _buildWeeklyAndRoutinesList(
                    context,
                    weeklyPlans,
                    routines,
                    allExercises,
                    todayWeekday,
                    colors,
                  );
                }
                if (_view == _WorkoutView.history) {
                  return _buildHistoryList(context, sessions, allExercises);
                }
                return _buildExerciseList(context, allExercises);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = context.colors;
    return ListView.builder(
      padding: const EdgeInsets.all(Gap.lg),
      itemCount: 5,
      itemBuilder: (_, _) {
        final box = Container(
          height: 88,
          margin: const EdgeInsets.only(bottom: Gap.sm),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHigh,
            borderRadius: Radii.cardBorder,
          ),
        );
        return reduce
            ? box
            : box.animate(onPlay: (c) => c.repeat()).shimmer(duration: 1200.ms);
      },
    );
  }

  Widget _buildExerciseList(
    BuildContext context,
    List<Exercise> allExercises,
  ) {
    final targetCat =
        _view == _WorkoutView.gym ? WorkoutCategory.gym : WorkoutCategory.home;
    final q = _search.trim().toLowerCase();

    final items = allExercises.where((e) {
      if (e.category != targetCat) return false;
      if (_muscleFilter != null && e.muscleGroup != _muscleFilter) return false;
      if (_difficultyFilter != null && e.difficulty != _difficultyFilter) {
        return false;
      }
      if (q.isNotEmpty) {
        return e.name.toLowerCase().contains(q) ||
            e.equipment.toLowerCase().contains(q) ||
            e.muscleGroup.label.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    if (items.isEmpty) {
      return Center(
        child: Text(
          'No exercises match your filters.',
          style: context.text.bodyMedium,
        ),
      );
    }

    return AnimationLimiter(
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(
          Gap.lg,
          Gap.xxs,
          Gap.lg,
          Gap.huge + Gap.xl,
        ),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final ex = items[index];
          return AnimationConfiguration.staggeredList(
            position: index,
            duration: motionDuration(context, Motion.medium),
            delay: motionDuration(context, Motion.stagger),
            child: SlideAnimation(
              verticalOffset: 16,
              curve: Motion.emphasizedDecelerate,
              child: FadeInAnimation(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: Gap.xs),
                  child: Card(
                    child: ListTile(
                      contentPadding: Insets.card,
                      leading: ClipRRect(
                        borderRadius: Radii.inputBorder,
                        child: SizedBox(
                          width: 56,
                          height: 56,
                          child: ex.imageAssetPaths.isNotEmpty
                              ? Image.asset(
                                  ex.imageAssetPaths.first,
                                  fit: BoxFit.cover,
                                  cacheWidth: 160,
                                  excludeFromSemantics: true,
                                  errorBuilder: (_, _, _) =>
                                      _exerciseIconBox(context),
                                )
                              : _exerciseIconBox(context),
                        ),
                      ),
                      title: Text(ex.name, style: context.text.titleMedium),
                      subtitle: Text(
                        '${ex.muscleGroup.label} — ${ex.difficulty.label} — ${ex.defaultSets}x${ex.defaultReps}',
                        style: context.text.bodyMedium,
                      ),
                      trailing: const Icon(LucideIcons.chevronRight, size: 18),
                      onTap: () => showExerciseDetailAndProgress(context, ex),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _exerciseIconBox(BuildContext context) {
    return Container(
      color: context.colors.surfaceContainerHigh,
      child: Icon(
        LucideIcons.dumbbell,
        color: context.fit.accentText,
        size: 20,
      ),
    );
  }

  Widget _buildWeeklyAndRoutinesList(
    BuildContext context,
    List<WorkoutRoutine> weeklyPlans,
    List<WorkoutRoutine> routines,
    List<Exercise> allExercises,
    int todayWeekday,
    ColorScheme colors,
  ) {
    final text = context.text;
    final fit = context.fit;
    final now = DateTime.now();
    final byId = {for (final e in allExercises) e.id: e};

    final extraRoutines = routines
        .where((r) => !r.isTemplate && !r.id.startsWith('week_day_'))
        .toList();
    final templates = routines.where((r) => r.isTemplate).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.xs,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Weekly plan (Mon–Sun)', style: text.titleMedium),
            TextButton.icon(
              onPressed: () => showStarterSplitPickerSheet(context, ref),
              icon: const Icon(LucideIcons.sparkles, size: 16),
              label: const Text('Starter splits'),
            ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        ...List.generate(7, (idx) {
          final wd = idx + 1;
          final plan = weeklyPlans[idx];
          final isToday = wd == todayWeekday;
          final count = plan.effectiveExerciseIds.length;

          return Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: Card(
              shape: isToday
                  ? RoundedRectangleBorder(
                      borderRadius: Radii.cardBorder,
                      side: BorderSide(color: colors.primary, width: 1.5),
                    )
                  : null,
              child: ListTile(
                contentPadding: Insets.card,
                leading: CircleAvatar(
                  backgroundColor: isToday
                      ? colors.primary
                      : colors.surfaceContainerHigh,
                  foregroundColor:
                      isToday ? colors.onPrimary : colors.onSurfaceVariant,
                  child: Text(WorkoutAnalytics.weekdayShortNames[idx]),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        plan.isRestDay ? 'Rest day' : plan.displayLabel,
                        style: text.titleMedium,
                      ),
                    ),
                    if (isToday)
                      Text(
                        'Today',
                        style: text.labelSmall?.copyWith(color: fit.accentText),
                      ),
                  ],
                ),
                subtitle: Text(
                  plan.isRestDay
                      ? 'Recovery'
                      : '$count ${count == 1 ? 'exercise' : 'exercises'}',
                  style: text.bodyMedium,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!plan.isRestDay && count > 0)
                      IconButton(
                        tooltip: 'Start this day',
                        onPressed: () => showStartSessionSheet(
                          context,
                          ref: ref,
                          allExercises: allExercises,
                          initialRoutine: plan,
                        ),
                        icon: Icon(LucideIcons.play, size: 18, color: fit.steps),
                      ),
                    const Icon(LucideIcons.chevronRight, size: 18),
                  ],
                ),
                onTap: () => showDayPlanEditorSheet(
                  context,
                  ref: ref,
                  weekday: wd,
                  allExercises: allExercises,
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: Gap.md),
        Text('Saved routines', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        if (extraRoutines.isEmpty)
          Card(
            child: Padding(
              padding: Insets.card,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'No extra routines saved. Tap + to create one.',
                      style: text.bodyMedium,
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: () =>
                        _showRoutineBuilder(context, allExercises),
                    child: const Text('Build'),
                  ),
                ],
              ),
            ),
          )
        else
          ...extraRoutines.map(
            (r) => _RoutineCard(
              routine: r,
              now: now,
              byId: byId,
              onStart: () => showStartSessionSheet(
                context,
                ref: ref,
                allExercises: allExercises,
                initialRoutine: r,
              ),
              onDelete: () =>
                  ref.read(routinesProvider.notifier).deleteRoutine(r.id),
            ),
          ),
        const SizedBox(height: Gap.lg),
        Text('Starter templates', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        ...templates.map(
          (t) => Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: Card(
              child: Padding(
                padding: Insets.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(t.name, style: text.titleMedium),
                        ),
                        Chip(
                          label: const Text('Template'),
                          backgroundColor: colors.surfaceContainerHigh,
                          side: BorderSide.none,
                        ),
                      ],
                    ),
                    Text(
                      '${t.effectiveExerciseIds.length} exercises — ${t.formatNextSchedule(now)}',
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: Gap.sm),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FilledButton.tonal(
                          onPressed: () => showStartSessionSheet(
                            context,
                            ref: ref,
                            allExercises: allExercises,
                            initialRoutine: t,
                          ),
                          child: Text(
                            'Start session',
                            style: TextStyle(color: fit.accentText),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryList(
    BuildContext context,
    List<WorkoutSession> sessions,
    List<Exercise> allExercises,
  ) {
    final text = context.text;
    final fit = context.fit;
    final units = ref.watch(userProfileProvider).unitSystem;
    final numFmt = NumberFormat.decimalPattern();
    final nameById = {for (final e in allExercises) e.id: e.name};
    final finished = sessions.where((s) => !s.isInProgress).toList();

    if (finished.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.history, size: 32, color: fit.accentText),
              const SizedBox(height: Gap.sm),
              Text('No finished workout sessions yet.', style: text.titleMedium),
              const SizedBox(height: Gap.xs),
              Text(
                'Completed sessions appear here with full set-by-set details.',
                style: text.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.xs,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      itemCount: finished.length,
      itemBuilder: (_, idx) {
        final s = finished[idx];
        final mins = (s.elapsedSeconds / 60).ceil();
        final vol = units == UnitSystem.imperial
            ? '${numFmt.format(UnitConverter.kgToLb(s.totalVolumeKg).round())} lb'
            : '${numFmt.format(s.totalVolumeKg.round())} kg';
        return Padding(
          padding: const EdgeInsets.only(bottom: Gap.xs),
          child: Card(
            child: ListTile(
              contentPadding: Insets.card,
              leading: Icon(LucideIcons.circleCheck, color: fit.steps),
              title: Text(s.dayLabel ?? s.routineName, style: text.titleMedium),
              subtitle: Text(
                '${DateFormat.yMMMd().format(s.startedAt)} · ${mins}m · ${s.completedSets} sets · $vol',
                style: text.bodyMedium,
              ),
              trailing: const Icon(LucideIcons.chevronRight, size: 18),
              onTap: () => showSessionDetailSheet(
                context,
                ref: ref,
                session: s,
                allSessions: sessions,
                exerciseNameById: nameById,
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _resumeSession(
    BuildContext context,
    WorkoutSession session,
    List<Exercise> allExercises,
  ) async {
    final byId = {for (final e in allExercises) e.id: e};
    final ids = session.setLogs.map((s) => s.exerciseId).toSet().toList();
    final exercises = ids.map((id) => byId[id]).whereType<Exercise>().toList();
    if (exercises.isEmpty) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SessionPlayerScreen(
          session: session,
          exercises: exercises,
        ),
      ),
    );
  }

  Future<void> _showRoutineBuilder(
    BuildContext context,
    List<Exercise> allExercises,
  ) async {
    allExercises = allExercises
        .where((e) =>
            e.category == WorkoutCategory.gym ||
            e.category == WorkoutCategory.home)
        .toList();
    final nameCtrl = TextEditingController();
    final selectedIds = <String>{};
    final selectedDays = <int>{DateTime.monday, DateTime.wednesday, DateTime.friday};
    var preferredTime = const TimeOfDay(hour: 18, minute: 0);

    const dayLabels = {
      DateTime.monday: 'Mon',
      DateTime.tuesday: 'Tue',
      DateTime.wednesday: 'Wed',
      DateTime.thursday: 'Thu',
      DateTime.friday: 'Fri',
      DateTime.saturday: 'Sat',
      DateTime.sunday: 'Sun',
    };

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.86,
          maxChildSize: 0.94,
          builder: (ctx, scrollCtrl) {
            return StatefulBuilder(
              builder: (ctx, setSheetState) {
                final text = ctx.text;
                return Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Build routine', style: text.headlineMedium),
                      const SizedBox(height: Gap.sm),
                      TextField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Routine name',
                          hintText: 'Upper body strength',
                        ),
                      ),
                      const SizedBox(height: Gap.sm),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Schedule days', style: text.labelSmall),
                          TextButton.icon(
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: ctx,
                                initialTime: preferredTime,
                              );
                              if (picked != null) {
                                setSheetState(() => preferredTime = picked);
                              }
                            },
                            icon: const Icon(LucideIcons.clock, size: 16),
                            label: Text(preferredTime.format(ctx)),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: Gap.xxs,
                        children: dayLabels.entries.map((e) {
                          final active = selectedDays.contains(e.key);
                          return FilterChip(
                            label: Text(e.value),
                            selected: active,
                            onSelected: (v) {
                              setSheetState(() {
                                if (v) {
                                  selectedDays.add(e.key);
                                } else {
                                  selectedDays.remove(e.key);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: Gap.sm),
                      Text(
                        'Exercises (${selectedIds.length} selected)',
                        style: text.titleMedium,
                      ),
                      const SizedBox(height: Gap.xs),
                      Expanded(
                        child: ListView.builder(
                          controller: scrollCtrl,
                          itemCount: allExercises.length,
                          itemBuilder: (_, idx) {
                            final ex = allExercises[idx];
                            final checked = selectedIds.contains(ex.id);
                            return CheckboxListTile(
                              value: checked,
                              title: Text(ex.name),
                              subtitle: Text(
                                '${ex.category.label} — ${ex.muscleGroup.label}',
                              ),
                              onChanged: (v) {
                                setSheetState(() {
                                  if (v == true) {
                                    selectedIds.add(ex.id);
                                  } else {
                                    selectedIds.remove(ex.id);
                                  }
                                });
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: Gap.sm),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: selectedIds.isEmpty
                              ? null
                              : () async {
                                  final title = nameCtrl.text.trim().isEmpty
                                      ? 'Custom routine (${selectedIds.length})'
                                      : nameCtrl.text.trim();
                                  final sortedDays = selectedDays.toList()
                                    ..sort();
                                  final routine = WorkoutRoutine(
                                    id: 'routine_${DateTime.now().microsecondsSinceEpoch}',
                                    name: title,
                                    exerciseIds: selectedIds.toList(),
                                    weekdays: sortedDays,
                                    preferredHour: preferredTime.hour,
                                    preferredMinute: preferredTime.minute,
                                    createdAt: DateTime.now(),
                                  );
                                  await ref
                                      .read(routinesProvider.notifier)
                                      .saveRoutine(routine);
                                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                  if (mounted) {
                                    setState(
                                      () => _view = _WorkoutView.weekly,
                                    );
                                  }
                                },
                          child: const Text('Save routine'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );

    nameCtrl.dispose();
  }
}

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({
    required this.routine,
    required this.now,
    required this.byId,
    required this.onStart,
    required this.onDelete,
  });

  final WorkoutRoutine routine;
  final DateTime now;
  final Map<String, Exercise> byId;
  final VoidCallback onStart;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xs),
      child: Card(
        child: Padding(
          padding: Insets.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(routine.name, style: text.titleMedium),
                        Text(
                          '${routine.formatNextSchedule(now)} — ${routine.exerciseIds.length} exercises — Completed ${routine.completedCount}x',
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete routine',
                    onPressed: onDelete,
                    icon: const Icon(LucideIcons.trash2, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onStart,
                  icon: const Icon(LucideIcons.play, size: 18),
                  label: const Text('Start workout'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
