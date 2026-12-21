import '../../core/widgets/muscle_filter_chips.dart';
import '../../core/widgets/name_field.dart';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/strength_training.dart';
import '../../core/utils/workout_analytics.dart';
import 'create_exercise_sheet.dart';
import 'exercise_progress_sheet.dart';
import 'session_player_screen.dart';
import 'session_summary_sheet.dart';
import 'start_session_sheet.dart';
import 'weekly_plan_editor_sheet.dart';

/// Which part of the exercise library is shown in the Exercises tab.
enum _Library {
  strength('Strength training', null),
  gym('Gym', WorkoutCategory.gym),
  home('Home', WorkoutCategory.home),
  cardio('Cardio', WorkoutCategory.cardio),
  warmup('Warm-up', WorkoutCategory.warmup),
  stretch('Stretch', WorkoutCategory.cooldown);

  const _Library(this.label, this.category);
  final String label;

  /// Null for Strength training, which spans gym and home exercises.
  final WorkoutCategory? category;

  bool includes(Exercise e) => this == strength
      ? StrengthTraining.isStrength(e)
      : e.category == category;

  /// Cardio, warm-ups and stretches are timed, so muscle filters add little.
  bool get usesMuscleFilter => this != cardio;
}

class WorkoutsScreen extends ConsumerStatefulWidget {
  const WorkoutsScreen({super.key});

  @override
  ConsumerState<WorkoutsScreen> createState() => _WorkoutsScreenState();
}

