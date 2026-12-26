import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/tab_request_listener.dart';
import '../../core/utils/coach_hello.dart';
import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/exercise_search.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/strength_training.dart';
import '../../core/utils/workout_analytics.dart';
import 'create_exercise_sheet.dart';
import 'exercise_progress_sheet.dart';
import 'session_summary_sheet.dart';
import 'routine_builder_page.dart';
import 'start_session_sheet.dart';
import 'weekly_plan_editor_sheet.dart';
import '../coach/coach_sheet.dart';
import '../tour/app_tour.dart';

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

  /// "My routines" can be folded away.
  bool _routinesExpanded = true;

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
    final todayWeekday = DateTime.now().weekday;
    final text = context.text;
    final colors = context.colors;

    return TabRequestListener(
      tab: 2,
      controller: _tabs,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Workouts'),
          actions: const [
            CoachButton(page: CoachPage.workouts),
            SizedBox(width: Gap.sm),
          ],
          bottom: TabBar(
            controller: _tabs,
            tabs: const [
              TourTarget(
                id: 'workouts_plan',
                child: Tab(text: 'Plan'),
              ),
              TourTarget(
                id: 'workouts_exercises',
                child: Tab(text: 'Exercises'),
              ),
              TourTarget(
                id: 'workouts_history',
                child: Tab(text: 'History'),
              ),
            ],
          ),
        ),
        floatingActionButton: TourTarget(
          id: 'workouts_start',
          child: FloatingActionButton(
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

  Widget _buildExercisesTab(BuildContext context, List<Exercise> allExercises) {
    final text = context.text;
    final colors = context.colors;
    final q = _search.trim().toLowerCase();
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    final inLibrary = ExerciseSearch.filter(
      allExercises.where(_library.includes).toList(),
      q,
    );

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

    final myRoutines = routines
        .where((r) => !r.isTemplate && !r.id.startsWith('week_day_'))
        .toList();
    final hasWeek = weeklyPlans.any(
      (p) => !p.isRestDay && p.effectiveExerciseIds.isNotEmpty,
    );
    void newRoutine() => _showRoutineBuilder(
      context,
      allExercises.where((e) => e.category.isPlannable).toList(),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gap.lg,
        Gap.sm,
        Gap.lg,
        Gap.huge + Gap.xl,
      ),
      children: [
        // One tap to an empty workout: add exercises as you go.
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: Gap.md),
            shape: RoundedRectangleBorder(borderRadius: Radii.cardBorder),
          ),
          onPressed: () =>
              openSession(context, ref: ref, allExercises: allExercises),
          icon: const Icon(LucideIcons.plus, size: 20),
          label: const Text('Start empty workout'),
        ),
        const SizedBox(height: Gap.sm),
        if (hasWeek)
          _TodayCard(
            plan: weeklyPlans[todayWeekday - 1],
            onStart: () => showStartSessionSheet(
              context,
              ref: ref,
              allExercises: allExercises,
              initialRoutine: weeklyPlans[todayWeekday - 1],
            ),
            onBrowseStretches: () => _openLibrary(_Library.stretch),
          ),
        const SizedBox(height: Gap.md),
        Text('Routines', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        TourTarget(
          id: 'workouts_routines',
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: Radii.inputBorder,
                    ),
                  ),
                  onPressed: newRoutine,
                  icon: const Icon(LucideIcons.clipboardList, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('New routine'),
                  ),
                ),
              ),
              const SizedBox(width: Gap.xs),
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: Radii.inputBorder,
                    ),
                  ),
                  onPressed: () => showStarterSplitPickerSheet(context, ref),
                  icon: const Icon(LucideIcons.search, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Starter splits'),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.sm),
        InkWell(
          borderRadius: Radii.inputBorder,
          onTap: () => setState(() => _routinesExpanded = !_routinesExpanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Row(
              children: [
                Icon(
                  _routinesExpanded
                      ? LucideIcons.chevronDown
                      : LucideIcons.chevronRight,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: Gap.xxs),
                Text(
                  'My routines (${myRoutines.length})',
                  style: text.labelLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_routinesExpanded) ...[
          if (myRoutines.isEmpty)
            Card(
              child: Padding(
                padding: Insets.card,
                child: Text(
                  'No routines yet. Tap New routine to save the exercises '
                  'you do often, then start them in one tap.',
                  style: text.bodyMedium,
                ),
              ),
            )
          else
            for (final r in myRoutines)
              _RoutineCard(
                routine: r,
                now: now,
                byId: byId,
                onEdit: () =>
                    _showRoutineBuilder(context, allExercises, editing: r),
                onStart: () => showStartSessionSheet(
                  context,
                  ref: ref,
                  allExercises: allExercises,
                  initialRoutine: r,
                ),
                onDelete: () =>
                    ref.read(routinesProvider.notifier).deleteRoutine(r.id),
              ),
        ],
        const SizedBox(height: Gap.md),
        if (!hasWeek) ...[
          _SetUpWeekCard(
            onSplits: () => showStarterSplitPickerSheet(context, ref),
            onBuildOwn: newRoutine,
          ),
          const SizedBox(height: Gap.sm),
        ],
        ...[
          Row(
            children: [
              Expanded(child: Text('This week', style: text.titleMedium)),
              IconButton(
                tooltip: _weekExpanded ? 'Show only today' : 'Show all 7 days',
                onPressed: () => setState(() => _weekExpanded = !_weekExpanded),
                icon: Icon(
                  _weekExpanded
                      ? LucideIcons.chevronsDownUp
                      : LucideIcons.chevronsUpDown,
                  size: 20,
                ),
              ),
            ],
          ),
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
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: Gap.md,
                  ),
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
                          style: text.labelSmall?.copyWith(
                            color: fit.accentText,
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    plan.isRestDay
                        ? 'Recovery'
                        : '$count ${count == 1 ? 'exercise' : 'exercises'}',
                    style: text.bodyMedium,
                  ),
                  trailing: !plan.isRestDay && count > 0
                      ? IconButton(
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
                        )
                      : const Icon(LucideIcons.chevronRight, size: 18),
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
        ],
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

  Future<void> _showRoutineBuilder(
    BuildContext context,
    List<Exercise> allExercises, {
    WorkoutRoutine? editing,
  }) => showRoutineBuilder(
    context,
    ref,
    allExercises,
    editing: editing,
    onSaved: () {
      if (mounted) setState(() => _tabs.animateTo(0));
    },
  );
}

/// A routine: name, edit and delete, the exercises in it, and a small
/// Start button.
class _RoutineCard extends StatelessWidget {
  const _RoutineCard({
    required this.routine,
    required this.now,
    required this.byId,
    required this.onStart,
    this.onDelete,
    this.onEdit,
  });

  final VoidCallback? onEdit;
  final WorkoutRoutine routine;
  final DateTime now;
  final Map<String, Exercise> byId;
  final VoidCallback onStart;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final ids = routine.effectiveExerciseIds;
    final names = ids.map((id) => byId[id]?.name).whereType<String>().toList();
    final schedule = routine.weekdays.isEmpty
        ? null
        : routine.formatNextSchedule(now);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Card(
        clipBehavior: Clip.antiAlias,
        // Tapping the card opens the routine (same as Start): its exercises
        // in order, drag to rearrange, Edit at the top.
        child: InkWell(
          onTap: onStart,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.xs, Gap.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(routine.name, style: text.titleMedium),
                    ),
                    if (onEdit != null)
                      IconButton(
                        tooltip: 'Edit routine',
                        onPressed: onEdit,
                        icon: const Icon(LucideIcons.pencil, size: 18),
                      ),
                    if (onDelete != null)
                      IconButton(
                        tooltip: 'Delete routine',
                        onPressed: onDelete,
                        icon: const Icon(LucideIcons.trash2, size: 18),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: Gap.sm),
                  child: Text(
                    names.isEmpty
                        ? '${ids.length} exercises'
                        : names.join(', '),
                    style: text.bodyMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: Gap.xs),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          ?schedule,
                          if (routine.completedCount > 0)
                            'done ${routine.completedCount}x',
                        ].join(' · '),
                        style: text.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.sm),
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: Gap.md,
                          ),
                        ),
                        onPressed: onStart,
                        icon: const Icon(LucideIcons.play, size: 16),
                        label: Text(
                          'Start',
                          semanticsLabel: 'Start ${routine.name}',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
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
