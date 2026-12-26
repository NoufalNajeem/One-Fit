import 'package:clock/clock.dart';
import 'package:confetti/confetti.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../cycle/today_cycle_card.dart';
import '../../core/models/fitness_models.dart';
import '../../core/providers/activity_provider.dart';
import '../../core/providers/burn_providers.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/providers/vitals_provider.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/calories_burned.dart';
import '../../core/utils/goal_weight.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/health_vitals_math.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/progress_ring.dart';
import '../../core/widgets/vitals_panel.dart';
import '../coach/coach_sheet.dart';
import '../learn/learn_screen.dart';
import '../workouts/start_session_sheet.dart';
import 'daily_summary.dart';
import 'quick_add_sheet.dart';
import '../../core/widgets/macro_intake.dart';
import 'water_sheet.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/undo_snack_bar.dart';
import '../tour/app_tour.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key, this.isWide = false});

  final bool isWide;

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  late final ConfettiController _confetti = ConfettiController(
    duration: const Duration(milliseconds: 1200),
  );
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
    Haptics.medium();
    if (!MediaQuery.disableAnimationsOf(context)) {
      _confetti.play();
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(fitSnackBar(content: Text('$label goal reached')));
  }

  Future<void> _quickAddWater() async {
    Haptics.light();
    final entry = await ref.read(waterLogProvider.notifier).addWater(250);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        fitSnackBar(
          persist: false,
          duration: undoSnackBarDuration,
          content: Text('Water logged (250 ml)'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                ref.read(waterLogProvider.notifier).removeEntry(entry.id),
          ),
        ),
      );
  }

  String _greeting(DateTime now) {
    if (now.hour >= 23 || now.hour < 4) return 'Good night';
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

    final stepRatio = (activity.todaySteps / profile.dailyStepGoal).clamp(
      0.0,
      2.0,
    );
    final calRatio = (nutrition.calories / plan.targetCalories).clamp(0.0, 2.0);
    final waterRatio = (waterMl / plan.waterGoalMl).clamp(0.0, 2.0);

    final now = clock.now();
    final burned = ref.watch(todayBurnedCaloriesProvider);
    final streak = HealthCalculators.computeStepStreak(
      snapshots: stepHistory,
      dailyStepGoal: profile.dailyStepGoal,
      today: now,
    );
    final showDailyTip = dailyTip != null && _dismissedTipDate != todayKey;
    final distanceKm = HealthCalculators.calculateStepDistanceKm(
      steps: activity.todaySteps,
      heightCm: profile.heightCm,
      sex: profile.sex,
    );

    final walkGoalKm = HealthCalculators.calculateStepDistanceKm(
      steps: profile.dailyStepGoal,
      heightCm: profile.heightCm,
      sex: profile.sex,
    );

    final latestWeight = weights.isNotEmpty ? weights.last : null;
    final prevWeight = weights.length >= 2 ? weights[weights.length - 2] : null;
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

    final weightUnit = profile.unitSystem == UnitSystem.imperial ? 'lb' : 'kg';
    String weightText(double kg) => profile.unitSystem == UnitSystem.imperial
        ? UnitConverter.kgToLb(kg).toStringAsFixed(1)
        : kg.toStringAsFixed(1);
    final goalKg = profile.goalWeightKg;
    final startKg = weights.isNotEmpty ? weights.first.weightKg : null;
    final weightProgress = latestWeight == null
        ? 0.0
        : startKg == null
        ? 1.0
        : GoalWeight.ringFill(
            startKg: startKg,
            currentKg: latestWeight.weightKg,
            goalKg: goalKg,
          );
    final weightToGo = (latestWeight != null && goalKg != null)
        ? (latestWeight.weightKg - goalKg).abs()
        : null;

    final rings = <Widget>[
      StatRing(
        label: 'Water',
        caption: 'of ${numFmt.format(plan.waterGoalMl)} ml',
        value: numFmt.format(waterMl),
        unit: 'ml',
        progress: waterRatio,
        color: fit.water,
        semanticsLabel:
            'Water ${numFmt.format(waterMl)} of ${numFmt.format(plan.waterGoalMl)} millilitres. Tap to open',
        bottomWidget: TourTarget(
          id: 'today_water',
          child: _QuickAddWater(onPressed: _quickAddWater),
        ),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => const WaterTrackerSheet(),
        ),
      ),
      // Walked distance against the distance the step goal stands for, so
      // the ring fills exactly as far as the steps do (5,000 of 10,000 is
      // half a ring).
      StatRing(
        label: 'Walk',
        caption: 'of ${walkGoalKm.toStringAsFixed(1)} km',
        value: distanceKm.toStringAsFixed(1),
        unit: 'km',
        progress: profile.dailyStepGoal <= 0
            ? 0
            : activity.todaySteps / profile.dailyStepGoal,
        color: fit.steps,
        semanticsLabel:
            'Walked ${distanceKm.toStringAsFixed(1)} of ${walkGoalKm.toStringAsFixed(1)} kilometres, '
            '${numFmt.format(activity.todaySteps)} of ${numFmt.format(profile.dailyStepGoal)} steps',
        bottomText:
            '${activity.activeMinutes} active min${activity.activeMinutesEstimated ? ' · est.' : ''}',
        onTap: () => _showStepsDetailSheet(context, activity, profile, numFmt),
      ),
      StatRing(
        label: 'Weight',
        caption: latestWeight == null
            ? 'No weigh-in'
            : goalKg == null
            ? 'No goal set'
            : 'goal ${weightText(goalKg).replaceAll(RegExp(r'\.0$'), '')} $weightUnit',
        value: latestWeight == null ? '—' : weightText(latestWeight.weightKg),
        unit: latestWeight == null ? '' : weightUnit,
        progress: weightProgress,
        color: fit.accentText,
        semanticsLabel: latestWeight == null
            ? 'Weight, no weigh-in yet. Tap to log'
            : 'Weight ${weightText(latestWeight.weightKg)} $weightUnit. Tap to log',
        bottomText: weightToGo != null
            ? (weightToGo < 0.1
                  ? 'Goal reached'
                  : '${weightText(weightToGo)} $weightUnit to go')
            : weightDelta == null
            ? null
            : '${weightDelta <= 0 ? '▼' : '▲'} ${weightText(weightDelta.abs())} $weightUnit',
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
            // Kai, the assistant, on its own line above the greeting: the
            // robot and what it is saying, so nothing below is covered.
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, 0),
              sliver: SliverToBoxAdapter(
                child: TourTarget(
                  id: 'kai',
                  child: Row(
                    children: [
                      Expanded(child: KaiTicker()),
                      SizedBox(width: Gap.xxs),
                      CoachButton(hello: false),
                    ],
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.xxs,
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
                    // Top right: the burned-calories chip.
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          button: true,
                          label:
                              '${burned.total} calories burned today. Tap for details',
                          child: Tooltip(
                            message: 'Calories burned today',
                            child: Pressable(
                              onTap: () => _showBurnedSheet(
                                context,
                                burned: burned,
                                streak: streak,
                                numFmt: numFmt,
                              ),
                              child: ExcludeSemantics(
                                child: SizedBox(
                                  height: 48,
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: Gap.sm,
                                        vertical: Gap.xs,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(
                                          Gap.xl,
                                        ),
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
                                            numFmt.format(burned.total),
                                            style: text.labelLarge,
                                          ),
                                          const SizedBox(width: 2),
                                          Text('kcal', style: text.labelSmall),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                sliver: SliverToBoxAdapter(
                  child: TourTarget(id: 'today_rings', child: animatedHero),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: Gap.md)),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                sliver: SliverToBoxAdapter(
                  child: TourTarget(
                    id: 'today_calories',
                    child: CalorieIntakeCard(
                      totals: nutrition,
                      plan: plan,
                      onTap: () => ref.read(navTabProvider.notifier).select(1),
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: Gap.sm)),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < rings.length; i++) ...[
                        if (i > 0) const SizedBox(width: Gap.xs),
                        Expanded(child: rings[i]),
                      ],
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: Gap.md)),
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: Gap.lg),
                sliver: SliverToBoxAdapter(
                  child: TourTarget(
                    id: 'today_summary',
                    child: DailySummaryCard(),
                  ),
                ),
              ),
              // Cycle day and tip (or a gentle setup offer); empty otherwise.
              const SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: Gap.lg),
                sliver: SliverToBoxAdapter(child: TodayCycleCard()),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: Gap.sm)),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                sliver: SliverToBoxAdapter(child: contextualCard),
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
                                Icon(
                                  LucideIcons.lightbulb,
                                  color: fit.accentText,
                                  size: 18,
                                ),
                                const SizedBox(width: Gap.xs),
                                Expanded(
                                  child: Text(
                                    'Daily tip',
                                    style: text.titleMedium,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Dismiss today\'s tip',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () async {
                                    await FitStorage.dismissTipForDate(
                                      todayKey,
                                    );
                                    if (mounted) {
                                      setState(
                                        () => _dismissedTipDate = todayKey,
                                      );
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
                                icon: const Icon(
                                  LucideIcons.bookOpen,
                                  size: 16,
                                ),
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
              colors: [colors.primary, fit.steps, fit.water, fit.fat],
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
                child: Icon(
                  LucideIcons.footprints,
                  color: fit.warning,
                  size: 20,
                ),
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
        (todayPlan != null &&
            !todayPlan.isRestDay &&
            todayPlan.effectiveExerciseIds.isNotEmpty)
        ? todayPlan
        : (customRoutines.isNotEmpty ? customRoutines.first : null);
    final allExercises = ref.watch(bundledExercisesProvider).value ?? const [];

    if (todayPlan != null &&
        todayPlan.isRestDay &&
        customRoutines.any((r) => !r.isRestDay)) {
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

  Future<void> _showBurnedSheet(
    BuildContext context, {
    required BurnedCalories burned,
    required int streak,
    required NumberFormat numFmt,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final text = ctx.text;
        final fit = ctx.fit;
        Widget row(
          IconData icon,
          Color color,
          String label,
          String note,
          int kcal,
        ) {
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.14),
              child: Icon(icon, color: color, size: 18),
            ),
            title: Text(label),
            subtitle: Text(note),
            trailing: Text(
              '${numFmt.format(kcal)} kcal',
              style: text.titleMedium,
            ),
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Calories burned today', style: text.headlineMedium),
                const SizedBox(height: Gap.xs),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: numFmt.format(burned.total),
                        style: text.displaySmall?.copyWith(
                          color: fit.accentText,
                        ),
                      ),
                      TextSpan(text: ' kcal', style: text.labelLarge),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.sm),
                row(
                  LucideIcons.footprints,
                  fit.steps,
                  'Walking',
                  'From your steps today',
                  burned.stepsKcal,
                ),
                row(
                  LucideIcons.dumbbell,
                  fit.accentText,
                  'Workouts',
                  burned.workoutKcal > 0
                      ? 'Finished sessions today'
                      : 'Finish a session to add it here',
                  burned.workoutKcal,
                ),
                const Divider(),
                Text(
                  'Estimates from your weight, steps and the sets, reps and time of each workout. '
                  'The streak counts days at 60% of your step goal: $streak.',
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
        );
      },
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

            // Scrolls, so Sync with Health is always reachable above the
            // phone's navigation bar, however long the heart rate part is.
            return SafeArea(
              child: SingleChildScrollView(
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
                    const SizedBox(height: Gap.sm),
                    _StepSourcesRow(activity: liveActivity, numFmt: numFmt),
                    if (sheetRef.watch(watchDataEnabledProvider)) ...[
                      const SizedBox(height: Gap.lg),
                      Text('Sleep and heart rate', style: text.titleMedium),
                      const SizedBox(height: Gap.xs),
                      VitalsPanel(vitals: sheetRef.watch(todayVitalsProvider)),
                    ],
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
                              fitSnackBar(
                                content: Text(
                                  ok ? 'Synced from Health' : 'Health access unavailable on this device',
                                ),
                              ),
                            );
                          }
                        },
                        icon: Icon(
                          LucideIcons.refreshCw,
                          size: 18,
                          color: fit.steps,
                        ),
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

/// Phone (live) and watch step counts side by side. The main number is the
/// phone's live count; the watch's is shown, never added to it.
class _StepSourcesRow extends StatelessWidget {
  const _StepSourcesRow({required this.activity, required this.numFmt});

  final ActivityState activity;
  final NumberFormat numFmt;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final loc = MaterialLocalizations.of(context);
    Widget tile(IconData icon, Color color, String value, String label) =>
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(Gap.sm),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: Radii.inputBorder,
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: text.titleMedium),
                      Text(label, style: text.labelSmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
    final phone = activity.phoneSteps + activity.manualSteps;
    final synced = activity.healthSyncedAt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            tile(
              LucideIcons.smartphone,
              fit.steps,
              numFmt.format(phone),
              activity.pedometerAvailable
                  ? 'This phone, live (since app opened)'
                  : 'This phone',
            ),
            const SizedBox(width: Gap.sm),
            tile(
              LucideIcons.watch,
              colors.primary,
              activity.healthSteps == null
                  ? '—'
                  : numFmt.format(activity.healthSteps),
              activity.healthSteps == null
                  ? 'Watch: not synced'
                  : '${HealthVitalsMath.appName(activity.healthSource ?? '')}'
                        '${synced == null ? '' : ', checked ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(synced))}'}',
            ),
          ],
        ),
        const SizedBox(height: Gap.xxs),
        Text(
          activity.healthSteps == null
              ? 'Counting live with this phone. Turn on Health Connect to '
                    'include your watch.'
              : 'Main count: ${HealthVitalsMath.appName(activity.healthSource ?? '')} '
                    'steps at the last check, plus phone steps since then, so it moves live '
                    'as you walk. Never both totals added. Fit One checks '
                    'Health Connect every 5 minutes while open.',
          style: text.labelSmall,
        ),
      ],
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

/// "+ 250 ml" button under the water ring. The visible pill is small but the
/// touch area is the full 48 dp.
class _QuickAddWater extends StatelessWidget {
  const _QuickAddWater({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    return Tooltip(
      message: 'Quick add 250 ml water',
      child: Semantics(
        button: true,
        label: 'Quick add 250 ml water',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox(
            height: 48,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Gap.sm,
                  vertical: Gap.xxs,
                ),
                decoration: BoxDecoration(
                  color: fit.water.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(Gap.xl),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.plus, size: 14, color: fit.water),
                      const SizedBox(width: Gap.xxs),
                      Text(
                        '250 ml',
                        style: context.text.labelMedium?.copyWith(
                          color: fit.water,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
