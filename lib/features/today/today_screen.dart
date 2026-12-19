import 'dart:math' as math;

import 'package:confetti/confetti.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_animations/flutter_staggered_animations.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/activity_provider.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/progress_ring.dart';
import '../../core/widgets/protein_details_sheet.dart';
import '../learn/learn_screen.dart';
import '../workouts/start_session_sheet.dart';
import 'quick_add_sheet.dart';
import 'water_sheet.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key, this.isWide = false});

  final bool isWide;

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  late final ConfettiController _confetti =
      ConfettiController(duration: const Duration(milliseconds: 1200));
  bool _heroPlayed = false;
  String? _dismissedTipDate;

  @override
  void initState() {
    super.initState();
    _dismissedTipDate = FitStorage.loadDismissedTipDateKey();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(activityProvider.notifier).startMonitoring();
      }
    });
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _maybeCelebrate({
    required String goalId,
    required double prevRatio,
    required double nextRatio,
    required String label,
  }) {
    final todayKey = ref.read(currentDateKeyProvider);
    final celebratedDate = FitStorage.loadCelebratedDate(goalId);
    if (!HealthCalculators.shouldCelebrateGoalToday(
      previousRatio: prevRatio,
      nextRatio: nextRatio,
      celebratedDateKey: celebratedDate,
      todayDateKey: todayKey,
    )) {
      return;
    }

    FitStorage.markCelebrated(goalId, todayKey);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    if (!MediaQuery.disableAnimationsOf(context)) {
      _confetti.play();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label goal reached')),
    );
  }

  String _greeting(DateTime now) {
    if (now.hour < 12) return 'Good morning';
    if (now.hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final numFmt = NumberFormat.decimalPattern();

    final profile = ref.watch(userProfileProvider);
    final plan = ref.watch(nutritionPlanProvider);
    final activity = ref.watch(activityProvider);
    final waterMl = ref.watch(todayWaterMlProvider);
    final nutrition = ref.watch(todayNutritionTotalsProvider);
    final weights = ref.watch(weightEntriesProvider);
    final routines = ref.watch(routinesProvider);
    final stepHistory = ref.watch(stepHistoryProvider);
    final allFoods = ref.watch(allFoodsProvider).value ?? const [];
    final dailyTip = ref.watch(dailyTipProvider);
    final todayKey = ref.watch(currentDateKeyProvider);

    ref.listen<ActivityState>(activityProvider, (prev, next) {
      final goal = ref.read(userProfileProvider).dailyStepGoal;
      _maybeCelebrate(
        goalId: 'steps',
        prevRatio: (prev?.todaySteps ?? 0) / goal,
        nextRatio: next.todaySteps / goal,
        label: 'Steps',
      );
    });

    ref.listen<int>(todayWaterMlProvider, (prev, next) {
      final goal = ref.read(nutritionPlanProvider).waterGoalMl;
      _maybeCelebrate(
        goalId: 'water',
        prevRatio: (prev ?? 0) / goal,
        nextRatio: next / goal,
        label: 'Water',
      );
    });

    final stepRatio =
        (activity.todaySteps / profile.dailyStepGoal).clamp(0.0, 2.0);
    final calRatio =
        (nutrition.calories / plan.targetCalories).clamp(0.0, 2.0);
    final waterRatio = (waterMl / plan.waterGoalMl).clamp(0.0, 2.0);

    final now = DateTime.now();
    final streak = HealthCalculators.computeStepStreak(
      snapshots: stepHistory,
      dailyStepGoal: profile.dailyStepGoal,
      today: now,
    );
    final remainingCalories = (plan.targetCalories - nutrition.calories).round();
    final remainingProtein =
        math.max(0.0, plan.proteinPlan.targetGrams - nutrition.proteinG);
    final proteinSuggestions = HealthCalculators.suggestProteinGapFoods(
      remainingProteinG: remainingProtein,
      foods: allFoods,
      cuisine: profile.cuisinePreference,
    );
    final showDailyTip = dailyTip != null && _dismissedTipDate != todayKey;
    final distanceKm = HealthCalculators.calculateStepDistanceKm(
      steps: activity.todaySteps,
      heightCm: profile.heightCm,
      sex: profile.sex,
    );

    final latestWeight = weights.isNotEmpty ? weights.last : null;
    final prevWeight =
        weights.length >= 2 ? weights[weights.length - 2] : null;
    final weightDelta = (latestWeight != null && prevWeight != null)
        ? latestWeight.weightKg - prevWeight.weightKg
        : null;

    final heroCard = _buildHeroCard(
      context,
      profile: profile,
      activity: activity,
      stepRatio: stepRatio,
      calRatio: calRatio,
      waterRatio: waterRatio,
      waterMl: waterMl,
      waterGoalMl: plan.waterGoalMl,
      caloriesConsumed: nutrition.calories,
      caloriesGoal: plan.targetCalories,
      numFmt: numFmt,
    );

    final animatedHero = _heroPlayed || MediaQuery.disableAnimationsOf(context)
        ? heroCard
        : heroCard
            .animate(onComplete: (_) => _heroPlayed = true)
            .fadeIn(
              duration: Motion.medium,
              curve: Motion.emphasizedDecelerate,
            )
            .slideY(
              begin: 0.05,
              end: 0,
              duration: Motion.medium,
              curve: Motion.emphasizedDecelerate,
            );

    final tiles = <Widget>[
      _MetricTile(
        icon: LucideIcons.droplets,
        color: fit.water,
        label: 'Water',
        value: numFmt.format(waterMl),
        unit: 'ml',
        progress: waterRatio,
        trailingAction: IconButton(
          tooltip: 'Quick add 250 ml water',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          onPressed: () async {
            HapticFeedback.lightImpact();
            final entry = await ref.read(waterLogProvider.notifier).addWater(250);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context)
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(
                  duration: const Duration(seconds: 5),
                  content: const Text('Water logged (250 ml)'),
                  action: SnackBarAction(
                    label: 'Undo',
                    onPressed: () => ref
                        .read(waterLogProvider.notifier)
                        .removeEntry(entry.id),
                  ),
                ),
              );
          },
          icon: Icon(LucideIcons.plus, size: 18, color: fit.water),
        ),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => const WaterTrackerSheet(),
        ),
      ),
      _MetricTile(
        icon: LucideIcons.flame,
        color: remainingCalories >= 0 ? fit.calories : fit.warning,
        label: remainingCalories >= 0 ? 'Left' : 'Over',
        value: numFmt.format(remainingCalories.abs()),
        unit: 'kcal',
        subtitleText: remainingProtein > 1
            ? '${remainingProtein.round()}g protein left'
            : 'Protein goal met',
        progress: calRatio,
        onTap: () => ref.read(navTabProvider.notifier).select(1),
      ),
      _MetricTile(
        icon: LucideIcons.timer,
        color: fit.steps,
        label: 'Active',
        value: '${activity.activeMinutes}',
        unit: activity.activeMinutesEstimated ? 'min (est.)' : 'min',
        subtitleText: '${distanceKm.toStringAsFixed(1)} km',
        progress: (activity.activeMinutes / 30).clamp(0.0, 1.0),
        onTap: () => _showStepsDetailSheet(context, activity, profile, numFmt),
      ),
      _MetricTile(
        icon: LucideIcons.scale,
        color: fit.accentText,
        label: 'Weight',
        value: latestWeight != null
            ? (profile.unitSystem == UnitSystem.imperial
                ? UnitConverter.kgToLb(latestWeight.weightKg).toStringAsFixed(1)
                : latestWeight.weightKg.toStringAsFixed(1))
            : '—',
        unit: latestWeight != null
            ? (profile.unitSystem == UnitSystem.imperial ? 'lb' : 'kg')
            : 'No weigh-in',
        progress: latestWeight != null ? 1.0 : 0.0,
        subtitleIcon: weightDelta == null
            ? null
            : (weightDelta <= 0
                ? LucideIcons.trendingDown
                : LucideIcons.trendingUp),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => const WeightLogSheet(),
        ),
      ),
    ];

    final contextualCard = _buildContextualCard(
      context,
      now: now,
      activity: activity,
      caloriesEaten: nutrition.calories,
      routines: routines,
    );

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.md,
                Gap.lg,
                Gap.sm,
              ),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_greeting(now)}, ${profile.name.trim().split(RegExp(r'\s+')).first}',
                            style: text.headlineMedium,
                          ),
                          const SizedBox(height: Gap.xxs),
                          Text(
                            DateFormat.MMMEd().format(now),
                            style: text.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      label:
                          '$streak day streak, days reaching 60% of step goal',
                      child: Tooltip(
                        message:
                            'Streak counts days reaching 60% of step goal',
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Gap.sm,
                            vertical: Gap.xs,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(Gap.xl),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.flame,
                                size: 18,
                                color: fit.accentText,
                              ),
                              const SizedBox(width: Gap.xxs),
                              Text(
                                '$streak',
                                style: text.labelLarge,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              sliver: SliverToBoxAdapter(child: animatedHero),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: Gap.md)),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              sliver: SliverToBoxAdapter(
                child: AnimationLimiter(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = widget.isWide ? 4 : 2;
                      final totalGap = Gap.sm * (cols - 1);
                      final tileWidth =
                          (constraints.maxWidth - totalGap) / cols;
                      return Wrap(
                        spacing: Gap.sm,
                        runSpacing: Gap.sm,
                        children: [
                          for (var i = 0; i < tiles.length; i++)
                            SizedBox(
                              width: tileWidth,
                              child: AnimationConfiguration.staggeredGrid(
                                position: i,
                                columnCount: cols,
                                duration:
                                    motionDuration(context, Motion.medium),
                                delay: motionDuration(context, Motion.stagger),
                                child: SlideAnimation(
                                  verticalOffset: 20,
                                  curve: Motion.emphasizedDecelerate,
                                  child: FadeInAnimation(child: tiles[i]),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: Gap.md)),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              sliver: SliverToBoxAdapter(child: contextualCard),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: Gap.sm)),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
              sliver: SliverToBoxAdapter(
                child: Card(
                  child: Padding(
                    padding: Insets.card,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.beef,
                                color: fit.protein, size: 18),
                            const SizedBox(width: Gap.xs),
                            Expanded(
                              child: Text(
                                remainingProtein > 1
                                    ? '${remainingProtein.round()} g protein to go'
                                    : 'Protein goal reached (${nutrition.proteinG.round()} g)',
                                style: text.titleMedium,
                              ),
                            ),
                            TextButton(
                              onPressed: () => showProteinDetailsSheet(
                                context,
                                ref: ref,
                                plan: plan,
                                totals: nutrition,
                                profile: profile,
                                allFoods: allFoods,
                              ),
                              child: Text('Why ${plan.proteinPlan.targetGrams.round()}g?'),
                            ),
                          ],
                        ),
                        if (remainingProtein > 2 &&
                            proteinSuggestions.isNotEmpty) ...[
                          const SizedBox(height: Gap.xxs),
                          Text(
                            'Try: ${proteinSuggestions.map((f) => '${f.name.split('(').first.trim()} (${f.proteinG.round()}g)').join(' · ')}',
                            style: text.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (showDailyTip) ...[
              const SliverToBoxAdapter(child: SizedBox(height: Gap.sm)),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                sliver: SliverToBoxAdapter(
                  child: Card(
                    child: Padding(
                      padding: Insets.card,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(LucideIcons.lightbulb,
                                  color: fit.accentText, size: 18),
                              const SizedBox(width: Gap.xs),
                              Expanded(
                                child: Text('Daily tip', style: text.titleMedium),
                              ),
                              IconButton(
                                tooltip: 'Dismiss today\'s tip',
                                visualDensity: VisualDensity.compact,
                                onPressed: () async {
                                  await FitStorage.dismissTipForDate(todayKey);
                                  if (mounted) {
                                    setState(() => _dismissedTipDate = todayKey);
                                  }
                                },
                                icon: const Icon(LucideIcons.x, size: 18),
                              ),
                            ],
                          ),
                          Text(dailyTip.text, style: text.bodyMedium),
                          const SizedBox(height: Gap.xs),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const LearnScreen(
                                    initialTab: LearnTab.tips,
                                  ),
                                ),
                              ),
                              icon: const Icon(LucideIcons.bookOpen, size: 16),
                              label: const Text('All tips & Learn guides'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SliverToBoxAdapter(
              child: SizedBox(height: Gap.huge + Gap.xl),
            ),
          ],
        ),
        Align(
          alignment: Alignment.topCenter,
          child: RepaintBoundary(
            child: ConfettiWidget(
              confettiController: _confetti,
              blastDirectionality: BlastDirectionality.explosive,
              numberOfParticles: 24,
              maxBlastForce: 18,
              gravity: 0.25,
              colors: [
                colors.primary,
                fit.steps,
                fit.water,
                fit.fat,
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCard(
    BuildContext context, {
    required UserProfile profile,
    required ActivityState activity,
    required double stepRatio,
    required double calRatio,
    required double waterRatio,
    required int waterMl,
    required int waterGoalMl,
    required double caloriesConsumed,
    required double caloriesGoal,
    required NumberFormat numFmt,
  }) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final stepPct = (stepRatio * 100).round();

    return Pressable(
      onTap: () => _showStepsDetailSheet(context, activity, profile, numFmt),
      child: Container(
        padding: Insets.heroCard,
        decoration: BoxDecoration(
          gradient: fit.heroGradient,
          borderRadius: Radii.heroBorder,
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          children: [
            ConcentricRingsHero(
              stepsProgress: stepRatio,
              caloriesProgress: calRatio,
              waterProgress: waterRatio,
              stepsColor: fit.steps,
              caloriesColor: fit.calories,
              waterColor: fit.water,
              trackColor: fit.ringTrack,
              semanticsLabel: 'Daily rings: steps, calories, water',
              semanticsValue:
                  '${numFmt.format(activity.todaySteps)} of ${numFmt.format(profile.dailyStepGoal)} steps, $stepPct percent. '
                  '${numFmt.format(caloriesConsumed.round())} of ${numFmt.format(caloriesGoal.round())} kcal. '
                  '${numFmt.format(waterMl)} of ${numFmt.format(waterGoalMl)} ml water.',
              center: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: activity.todaySteps.toDouble()),
                duration: motionDuration(context, Motion.progress),
                curve: Curves.easeOutCubic,
                builder: (_, val, _) => FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        numFmt.format(val.round()),
                        style: text.displayLarge,
                      ),
                      Text(
                        'of ${numFmt.format(profile.dailyStepGoal)} steps',
                        style: text.labelSmall,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: Gap.md,
              runSpacing: Gap.xs,
              alignment: WrapAlignment.center,
              children: [
                _LegendDot(color: fit.steps, label: 'Steps'),
                _LegendDot(color: fit.calories, label: 'Calories'),
                _LegendDot(color: fit.water, label: 'Water'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Displays at most ONE contextual card at a time.
  Widget _buildContextualCard(
    BuildContext context, {
    required DateTime now,
    required ActivityState activity,
    required double caloriesEaten,
    required List<WorkoutRoutine> routines,
  }) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;

    if (activity.idleAlertActive) {
      final mins = activity.idleMinutes(now);
      return Card(
        child: Padding(
          padding: Insets.card,
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: fit.warning.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(LucideIcons.footprints, color: fit.warning, size: 20),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Time to move', style: text.titleMedium),
                    Text(
                      'You have been still for $mins min. Take a 2-min walk.',
                      style: text.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Gap.xs),
              FilledButton.tonal(
                onPressed: () =>
                    ref.read(activityProvider.notifier).dismissIdleAlert(),
                child: const Text('Moved'),
              ),
            ],
          ),
        ),
      );
    }

    if (now.hour >= 12 && now.hour <= 15 && caloriesEaten == 0) {
      return Card(
        child: ListTile(
          contentPadding: Insets.card,
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: fit.calories.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.utensils, color: fit.calories, size: 20),
          ),
          title: Text('No meals logged yet today', style: text.titleMedium),
          subtitle: Text('Log lunch in two taps.', style: text.bodyMedium),
          trailing: FilledButton.tonal(
            onPressed: () => ref.read(navTabProvider.notifier).select(1),
            child: const Text('Log lunch'),
          ),
        ),
      );
    }

    final todayPlan = ref.watch(todayDayPlanProvider);
    final customRoutines = routines.where((r) => !r.isTemplate).toList();
    final nextRoutine =
        (todayPlan != null && !todayPlan.isRestDay && todayPlan.effectiveExerciseIds.isNotEmpty)
            ? todayPlan
            : (customRoutines.isNotEmpty ? customRoutines.first : null);
    final allExercises = ref.watch(bundledExercisesProvider).value ?? const [];

    if (todayPlan != null && todayPlan.isRestDay && customRoutines.any((r) => !r.isRestDay)) {
      return Card(
        child: ListTile(
          contentPadding: Insets.card,
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.moon, color: fit.water, size: 20),
          ),
          title: Text('Today: Rest day', style: text.titleMedium),
          subtitle: Text(
            'Recovery day in your weekly split.',
            style: text.bodyMedium,
          ),
          trailing: FilledButton.tonal(
            onPressed: allExercises.isEmpty
                ? () => ref.read(navTabProvider.notifier).select(2)
                : () => showStartSessionSheet(
                      context,
                      ref: ref,
                      allExercises: allExercises,
                    ),
            child: const Text('Start session'),
          ),
        ),
      );
    }

    if (nextRoutine == null) {
      return Card(
        child: ListTile(
          contentPadding: Insets.card,
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.dumbbell, color: fit.steps, size: 20),
          ),
          title: Text('No workout scheduled', style: text.titleMedium),
          subtitle: Text(
            'Set up your Mon–Sun split or pick a template.',
            style: text.bodyMedium,
          ),
          trailing: FilledButton.tonal(
            onPressed: () => ref.read(navTabProvider.notifier).select(2),
            child: const Text('Browse'),
          ),
        ),
      );
    }

    final exCount = nextRoutine.effectiveExerciseIds.length;
    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: fit.steps.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(LucideIcons.dumbbell, color: fit.steps, size: 20),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Today: ${nextRoutine.displayLabel}, $exCount ${exCount == 1 ? 'exercise' : 'exercises'}',
                        style: text.titleMedium,
                      ),
                      Text(
                        nextRoutine.formatNextSchedule(now),
                        style: text.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: allExercises.isEmpty
                    ? () => ref.read(navTabProvider.notifier).select(2)
                    : () => showStartSessionSheet(
                          context,
                          ref: ref,
                          allExercises: allExercises,
                          initialRoutine: nextRoutine,
                        ),
                icon: const Icon(LucideIcons.play, size: 16),
                label: const Text('Start session'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showStepsDetailSheet(
    BuildContext context,
    ActivityState activity,
    UserProfile profile,
    NumberFormat numFmt,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        return Consumer(
          builder: (ctx, sheetRef, _) {
            final liveActivity = sheetRef.watch(activityProvider);
            final text = ctx.text;
            final fit = ctx.fit;
            final distance = HealthCalculators.calculateStepDistanceKm(
              steps: liveActivity.todaySteps,
              heightCm: profile.heightCm,
              sex: profile.sex,
            );
            final kcal = HealthCalculators.calculateStepCalories(
              steps: liveActivity.todaySteps,
              weightKg: profile.weightKg,
            );

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Steps and movement', style: text.headlineMedium),
                    const SizedBox(height: Gap.xs),
                    Text(liveActivity.statusNote, style: text.bodyMedium),
                    const SizedBox(height: Gap.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${numFmt.format(liveActivity.todaySteps)} steps',
                          style: text.displaySmall,
                        ),
                        Text(
                          '${distance.toStringAsFixed(2)} km · ${kcal.round()} kcal',
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.md),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        onPressed: () async {
                          final ok = await sheetRef
                              .read(activityProvider.notifier)
                              .syncWithHealth();
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'Steps synced from Health'
                                      : 'Health access unavailable on this device',
                                ),
                              ),
                            );
                          }
                        },
                        icon: Icon(LucideIcons.refreshCw,
                            size: 18, color: fit.steps),
                        label: const Text('Sync with Health'),
                      ),
                    ),
                    if (!liveActivity.pedometerAvailable) ...[
                      const SizedBox(height: Gap.sm),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: () => sheetRef
                              .read(activityProvider.notifier)
                              .addManualSteps(500),
                          icon: const Icon(LucideIcons.plus, size: 18),
                          label: const Text('Add 500 manual steps'),
                        ),
                      ),
                    ],
                    if (kDebugMode) ...[
                      const SizedBox(height: Gap.sm),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: () {
                            sheetRef
                                .read(activityProvider.notifier)
                                .triggerIdleAlertForDebug();
                            Navigator.pop(sheetCtx);
                          },
                          child: const Text('Trigger debug idle alert'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: Gap.xxs),
        Text(label, style: context.text.labelSmall),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.unit,
    required this.progress,
    required this.onTap,
    this.trailingAction,
    this.subtitleIcon,
    this.subtitleText,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String unit;
  final double progress;
  final VoidCallback onTap;
  final Widget? trailingAction;
  final IconData? subtitleIcon;
  final String? subtitleText;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;

    return MergeSemantics(
      child: Pressable(
        onTap: onTap,
        child: Card(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 132),
            child: Padding(
              padding: Insets.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, color: color, size: 18),
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: Text(
                          label,
                          style: text.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ?trailingAction,
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(value, style: text.displaySmall),
                            ),
                          ),
                          const SizedBox(width: Gap.xxs),
                          Text(unit, style: text.labelSmall),
                          if (subtitleIcon != null) ...[
                            const SizedBox(width: Gap.xxs),
                            Icon(subtitleIcon, size: 14, color: color),
                          ],
                        ],
                      ),
                      if (subtitleText != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitleText!,
                          style: text.labelSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(Gap.xxs),
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: fit.ringTrack,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
