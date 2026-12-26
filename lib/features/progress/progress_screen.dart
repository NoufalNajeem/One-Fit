import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/activity_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/providers/vitals_provider.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/chart_axis.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/health_vitals_math.dart';
import '../../core/widgets/vitals_panel.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/workout_analytics.dart';
import '../today/quick_add_sheet.dart';
import 'summary_advice_card.dart';
import 'weekly_check_in_card.dart';
import '../../core/widgets/undo_snack_bar.dart';

enum ProgressRange {
  week('1W', 7),
  month('1M', 30),
  quarter('3M', 90),
  year('1Y', 365);

  const ProgressRange(this.label, this.days);
  final String label;
  final int days;
}

class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key, this.embedded = false});

  /// True when shown as a tab inside Profile (no app bar of its own).
  final bool embedded;

  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  ProgressRange _range = ProgressRange.week;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final numFmt = NumberFormat.decimalPattern();

    final profile = ref.watch(userProfileProvider);
    final plan = ref.watch(nutritionPlanProvider);
    final weights = ref.watch(weightEntriesProvider);
    final stepHistory = ref.watch(stepHistoryProvider);
    final sessions = ref.watch(workoutSessionsProvider);
    final allExercises = ref.watch(bundledExercisesProvider).value ?? const [];

    final cutoffKey = FitStorage.dateKey(
      DateTime.now().subtract(Duration(days: _range.days - 1)),
    );
    final rangeWeights = weights
        .where((w) => w.dateKey.compareTo(cutoffKey) >= 0)
        .toList();
    final rangeSteps = stepHistory
        .where((s) => s.dateKey.compareTo(cutoffKey) >= 0)
        .toList();

    final allFoodLogs = FitStorage.loadAllFoodLogs();
    final dailyCaloriesMap = <String, double>{};
    for (final log in allFoodLogs) {
      final k = FitStorage.dateKey(log.loggedAt);
      if (k.compareTo(cutoffKey) >= 0) {
        dailyCaloriesMap[k] = (dailyCaloriesMap[k] ?? 0) + log.calories;
      }
    }
    final calorieDays = dailyCaloriesMap.keys.toList()..sort();

    // Weekly steps insight (current 7d vs previous 7d)
    final curWeekKeys = {
      for (var i = 0; i < 7; i++)
        FitStorage.dateKey(DateTime.now().subtract(Duration(days: i))),
    };
    final prevWeekKeys = {
      for (var i = 7; i < 14; i++)
        FitStorage.dateKey(DateTime.now().subtract(Duration(days: i))),
    };
    final insight = HealthCalculators.computeWeeklyStepsInsight(
      currentWeekSteps: stepHistory
          .where((s) => curWeekKeys.contains(s.dateKey))
          .map((s) => s.steps)
          .toList(),
      previousWeekSteps: stepHistory
          .where((s) => prevWeekKeys.contains(s.dateKey))
          .map((s) => s.steps)
          .toList(),
    );

    // Active days for 28-day heatmap
    final activeDateKeys = <String>{
      ...stepHistory
          .where((s) => s.steps >= (profile.dailyStepGoal * 0.6).round())
          .map((s) => s.dateKey),
      ...allFoodLogs.map((f) => FitStorage.dateKey(f.loggedAt)),
    };

    // Personal records from completed workout sessions
    final prByExercise = <String, double>{};
    for (final s in sessions.where((s) => !s.isInProgress)) {
      for (final log in s.setLogs.where(
        (l) => l.completed && l.effectiveWeightKg > 0,
      )) {
        final prev = prByExercise[log.exerciseId] ?? 0;
        if (log.effectiveWeightKg > prev) {
          prByExercise[log.exerciseId] = log.effectiveWeightKg;
        }
      }
    }
    final exNameById = {for (final e in allExercises) e.id: e.name};

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: const Text('Progress'),
              actions: const [
                _LogWeightButton(),
                SizedBox(width: Gap.sm),
              ],
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          Gap.lg,
          Gap.sm,
          Gap.lg,
          Gap.huge + Gap.xl,
        ),
        children: [
          if (widget.embedded) ...[
            Row(
              children: [
                Expanded(child: Text('Your progress', style: text.titleLarge)),
                const _LogWeightButton(),
              ],
            ),
            const SizedBox(height: Gap.md),
          ],
          const SummaryAdviceCard(),
          const SizedBox(height: Gap.sm),
          const GoalWeightCard(),
          const SizedBox(height: Gap.sm),
          const WeeklyCheckInCard(),
          const SizedBox(height: Gap.md),
          SegmentedButton<ProgressRange>(
            segments: ProgressRange.values
                .map((r) => ButtonSegment(value: r, label: Text(r.label)))
                .toList(),
            selected: {_range},
            onSelectionChanged: (s) => setState(() => _range = s.first),
          ),
          if (insight != null) ...[
            const SizedBox(height: Gap.md),
            Card(
              child: ListTile(
                contentPadding: Insets.card,
                leading: Icon(LucideIcons.sparkles, color: fit.accentText),
                title: Text(insight, style: text.titleMedium),
              ),
            ),
          ],
          const SizedBox(height: Gap.md),
          _ChartCard(
            title: 'Weight trend',
            subtitle: rangeWeights.isEmpty
                ? 'No weigh-ins yet'
                : 'Latest: ${UnitConverter.formatWeight(rangeWeights.last.weightKg, profile.unitSystem)}',
            child: rangeWeights.isEmpty
                ? _EmptyChartState(
                    icon: LucideIcons.scale,
                    color: fit.accentText,
                    message: 'No weigh-ins recorded in this range.',
                    actionLabel: 'Log weight',
                    onAction: () => showModalBottomSheet<void>(
                      context: context,
                      useSafeArea: true,
                      isScrollControlled: true,
                      showDragHandle: true,
                      builder: (_) => const WeightLogSheet(),
                    ),
                  )
                : SizedBox(
                    height: 200,
                    child: _WeightMovingAvgChart(
                      entries: rangeWeights,
                      units: profile.unitSystem,
                    ),
                  ),
          ),
          const SizedBox(height: Gap.md),
          _ChartCard(
            title: 'Daily steps',
            subtitle: 'Goal: ${numFmt.format(profile.dailyStepGoal)} steps',
            child: rangeSteps.isEmpty
                ? _EmptyChartState(
                    icon: LucideIcons.footprints,
                    color: fit.steps,
                    message: 'No step activity recorded yet.',
                  )
                : SizedBox(
                    height: 190,
                    child: _StepsRangeChart(
                      snapshots: rangeSteps,
                      stepGoal: profile.dailyStepGoal,
                    ),
                  ),
          ),
          const SizedBox(height: Gap.md),
          if (ref.watch(watchDataEnabledProvider)) ...[
            const _VitalsCard(),
            const SizedBox(height: Gap.md),
          ],
          _ChartCard(
            title: 'Calories intake',
            subtitle:
                'Target: ${numFmt.format(plan.targetCalories.round())} kcal',
            child: calorieDays.isEmpty
                ? _EmptyChartState(
                    icon: LucideIcons.flame,
                    color: fit.calories,
                    message: 'No meals logged in this range.',
                  )
                : SizedBox(
                    height: 190,
                    child: _CaloriesRangeChart(
                      dayKeys: calorieDays,
                      caloriesByDay: dailyCaloriesMap,
                      targetCalories: plan.targetCalories,
                    ),
                  ),
          ),
          const SizedBox(height: Gap.md),
          Card(
            child: Padding(
              padding: Insets.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('28-day consistency', style: text.titleMedium),
                  const SizedBox(height: Gap.xs),
                  Text(
                    'Days meeting 60% step target or logging meals.',
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: Gap.sm),
                  Semantics(
                    label: '28-day activity consistency heatmap',
                    value: '${activeDateKeys.length} active days recorded',
                    child: ExcludeSemantics(
                      child: GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                              mainAxisSpacing: Gap.xs,
                              crossAxisSpacing: Gap.xs,
                              childAspectRatio: 1.4,
                            ),
                        itemCount: 28,
                        itemBuilder: (_, idx) {
                          final day = DateTime.now().subtract(
                            Duration(days: 27 - idx),
                          );
                          final key = FitStorage.dateKey(day);
                          final active = activeDateKeys.contains(key);
                          return Container(
                            decoration: BoxDecoration(
                              color: active
                                  ? fit.steps
                                  : colors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(Gap.xxs),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Gap.md),
          _WeeklyWorkoutsSection(sessions: sessions, units: profile.unitSystem),
          const SizedBox(height: Gap.md),
          Card(
            child: Padding(
              padding: Insets.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Workout personal records', style: text.titleMedium),
                  const SizedBox(height: Gap.xs),
                  if (prByExercise.isEmpty)
                    Text(
                      'Complete a weighted workout session to track personal records.',
                      style: text.bodyMedium,
                    )
                  else
                    ...prByExercise.entries.map(
                      (e) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(
                          LucideIcons.trophy,
                          size: 18,
                          color: fit.accentText,
                        ),
                        title: Text(exNameById[e.key] ?? e.key),
                        trailing: Text(
                          UnitConverter.formatWeight(
                            e.value,
                            profile.unitSystem,
                          ),
                          style: text.labelLarge,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sleep and heart rate from a watch or band, only when Health has them.
class _VitalsCard extends ConsumerWidget {
  const _VitalsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final all = ref.watch(healthVitalsProvider);
    final latest = all.isEmpty ? null : all.first;
    final week = all.take(7).toList();
    final sleeps = [
      for (final v in week)
        if (v.sleepMinutes != null) v.sleepMinutes!,
    ];
    final resting = [
      for (final v in week)
        if (v.restingHeartRateBpm != null) v.restingHeartRateBpm!,
    ];
    String? summary;
    if (sleeps.length >= 2 || resting.length >= 2) {
      final parts = <String>[
        if (sleeps.length >= 2)
          'sleep ${HealthVitalsMath.formatSleep((sleeps.reduce((a, b) => a + b) / sleeps.length).round())}',
        if (resting.length >= 2)
          'resting ${(resting.reduce((a, b) => a + b) / resting.length).round()} bpm',
      ];
      summary = 'Average over ${week.length} days: ${parts.join(', ')}';
    }
    final isToday =
        latest != null && latest.dateKey == FitStorage.dateKey(DateTime.now());
    return _ChartCard(
      title: 'Sleep and heart rate',
      subtitle: latest == null
          ? 'From your watch or band, through Health'
          : isToday
          ? 'Today, from Health'
          : 'Last synced ${latest.dateKey}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VitalsPanel(
            vitals: latest,
            onConnect: () async {
              final ok = await ref
                  .read(activityProvider.notifier)
                  .syncWithHealth();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                fitSnackBar(
                  content: Text(
                    ok
                        ? 'Synced from Health'
                        : 'Health is not available on this phone',
                  ),
                ),
              );
            },
          ),
          if (summary != null) ...[
            const SizedBox(height: Gap.sm),
            Text(summary, style: text.bodyMedium),
          ],
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Side by side when they fit; the subtitle wraps below otherwise.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Gap.sm,
              children: [
                Text(title, style: text.titleMedium),
                Text(subtitle, style: text.labelSmall),
              ],
            ),
            const SizedBox(height: Gap.md),
            child,
          ],
        ),
      ),
    );
  }
}

class _EmptyChartState extends StatelessWidget {
  const _EmptyChartState({
    required this.icon,
    required this.color,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final Color color;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.md),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: Gap.sm),
          Text(
            message,
            style: context.text.bodyMedium,
            textAlign: TextAlign.center,
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: Gap.sm),
            FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

class _WeightMovingAvgChart extends StatelessWidget {
  const _WeightMovingAvgChart({required this.entries, required this.units});

  final List<WeightEntry> entries;
  final UnitSystem units;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;

    double displayVal(double kg) =>
        units == UnitSystem.imperial ? UnitConverter.kgToLb(kg) : kg;

    final rawSpots = <FlSpot>[];
    final avgSpots = <FlSpot>[];
    for (var i = 0; i < entries.length; i++) {
      rawSpots.add(FlSpot(i.toDouble(), displayVal(entries[i].weightKg)));
      final windowStart = math.max(0, i - 6);
      final slice = entries.sublist(windowStart, i + 1);
      final avgKg =
          slice.fold<double>(0, (s, e) => s + e.weightKg) / slice.length;
      avgSpots.add(FlSpot(i.toDouble(), displayVal(avgKg)));
    }

    final vals = rawSpots.map((s) => s.y).toList();
    final minY = vals.reduce(math.min) - 2;
    final maxY = vals.reduce(math.max) + 2;

    return Semantics(
      label: 'Weight trend chart',
      value:
          '${entries.length} weigh-ins from ${UnitConverter.formatWeight(entries.first.weightKg, units)} to ${UnitConverter.formatWeight(entries.last.weightKg, units)}',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: LineChart(
            LineChartData(
              minY: minY,
              maxY: maxY,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: colors.outlineVariant,
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => colors.surfaceContainerHigh,
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (v, _) =>
                        Text(v.toStringAsFixed(0), style: text.labelSmall),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: math.max(1, (entries.length / 4).ceilToDouble()),
                    getTitlesWidget: (v, _) {
                      final idx = v.toInt();
                      if (idx < 0 || idx >= entries.length) {
                        return const SizedBox.shrink();
                      }
                      final dt = DateTime.tryParse(entries[idx].dateKey);
                      return Padding(
                        padding: const EdgeInsets.only(top: Gap.xxs),
                        child: Text(
                          dt != null ? DateFormat.Md().format(dt) : '',
                          style: text.labelSmall,
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: rawSpots,
                  isCurved: false,
                  color: fit.accentText.withValues(alpha: 0.35),
                  barWidth: 1.5,
                  dotData: const FlDotData(show: true),
                ),
                LineChartBarData(
                  spots: avgSpots,
                  isCurved: true,
                  color: fit.accentText,
                  barWidth: 3,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        fit.accentText.withValues(alpha: 0.30),
                        fit.accentText.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            duration: motionDuration(context, Motion.medium),
            curve: Motion.emphasized,
          ),
        ),
      ),
    );
  }
}

class _WeeklyWorkoutsSection extends StatelessWidget {
  const _WeeklyWorkoutsSection({required this.sessions, required this.units});

  final List<WorkoutSession> sessions;
  final UnitSystem units;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final stats = WorkoutAnalytics.computeWeeklyWorkoutStats(
      sessions: sessions,
      today: DateTime.now(),
      weeks: 6,
    );
    final hasAny = stats.any((s) => s.workoutCount > 0);
    final maxCount = stats.fold<int>(1, (m, s) => math.max(m, s.workoutCount));
    final maxVol = stats.fold<double>(
      1,
      (m, s) => math.max(
        m,
        units == UnitSystem.imperial
            ? UnitConverter.kgToLb(s.totalVolumeKg)
            : s.totalVolumeKg,
      ),
    );

    return Column(
      children: [
        _ChartCard(
          title: 'Weekly workouts',
          subtitle: 'Last 6 weeks',
          child: !hasAny
              ? _EmptyChartState(
                  icon: LucideIcons.dumbbell,
                  color: fit.steps,
                  message:
                      'Finish a workout session to chart weekly frequency.',
                )
              : SizedBox(
                  height: 150,
                  child: RepaintBoundary(
                    child: Semantics(
                      label: 'Weekly workout count chart',
                      value:
                          '${stats.fold<int>(0, (s, w) => s + w.workoutCount)} workouts across 6 weeks',
                      child: ExcludeSemantics(
                        child: BarChart(
                          BarChartData(
                            maxY: maxCount.toDouble() + 1,
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              getDrawingHorizontalLine: (_) => FlLine(
                                color: colors.outlineVariant.withValues(
                                  alpha: 0.4,
                                ),
                                strokeWidth: 1,
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              leftTitles: const AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 28,
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (val, _) {
                                    final idx = val.toInt();
                                    if (idx < 0 || idx >= stats.length) {
                                      return const SizedBox.shrink();
                                    }
                                    return Text(
                                      stats[idx].label,
                                      style: text.labelSmall,
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: [
                              for (var i = 0; i < stats.length; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: stats[i].workoutCount.toDouble(),
                                      width: 18,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(6),
                                      ),
                                      color: fit.steps,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          duration: motionDuration(context, Motion.medium),
                          curve: Motion.emphasized,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: Gap.md),
        _ChartCard(
          title: 'Weekly training volume',
          subtitle: units == UnitSystem.imperial ? 'lb lifted' : 'kg lifted',
          child: !hasAny
              ? _EmptyChartState(
                  icon: LucideIcons.trendingUp,
                  color: fit.accentText,
                  message: 'Log weighted sets to track weekly volume.',
                )
              : SizedBox(
                  height: 150,
                  child: RepaintBoundary(
                    child: Semantics(
                      label: 'Weekly training volume chart',
                      value: '${stats.last.totalVolumeKg.round()} kg this week',
                      child: ExcludeSemantics(
                        child: BarChart(
                          BarChartData(
                            maxY: niceAxisMax(maxVol),
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              horizontalInterval: niceAxisStep(
                                niceAxisMax(maxVol),
                              ),
                              getDrawingHorizontalLine: (_) => FlLine(
                                color: colors.outlineVariant.withValues(
                                  alpha: 0.4,
                                ),
                                strokeWidth: 1,
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 42,
                                  interval: niceAxisStep(niceAxisMax(maxVol)),
                                  getTitlesWidget: (v, _) => Text(
                                    v >= 1000
                                        ? '${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}k'
                                        : '${v.round()}',
                                    style: text.labelSmall,
                                  ),
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (val, _) {
                                    final idx = val.toInt();
                                    if (idx < 0 || idx >= stats.length) {
                                      return const SizedBox.shrink();
                                    }
                                    return Text(
                                      stats[idx].label,
                                      style: text.labelSmall,
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: [
                              for (var i = 0; i < stats.length; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: units == UnitSystem.imperial
                                          ? UnitConverter.kgToLb(
                                              stats[i].totalVolumeKg,
                                            )
                                          : stats[i].totalVolumeKg,
                                      width: 18,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(6),
                                      ),
                                      color: colors.primary,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          duration: motionDuration(context, Motion.medium),
                          curve: Motion.emphasized,
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _StepsRangeChart extends StatelessWidget {
  const _StepsRangeChart({required this.snapshots, required this.stepGoal});

  final List<StepSnapshot> snapshots;
  final int stepGoal;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final maxSteps =
        snapshots
            .map((s) => s.steps.toDouble())
            .fold<double>(stepGoal.toDouble(), math.max) *
        1.15;

    return Semantics(
      label: 'Daily steps chart',
      value: '${snapshots.length} days shown',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: BarChart(
            BarChartData(
              maxY: maxSteps,
              borderData: FlBorderData(show: false),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: stepGoal.toDouble(),
                    color: fit.steps,
                    strokeWidth: 1.5,
                    dashArray: [6, 4],
                  ),
                ],
              ),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: colors.outlineVariant,
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (v, _) => Text(
                      '${(v / 1000).toStringAsFixed(0)}k',
                      style: text.labelSmall,
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= snapshots.length) {
                        return const SizedBox.shrink();
                      }
                      final dt = DateTime.tryParse(snapshots[i].dateKey);
                      return Padding(
                        padding: const EdgeInsets.only(top: Gap.xxs),
                        child: Text(
                          dt != null ? DateFormat.E().format(dt) : '',
                          style: text.labelSmall,
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < snapshots.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: snapshots[i].steps.toDouble(),
                        width: 16,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                        color: fit.steps,
                      ),
                    ],
                  ),
              ],
            ),
            duration: motionDuration(context, Motion.medium),
            curve: Motion.emphasized,
          ),
        ),
      ),
    );
  }
}

class _CaloriesRangeChart extends StatelessWidget {
  const _CaloriesRangeChart({
    required this.dayKeys,
    required this.caloriesByDay,
    required this.targetCalories,
  });

  final List<String> dayKeys;
  final Map<String, double> caloriesByDay;
  final double targetCalories;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final maxY =
        caloriesByDay.values.fold<double>(targetCalories, math.max) * 1.15;

    return Semantics(
      label: 'Daily calories chart',
      value: '${dayKeys.length} days logged',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: BarChart(
            BarChartData(
              maxY: maxY,
              borderData: FlBorderData(show: false),
              extraLinesData: ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: targetCalories,
                    color: fit.calories,
                    strokeWidth: 1.5,
                    dashArray: [6, 4],
                  ),
                ],
              ),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: colors.outlineVariant,
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 42,
                    getTitlesWidget: (v, _) =>
                        Text('${v.round()}', style: text.labelSmall),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= dayKeys.length) {
                        return const SizedBox.shrink();
                      }
                      final dt = DateTime.tryParse(dayKeys[i]);
                      return Padding(
                        padding: const EdgeInsets.only(top: Gap.xxs),
                        child: Text(
                          dt != null ? DateFormat.E().format(dt) : '',
                          style: text.labelSmall,
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < dayKeys.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: caloriesByDay[dayKeys[i]] ?? 0,
                        width: 16,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                        color: (caloriesByDay[dayKeys[i]] ?? 0) > targetCalories
                            ? fit.warning
                            : fit.calories,
                      ),
                    ],
                  ),
              ],
            ),
            duration: motionDuration(context, Motion.medium),
            curve: Motion.emphasized,
          ),
        ),
      ),
    );
  }
}

class _LogWeightButton extends StatelessWidget {
  const _LogWeightButton();

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonalIcon(
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const WeightLogSheet(),
      ),
      icon: const Icon(LucideIcons.scale, size: 18),
      label: const Text('Log weight'),
    );
  }
}