class _WorkoutsScreenState extends ConsumerState<WorkoutsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  _Library _library = _Library.gym;
  MuscleGroup? _muscleFilter;
  DifficultyLevel? _difficultyFilter;
  String _search = '';

  /// The week list shows only today until it is opened.
  bool _weekExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleStartRequest());
  }

  /// Quick add "Start workout": open the Start choices at once.
  Future<void> _handleStartRequest() async {
    if (!mounted || !ref.read(startWorkoutRequestProvider)) return;
    ref.read(startWorkoutRequestProvider.notifier).done();
    final exercises = await ref.read(bundledExercisesProvider.future);
    if (!mounted) return;
    await showStartSessionSheet(context, ref: ref, allExercises: exercises);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _openLibrary(_Library library) {
    setState(() {
      _library = library;
      _muscleFilter = null;
      _difficultyFilter = null;
      _search = '';
    });
    _tabs.animateTo(1);
  }

  @override
  Widget build(BuildContext context) {
    final exercisesAsync = ref.watch(bundledExercisesProvider);
    ref.listen<bool>(startWorkoutRequestProvider, (_, next) {
      if (next) _handleStartRequest();
    });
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
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Plan'),
            Tab(text: 'Exercises'),
            Tab(text: 'History'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Start workout',
        shape: const CircleBorder(),
        onPressed: exercisesAsync.hasValue
            ? () => showStartSessionSheet(
                context,
                ref: ref,
                allExercises: exercisesAsync.value!,
              )
            : null,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.play, size: 18),
              Text(
                'Start',
                style: text.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context)
                      .floatingActionButtonTheme
                      .foregroundColor,
                ),
              ),
            ],
          ),
        ),
      ),
      body: exercisesAsync.when(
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
        data: (allExercises) => Column(
          children: [
            if (activeSession != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, 0),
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
                      onPressed: () =>
                          _resumeSession(context, activeSession, allExercises),
                      child: const Text('Resume'),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                // Tabs change by tapping only, so horizontal chip rows and
                // lists never fight a sideways swipe.
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildWeeklyAndRoutinesList(
                    context,
                    weeklyPlans,
                    routines,
                    allExercises,
                    todayWeekday,
                    colors,
                  ),
                  _buildExercisesTab(context, allExercises),
                  _buildHistoryList(context, sessions, allExercises),
                ],
              ),
            ),
          ],
        ),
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

  bool _matchesSearch(Exercise e, String q) =>
      q.isEmpty ||
      e.name.toLowerCase().contains(q) ||
      e.equipment.toLowerCase().contains(q) ||
      e.muscleGroup.label.toLowerCase().contains(q);

  Widget _buildExercisesTab(BuildContext context, List<Exercise> allExercises) {
    final text = context.text;
    final colors = context.colors;
    final q = _search.trim().toLowerCase();
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    final inLibrary = allExercises
        .where((e) => _library.includes(e) && _matchesSearch(e, q))
        .toList();

    int musclesCount(MuscleGroup m) => inLibrary
        .where(
          (e) =>
              e.muscleGroup == m &&
              (_difficultyFilter == null || e.difficulty == _difficultyFilter),
        )
        .length;
    int levelCount(DifficultyLevel d) => inLibrary
        .where(
          (e) =>
              e.difficulty == d &&
              (_muscleFilter == null || e.muscleGroup == _muscleFilter),
        )
        .length;

    final items = inLibrary.where((e) {
      if (_muscleFilter != null && e.muscleGroup != _muscleFilter) return false;
      if (_difficultyFilter != null && e.difficulty != _difficultyFilter) {
        return false;
      }
      return true;
    }).toList();

    final muscles = MuscleGroup.values
        .where((m) => _library.usesMuscleFilter && musclesCount(m) > 0)
        .toList();
    final filtersActive =
        _muscleFilter != null ||
        _difficultyFilter != null ||
        _search.trim().isNotEmpty;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.xs),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search exercises or equipment',
              prefixIcon: Icon(LucideIcons.search),
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
        ),
        Expanded(
          // Filters scroll together with the list, so with the keyboard open
          // or on a small phone the exercises are never squeezed out of view.
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // A wrapping row (not a scrolling one) so all five are always visible.
                    // Hidden while typing so the results get the room.
                    if (!keyboardOpen)
                      Padding(
                        padding: Insets.screen,
                        child: SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            spacing: Gap.xs,
                            children: [
                              for (final lib in _Library.values)
                                ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(lib.label),
                                  selected: _library == lib,
                                  onSelected: (_) => setState(() {
                                    _library = lib;
                                    _muscleFilter = null;
                                    _difficultyFilter = null;
                                  }),
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (muscles.isNotEmpty && !keyboardOpen)
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: Insets.screen,
                          children: [
                            for (final m in muscles)
                              Padding(
                                padding: const EdgeInsets.only(right: Gap.xs),
                                child: FilterChip(
                                  label: Text('${m.label} ${musclesCount(m)}'),
                                  selected: _muscleFilter == m,
                                  showCheckmark: false,
                                  // Tap again to clear.
                                  onSelected: (_) => setState(
                                    () => _muscleFilter = _muscleFilter == m
                                        ? null
                                        : m,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.sm, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${items.length} ${items.length == 1 ? 'exercise' : 'exercises'}',
                              style: text.labelLarge,
                            ),
                          ),
                          if (filtersActive)
                            TextButton(
                              onPressed: () => setState(() {
                                _muscleFilter = null;
                                _difficultyFilter = null;
                                _search = '';
                              }),
                              child: const Text('Clear filters'),
                            ),
                          if (_library != _Library.warmup)
                            PopupMenuButton<DifficultyLevel?>(
                              tooltip: 'Filter by level',
                              onSelected: (d) => setState(
                                // Choosing the active level again clears it.
                                () => _difficultyFilter = d == _difficultyFilter
                                    ? null
                                    : d,
                              ),
                              itemBuilder: (_) => [
                                for (final d in DifficultyLevel.values)
                                  PopupMenuItem<DifficultyLevel?>(
                                    value: d,
                                    enabled:
                                        levelCount(d) > 0 ||
                                        _difficultyFilter == d,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${d.label} (${levelCount(d)})',
                                          ),
                                        ),
                                        if (_difficultyFilter == d)
                                          const Icon(
                                            LucideIcons.check,
                                            size: 16,
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Gap.sm,
                                  vertical: Gap.xs,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _difficultyFilter?.label ?? 'Any level',
                                      style: text.labelLarge?.copyWith(
                                        color: _difficultyFilter == null
                                            ? colors.onSurfaceVariant
                                            : context.fit.accentText,
                                      ),
                                    ),
                                    const SizedBox(width: Gap.xxs),
                                    const Icon(
                                      LucideIcons.slidersHorizontal,
                                      size: 16,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!keyboardOpen)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Gap.lg,
                          0,
                          Gap.lg,
                          Gap.xs,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.tonalIcon(
                            onPressed: () => showCreateExerciseSheet(context),
                            icon: const Icon(LucideIcons.plus, size: 16),
                            label: const Text('Create exercise'),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ..._exerciseSlivers(context, items),
            ],
          ),
        ),
      ],
    );
  }

  String _exerciseSubtitle(Exercise ex) => switch (ex.category) {
    WorkoutCategory.cardio => '${ex.equipment}, ${ex.defaultReps}',
    WorkoutCategory.warmup || WorkoutCategory.cooldown =>
      '${ex.muscleGroup.label}, ${ex.defaultSets} x ${ex.defaultReps}',
    _ =>
      '${ex.muscleGroup.label}, ${ex.difficulty.label}, ${ex.defaultSets} x ${ex.defaultReps}',
  };

  List<Widget> _exerciseSlivers(BuildContext context, List<Exercise> items) {
    if (items.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(Gap.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.search,
                    size: 36,
                    color: context.colors.onSurfaceVariant,
                  ),
                  const SizedBox(height: Gap.sm),
                  Text('No exercises match', style: context.text.titleMedium),
                  const SizedBox(height: Gap.xxs),
                  Text(
                    'Try another muscle or level, or clear the filters.',
                    style: context.text.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: Gap.sm),
                  FilledButton.tonal(
                    onPressed: () => setState(() {
                      _muscleFilter = null;
                      _difficultyFilter = null;
                      _search = '';
                    }),
                    child: const Text('Clear filters'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }

    // Strength training with no body part chosen: one section per part.
    final grouped = _library == _Library.strength && _muscleFilter == null;
    final entries = <Object>[
      if (grouped)
        for (final (m, list) in StrengthTraining.byBodyPart(items)) ...[
          (m, list.length),
          ...list,
        ]
      else
        ...items,
    ];

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          Gap.lg,
          Gap.xxs,
          Gap.lg,
          Gap.huge + Gap.xl,
        ),
        sliver: SliverList.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            if (entry is (MuscleGroup, int)) {
              return Padding(
                padding: EdgeInsets.only(
                  top: index == 0 ? Gap.xs : Gap.md,
                  bottom: Gap.xs,
                ),
                child: Semantics(
                  header: true,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.$1.label,
                          style: context.text.titleMedium,
                        ),
                      ),
                      Text(
                        '${entry.$2} exercises',
                        style: context.text.labelSmall,
                      ),
                    ],
                  ),
                ),
              );
            }
            final ex = entry as Exercise;
            return Padding(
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
                    _exerciseSubtitle(ex),
                    style: context.text.bodyMedium,
                  ),
                  trailing: const Icon(LucideIcons.chevronRight, size: 18),
                  onTap: () => showExerciseDetailAndProgress(context, ex),
                ),
              ),
            );
          },
        ),
      ),
    ];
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
        if (!weeklyPlans.any(
          (p) => !p.isRestDay && p.effectiveExerciseIds.isNotEmpty,
        ))
          _SetUpWeekCard(
            onSplits: () => showStarterSplitPickerSheet(context, ref),
            onBuildOwn: () => _showRoutineBuilder(
              context,
              allExercises.where((e) => e.category.isPlannable).toList(),
            ),
          )
        else
          _TodayCard(
            plan: weeklyPlans[todayWeekday - 1],
            onStart: () => showStartSessionSheet(
              context,
              ref: ref,
              allExercises: allExercises,
            ),
            onBrowseStretches: () => _openLibrary(_Library.stretch),
          ),
        const SizedBox(height: Gap.md),
        // Title and buttons share a line when they fit; on narrow phones or
        // with large text the buttons drop below the title.
        OverflowBar(
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.end,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('This week', style: text.titleMedium),
                IconButton(
                  tooltip: _weekExpanded
                      ? 'Show only today'
                      : 'Show all 7 days',
                  onPressed: () =>
                      setState(() => _weekExpanded = !_weekExpanded),
                  icon: Icon(
                    _weekExpanded
                        ? LucideIcons.chevronsDownUp
                        : LucideIcons.chevronsUpDown,
                    size: 20,
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: () => showStarterSplitPickerSheet(context, ref),
                  child: const Text('Starter splits'),
                ),
                TextButton(
                  onPressed: () => _showRoutineBuilder(
                    context,
                    allExercises.where((e) => e.category.isPlannable).toList(),
                  ),
                  child: const Text('New routine'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        ...List.generate(7, (idx) {
          final wd = idx + 1;
          final plan = weeklyPlans[idx];
          final isToday = wd == todayWeekday;
          if (!_weekExpanded && !isToday) return const SizedBox.shrink();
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
                  foregroundColor: isToday
                      ? colors.onPrimary
                      : colors.onSurfaceVariant,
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
                        icon: Icon(
                          LucideIcons.play,
                          size: 18,
                          color: fit.steps,
                        ),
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
                      'No extra routines saved. Tap Build to create one.',
                      style: text.bodyMedium,
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: () => _showRoutineBuilder(context, allExercises),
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
                        Expanded(child: Text(t.name, style: text.titleMedium)),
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
    // Sessions with no finished set (opened and abandoned) are not history.
    final finished = sessions
        .where((s) => !s.isInProgress && s.completedSets > 0)
        .toList();

    if (finished.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.history, size: 32, color: fit.accentText),
              const SizedBox(height: Gap.sm),
              Text(
                'No finished workout sessions yet.',
                style: text.titleMedium,
              ),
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

    // One card per day; every workout from that day sits inside it.
    final byDay = <String, List<WorkoutSession>>{};
    for (final s in finished) {
      byDay.putIfAbsent(FitStorage.dateKey(s.startedAt), () => []).add(s);
    }
    final days = byDay.entries.toList()..sort((a, b) => b.key.compareTo(a.key));
    final todayKey = ref.watch(currentDateKeyProvider);
    final yesterdayKey = FitStorage.dateKey(
      DateTime.now().subtract(const Duration(days: 1)),
    );

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.xs,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      itemCount: days.length,
      itemBuilder: (_, idx) {
        final day = days[idx];
        final list = day.value
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
        final date = DateTime.parse(day.key);
        final title = day.key == todayKey
            ? 'Today, ${DateFormat.MMMd().format(date)}'
            : day.key == yesterdayKey
            ? 'Yesterday, ${DateFormat.MMMd().format(date)}'
            : DateFormat.yMMMEd().format(date);
        final minutes = list.fold<int>(0, (a, s) => a + s.elapsedSeconds) ~/ 60;
        final kcal = list.fold<int>(0, (a, s) => a + s.estimatedCalories);
        final sets = list.fold<int>(0, (a, s) => a + s.completedSets);
        return Padding(
          padding: const EdgeInsets.only(bottom: Gap.xs),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              key: PageStorageKey<String>('history_${day.key}'),
              initiallyExpanded: idx == 0,
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: Insets.card,
              leading: Icon(LucideIcons.calendarCheck, color: fit.steps),
              title: Text(title, style: text.titleMedium),
              subtitle: Text(
                '${list.length} ${list.length == 1 ? 'workout' : 'workouts'}'
                ' · ${minutes}m · $sets sets · ~${numFmt.format(kcal)} kcal',
                style: text.bodyMedium,
              ),
              children: [
                for (final s in list)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: Gap.lg,
                    ),
                    title: Text(
                      s.dayLabel ?? s.routineName,
                      style: text.titleMedium,
                    ),
                    subtitle: Text(
                      '${DateFormat.jm().format(s.startedAt)} · '
                      '${(s.elapsedSeconds / 60).ceil()}m · ${s.completedSets} sets · '
                      '${units == UnitSystem.imperial ? '${numFmt.format(UnitConverter.kgToLb(s.totalVolumeKg).round())} lb' : '${numFmt.format(s.totalVolumeKg.round())} kg'}'
                      ' · ~${numFmt.format(s.estimatedCalories)} kcal',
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
              ],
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
      for (final e in exercises)
        targets[e.id] ?? WorkoutAnalytics.plannedFor(e),
    ];

    if (!context.mounted) return;
    // Resume goes straight back to where the session was left: no warm-up,
    // same exercise, same part, same clock.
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

  Future<void> _showRoutineBuilder(
    BuildContext context,
    List<Exercise> allExercises,
  ) async {
    allExercises = allExercises.where((e) => e.category.isPlannable).toList();
    final nameCtrl = TextEditingController();
    final selectedIds = <String>{};
    var builderSearch = '';
    MuscleGroup? builderMuscle;
    final selectedDays = <int>{
      DateTime.monday,
      DateTime.wednesday,
      DateTime.friday,
    };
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
                      NameField(
                        controller: nameCtrl,
                        label: 'Routine name',
                        hint: 'Upper body strength',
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
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Search exercise, muscle or equipment',
                          prefixIcon: Icon(LucideIcons.search),
                        ),
                        textInputAction: TextInputAction.search,
                        onChanged: (v) =>
                            setSheetState(() => builderSearch = v),
                      ),
                      const SizedBox(height: Gap.xs),
                      MuscleFilterChips(
                        selected: builderMuscle,
                        onChanged: (m) =>
                            setSheetState(() => builderMuscle = m),
                      ),
                      Expanded(
                        child: Builder(
                          builder: (_) {
                            final q = builderSearch.trim().toLowerCase();
                            final shown = allExercises.where((e) {
                              if (builderMuscle != null &&
                                  e.muscleGroup != builderMuscle) {
                                return false;
                              }
                              return q.isEmpty ||
                                  e.name.toLowerCase().contains(q) ||
                                  e.muscleGroup.label.toLowerCase().contains(
                                    q,
                                  ) ||
                                  e.equipment.toLowerCase().contains(q);
                            }).toList();
                            if (shown.isEmpty) {
                              return Center(
                                child: Text(
                                  'No exercise found',
                                  style: text.titleMedium,
                                ),
                              );
                            }
                            return ListView.builder(
                              controller: scrollCtrl,
                              itemCount: shown.length,
                              itemBuilder: (_, idx) {
                                final ex = shown[idx];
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
                                    setState(() => _tabs.animateTo(0));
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

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.plan,
    required this.onStart,
    required this.onBrowseStretches,
  });

  final WorkoutRoutine plan;
  final VoidCallback onStart;
  final VoidCallback onBrowseStretches;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final count = plan.effectiveExerciseIds.length;
    final rest = plan.isRestDay || count == 0;

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Row(
          children: [
            Icon(
              rest ? LucideIcons.moon : LucideIcons.dumbbell,
              color: rest ? context.colors.onSurfaceVariant : fit.steps,
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rest ? 'Rest day' : 'Today: ${plan.displayLabel}',
                    style: text.titleMedium,
                  ),
                  Text(
                    rest
                        ? 'Recover, or loosen up with a stretch.'
                        : '$count ${count == 1 ? 'exercise' : 'exercises'}',
                    style: text.bodyMedium,
                  ),
                ],
              ),
            ),
            if (rest)
              TextButton(
                onPressed: onBrowseStretches,
                child: const Text('Stretches'),
              )
            else
              FilledButton.tonal(
                onPressed: onStart,
                child: const Text('Start'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shown until the user has any workout planned, instead of a "Rest day" for
/// every weekday.
class _SetUpWeekCard extends StatelessWidget {
  const _SetUpWeekCard({required this.onSplits, required this.onBuildOwn});

  final VoidCallback onSplits;
  final VoidCallback onBuildOwn;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Set up your week', style: text.titleMedium),
            const SizedBox(height: Gap.xxs),
            Text(
              'Pick a ready-made split (push/pull/legs, upper/lower, full '
              'body) or build your own. You can start a workout any time.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                FilledButton.tonal(
                  onPressed: onSplits,
                  child: const Text('Choose a split'),
                ),
                OutlinedButton(
                  onPressed: onBuildOwn,
                  child: const Text('Build my own'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
