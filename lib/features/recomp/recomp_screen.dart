import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/recomp_calculator.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/workout_analytics.dart';
import 'body_measurement_sheet.dart';
import 'progress_photos_screen.dart';
import '../../core/services/notification_service.dart';

/// Body recomposition tab: lose fat while keeping or building muscle.
/// Combines a starting-point assessment (South Asian cut-offs), targets that
/// feed the main calorie plan, training advice and a weekly check-in that
/// reads scale weight, waist and lifting strength together.
class RecompScreen extends ConsumerWidget {
  const RecompScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final profile = ref.watch(userProfileProvider);
    final measurements = ref.watch(bodyMeasurementsProvider);
    final latest = RecompCalculator.latestMerged(measurements);
    final assessment =
        RecompCalculator.assess(profile: profile, measurement: latest);
    final under18 = profile.age < 18;

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, 120),
      children: [
        Text('Recomp', style: text.headlineMedium),
        const SizedBox(height: Gap.xxs),
        Text(
          'Lose fat and build or keep muscle at the same time.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: Gap.md),
        if (under18) ...[
          const _InfoCard(
            icon: LucideIcons.heartPulse,
            title: 'Fat-loss and bulking plans are for 18 and over',
            body: 'While you are still growing, eat enough, train with good '
                'form and build strength. Your calorie target stays at '
                'maintenance.',
          ),
          const SizedBox(height: Gap.md),
        ],
        _AssessmentCard(assessment: assessment, profile: profile),
        const SizedBox(height: Gap.md),
        _GoalSelector(
          profile: profile,
          assessment: assessment,
          enabled: !under18,
        ),
        if (profile.bodyGoal != null) ...[
          const SizedBox(height: Gap.md),
          _TargetsCard(goal: profile.bodyGoal!),
          const SizedBox(height: Gap.md),
          _TrainingCard(goal: profile.bodyGoal!),
          const SizedBox(height: Gap.md),
          _CheckInCard(goal: profile.bodyGoal!),
        ],
        const SizedBox(height: Gap.md),
        _MeasurementsCard(measurements: measurements, profile: profile),
        const SizedBox(height: Gap.md),
        const _PhotosCard(),
        const SizedBox(height: Gap.md),
        const _KeralaEatingCard(),
        const SizedBox(height: Gap.md),
        const _InfoCard(
          icon: LucideIcons.heartPulse,
          title: 'General guidance, not medical advice',
          body: 'Body-fat numbers from a tape are estimates (about 3-4 points '
              'either way) and are best used to watch your trend. If you have '
              'diabetes, high blood pressure or a heart condition, check your '
              'diet and exercise plan with your doctor first.',
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Starting point
// -----------------------------------------------------------------------------

class _AssessmentCard extends StatelessWidget {
  const _AssessmentCard({required this.assessment, required this.profile});

  final BodyAssessment assessment;
  final UserProfile profile;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final a = assessment;
    final fmt = NumberFormat('0.0');

    final stats = <(String, String)>[
      ('BMI', fmt.format(a.bmi)),
      if (a.waistCm != null) ('Waist', '${fmt.format(a.waistCm)} cm'),
      if (a.waistToHeight != null)
        ('Waist to height', a.waistToHeight!.toStringAsFixed(2)),
      if (a.bodyFatPct != null)
        (
          a.bodyFatIsEstimate ? 'Body fat (est.)' : 'Body fat',
          '${fmt.format(a.bodyFatPct)}%',
        ),
      if (a.leanMassKg != null)
        (
          'Lean mass',
          UnitConverter.formatWeight(a.leanMassKg!, profile.unitSystem),
        ),
      if (a.fatMassKg != null)
        (
          'Fat mass',
          UnitConverter.formatWeight(a.fatMassKg!, profile.unitSystem),
        ),
    ];

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.scale, color: fit.accentText, size: 20),
                const SizedBox(width: Gap.xs),
                Text('Your starting point', style: text.titleMedium),
              ],
            ),
            const SizedBox(height: Gap.sm),
            Text(a.headline, style: text.titleLarge),
            const SizedBox(height: Gap.xs),
            Text(a.explanation, style: text.bodyMedium),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                for (final s in stats) _StatChip(label: s.$1, value: s.$2),
              ],
            ),
            const SizedBox(height: Gap.md),
            Consumer(
              builder: (context, ref, _) {
                final hasWaist = a.waistCm != null;
                return FilledButton.tonalIcon(
                  onPressed: () => showBodyMeasurementSheet(context),
                  icon: Icon(
                    hasWaist ? LucideIcons.pencil : LucideIcons.plus,
                    size: 18,
                  ),
                  label: Text(
                    hasWaist ? 'Update measurements' : 'Add measurements',
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: Gap.xs),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: Radii.inputBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: text.labelSmall),
          Text(value, style: text.titleMedium),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Goal selector
// -----------------------------------------------------------------------------

class _GoalSelector extends ConsumerWidget {
  const _GoalSelector({
    required this.profile,
    required this.assessment,
    required this.enabled,
  });

  final UserProfile profile;
  final BodyAssessment assessment;
  final bool enabled;

  Future<void> _choose(BuildContext context, WidgetRef ref, BodyGoal goal) async {
    final updated = RecompCalculator.applyGoalToProfile(profile, goal);
    await ref.read(userProfileProvider.notifier).updateProfile(updated);
    if (!context.mounted) return;
    final plan = ref.read(nutritionPlanProvider);
    final fmt = NumberFormat.decimalPattern();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Plan updated: ${fmt.format(plan.targetCalories.round())} kcal, '
            '${plan.proteinGrams.round()} g protein a day',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Choose your goal', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        for (final goal in BodyGoal.values) ...[
          _GoalTile(
            goal: goal,
            selected: profile.bodyGoal == goal,
            suggested: assessment.shape != null &&
                assessment.recommendedGoal == goal,
            enabled: enabled,
            onTap: () => _choose(context, ref, goal),
          ),
          const SizedBox(height: Gap.xs),
        ],
        Text(
          'Choosing a goal sets your calorie and protein targets everywhere in the app.',
          style: text.labelSmall,
        ),
      ],
    );
  }
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({
    required this.goal,
    required this.selected,
    required this.suggested,
    required this.enabled,
    required this.onTap,
  });

  final BodyGoal goal;
  final bool selected;
  final bool suggested;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: '${goal.label}. ${goal.subtitle}'
          '${suggested ? '. Suggested for you' : ''}',
      child: ExcludeSemantics(
        child: Card(
          shape: RoundedRectangleBorder(
            borderRadius: Radii.cardBorder,
            side: BorderSide(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: Insets.card,
              child: Row(
                children: [
                  Icon(
                    selected ? LucideIcons.circleCheck : LucideIcons.circle,
                    color: selected ? colors.primary : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(goal.label, style: text.titleMedium),
                        const SizedBox(height: Gap.xxs),
                        Text(goal.subtitle, style: text.bodyMedium),
                        if (suggested) ...[
                          const SizedBox(height: Gap.xs),
                          Text(
                            'Suggested for you',
                            style: text.labelLarge
                                ?.copyWith(color: fit.accentText),
                          ),
                        ],
                      ],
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

// -----------------------------------------------------------------------------
// Targets
// -----------------------------------------------------------------------------

class _TargetsCard extends ConsumerWidget {
  const _TargetsCard({required this.goal});

  final BodyGoal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final plan = ref.watch(nutritionPlanProvider);
    final advice = RecompCalculator.trainingAdvice(goal);
    final fmt = NumberFormat.decimalPattern();
    final protein = plan.proteinPlan;

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.flame, color: fit.calories, size: 20),
                const SizedBox(width: Gap.xs),
                Text('Your daily targets', style: text.titleMedium),
              ],
            ),
            const SizedBox(height: Gap.sm),
            Row(
              children: [
                Expanded(
                  child: _BigNumber(
                    value: fmt.format(plan.targetCalories.round()),
                    unit: 'kcal',
                    label: switch (goal) {
                      BodyGoal.cut => 'Calories (deficit)',
                      BodyGoal.recomp => 'Calories (maintenance)',
                      BodyGoal.leanBulk => 'Calories (small surplus)',
                    },
                  ),
                ),
                Expanded(
                  child: _BigNumber(
                    value: '${plan.proteinGrams.round()}',
                    unit: 'g',
                    label:
                        'Protein (${protein.minGrams.round()}-${protein.maxGrams.round()} g)',
                    color: fit.protein,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            Text(
              'Carbs ${plan.carbsGrams.round()} g  |  Fat ${plan.fatGrams.round()} g  |  '
              '${fmt.format(advice.stepsPerDay)} steps a day',
              style: text.bodyMedium,
            ),
            const SizedBox(height: Gap.xs),
            Text(advice.expectedRate, style: text.bodyMedium),
            if (plan.deficitCapped) ...[
              const SizedBox(height: Gap.xs),
              Text(
                'Your deficit is capped at a safe level.',
                style: text.labelLarge?.copyWith(color: fit.warning),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BigNumber extends StatelessWidget {
  const _BigNumber({
    required this.value,
    required this.unit,
    required this.label,
    this.color,
  });

  final String value;
  final String unit;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Semantics(
      label: '$label: $value $unit',
      child: ExcludeSemantics(
        child: Column(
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
                    child: Text(
                      value,
                      style: text.displaySmall?.copyWith(color: color),
                    ),
                  ),
                ),
                const SizedBox(width: Gap.xxs),
                Text(unit, style: text.labelSmall),
              ],
            ),
            Text(label, style: text.labelSmall),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Training
// -----------------------------------------------------------------------------

class _TrainingCard extends ConsumerWidget {
  const _TrainingCard({required this.goal});

  final BodyGoal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final fit = context.fit;
    final advice = RecompCalculator.trainingAdvice(goal);

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.dumbbell, color: fit.steps, size: 20),
                const SizedBox(width: Gap.xs),
                Text('Your training plan', style: text.titleMedium),
              ],
            ),
            const SizedBox(height: Gap.sm),
            _Line(label: 'Lift', value: '${advice.sessionsPerWeek} days a week: ${advice.splitName}'),
            _Line(label: 'Volume', value: '${advice.setsPerMuscleWeek} per muscle each week'),
            _Line(label: 'Reps', value: advice.repRange),
            const SizedBox(height: Gap.sm),
            for (final tip in advice.tips)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6, right: Gap.xs),
                      child: Icon(LucideIcons.check, size: 14, color: fit.steps),
                    ),
                    Expanded(child: Text(tip, style: text.bodyMedium)),
                  ],
                ),
              ),
            const SizedBox(height: Gap.xs),
            FilledButton.tonalIcon(
              onPressed: () async {
                final template = WorkoutAnalytics.starterSplitTemplates()
                    .firstWhere((t) => t.id == advice.splitId);
                await ref
                    .read(routinesProvider.notifier)
                    .applySplitTemplate(template);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..clearSnackBars()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(
                        '${template.name} added to your weekly plan',
                      ),
                    ),
                  );
              },
              icon: const Icon(LucideIcons.calendar, size: 18),
              label: const Text('Add to my weekly plan'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: Text(label, style: text.labelLarge)),
          Expanded(child: Text(value, style: text.bodyMedium)),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Weekly check-in
// -----------------------------------------------------------------------------

class _CheckInCard extends ConsumerWidget {
  const _CheckInCard({required this.goal});

  final BodyGoal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final profile = ref.watch(userProfileProvider);
    final result = RecompCalculator.evaluateCheckIn(
      goal: goal,
      weights: ref.watch(weightEntriesProvider),
      measurements: ref.watch(bodyMeasurementsProvider),
      sessions: ref.watch(workoutSessionsProvider),
      now: DateTime.now(),
      currentWeightKg: profile.weightKg,
    );

    final (IconData icon, Color color) = switch (result.verdict) {
      CheckInVerdict.onTrack ||
      CheckInVerdict.recompWorking =>
        (LucideIcons.circleCheck, fit.success),
      CheckInVerdict.tooFast => (LucideIcons.trendingDown, fit.warning),
      CheckInVerdict.stalled => (LucideIcons.clock, fit.warning),
      CheckInVerdict.wrongDirection => (LucideIcons.refreshCw, colors.error),
      CheckInVerdict.needMoreData => (LucideIcons.clock, colors.onSurfaceVariant),
    };

    final rows = <(String, String)>[
      if (result.weightChangePctPerWeek != null)
        (
          'Weight',
          '${_signed(result.weightChangePctPerWeek!, 2)}% a week',
        ),
      if (result.waistChangeCm != null)
        ('Waist', '${_signed(result.waistChangeCm!, 1)} cm in 4 weeks'),
      if (result.strengthChangePct != null)
        ('Strength', '${_signed(result.strengthChangePct!, 1)}% in 4 weeks'),
    ];

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: Text(
                    'Check-in: ${result.verdict.label}',
                    style: text.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            Text(result.message, style: text.bodyMedium),
            if (rows.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              for (final r in rows) _Line(label: r.$1, value: r.$2),
            ],
            if (result.calorieAdjustment != 0) ...[
              const SizedBox(height: Gap.xs),
              Text(
                result.calorieAdjustment > 0
                    ? 'Suggestion: eat about ${result.calorieAdjustment} kcal more a day.'
                    : 'Suggestion: eat about ${-result.calorieAdjustment} kcal less a day.',
                style: text.labelLarge?.copyWith(color: fit.accentText),
              ),
            ],
            const SizedBox(height: Gap.xs),
            Text(
              'Based on the last 4 weeks of weigh-ins, waist and lifting.',
              style: text.labelSmall,
            ),
          ],
        ),
      ),
    );
  }

  static String _signed(double v, int digits) {
    final s = v.toStringAsFixed(digits);
    return v > 0 ? '+$s' : s;
  }
}

// -----------------------------------------------------------------------------
// Measurements chart
// -----------------------------------------------------------------------------

class _MeasurementsCard extends ConsumerWidget {
  const _MeasurementsCard({required this.measurements, required this.profile});

  final List<BodyMeasurement> measurements;
  final UserProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;

    final points = measurements.where((m) => m.waistCm != null).toList();
    final recent =
        points.length > 12 ? points.sublist(points.length - 12) : points;

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.chartLine, color: fit.accentText, size: 20),
                const SizedBox(width: Gap.xs),
                Expanded(child: Text('Waist trend', style: text.titleMedium)),
                TextButton(
                  onPressed: () => showBodyMeasurementSheet(context),
                  child: const Text('Log'),
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            if (recent.length < 2)
              Text(
                recent.isEmpty
                    ? 'No measurements yet. Log your waist once a week to see '
                        'your trend. The waist shrinking while your lifts go '
                        'up is the best sign of recomposition.'
                    : 'Log your waist again next week to start the trend.',
                style: text.bodyMedium,
              )
            else ...[
              SizedBox(
                height: 160,
                child: Semantics(
                  label:
                      'Waist from ${recent.first.waistCm!.toStringAsFixed(1)} '
                      'to ${recent.last.waistCm!.toStringAsFixed(1)} centimetres',
                  child: ExcludeSemantics(
                    child: RepaintBoundary(
                      child: _WaistChart(entries: recent),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Gap.xs),
              Text(
                'Waist-to-height under 0.5 is the healthy target.',
                style: text.labelSmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: Gap.xs),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Weekly check-in reminder'),
              subtitle: const Text('Sunday at 9:00, to log weight and waist'),
              value: profile.measurementReminderEnabled,
              onChanged: (v) async {
                if (v) {
                  await NotificationService.instance.requestPermissions();
                }
                await ref.read(userProfileProvider.notifier).updateProfile(
                      profile.copyWith(measurementReminderEnabled: v),
                    );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotosCard extends ConsumerWidget {
  const _PhotosCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final photos = ref.watch(progressPhotosProvider);
    final store = ref.watch(photoStoreReadyProvider).value;

    ProgressPhoto? latest(PhotoAngle a) {
      for (final p in photos.reversed) {
        if (p.angle == a) return p;
      }
      return null;
    }

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.sparkles, color: fit.accentText, size: 20),
                const SizedBox(width: Gap.xs),
                Expanded(child: Text('Progress photos', style: text.titleMedium)),
                Text(
                  photos.isEmpty ? '' : '${photos.length} saved',
                  style: text.labelSmall,
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            Text(
              photos.isEmpty
                  ? 'Recomposition shows in the mirror before the scale. Take '
                      'front, side and back photos every 2 to 4 weeks. They '
                      'stay on this phone.'
                  : 'Latest photo from each angle.',
              style: text.bodyMedium,
            ),
            if (photos.isNotEmpty && store != null) ...[
              const SizedBox(height: Gap.sm),
              Row(
                children: [
                  for (final a in PhotoAngle.values) ...[
                    Expanded(
                      child: AspectRatio(
                        aspectRatio: 0.72,
                        child: ClipRRect(
                          borderRadius: Radii.inputBorder,
                          child: () {
                            final p = latest(a);
                            if (p == null) {
                              return Container(
                                color: colors.surfaceContainerHigh,
                                alignment: Alignment.center,
                                child: Text(a.label, style: text.labelSmall),
                              );
                            }
                            return Image.file(
                              store.fileSync(p.fileName),
                              fit: BoxFit.cover,
                              cacheWidth: 300,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) => Container(
                                color: colors.surfaceContainerHigh,
                              ),
                            );
                          }(),
                        ),
                      ),
                    ),
                    if (a != PhotoAngle.values.last)
                      const SizedBox(width: Gap.xs),
                  ],
                ],
              ),
            ],
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => showAddPhotoSheet(context),
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: const Text('Add photo'),
                ),
                if (photos.isNotEmpty)
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ProgressPhotosScreen(),
                      ),
                    ),
                    child: const Text('View and compare'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WaistChart extends StatelessWidget {
  const _WaistChart({required this.entries});

  final List<BodyMeasurement> entries;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fit = context.fit;
    final text = context.text;

    final values = entries.map((e) => e.waistCm!).toList();
    final minY = (values.reduce(math.min) - 2).floorToDouble();
    final maxY = (values.reduce(math.max) + 2).ceilToDouble();

    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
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
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              getTitlesWidget: (v, _) =>
                  Text(v.toStringAsFixed(0), style: text.labelSmall),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: math.max(1, (entries.length / 4).ceilToDouble()),
              getTitlesWidget: (v, _) {
                final i = v.toInt();
                if (i < 0 || i >= entries.length) return const SizedBox.shrink();
                final dt = DateTime.tryParse(entries[i].dateKey);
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
            spots: [
              for (var i = 0; i < entries.length; i++)
                FlSpot(i.toDouble(), entries[i].waistCm!),
            ],
            isCurved: true,
            barWidth: 3,
            color: fit.accentText,
            dotData: const FlDotData(show: true),
            belowBarData: BarAreaData(
              show: true,
              color: fit.accentText.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Kerala eating guide + info
// -----------------------------------------------------------------------------

class _KeralaEatingCard extends StatelessWidget {
  const _KeralaEatingCard();

  static const _points = [
    'Keep rice, but measure it: about 1 to 1.5 cups cooked, with thoran or avial and a protein first.',
    'Anchor each meal with protein: egg, fish curry, chicken, curd, kadala, cherupayar, soya.',
    'Coconut oil is the hidden calorie. Measure it by the spoon and prefer curries and steamed items to fried ones.',
    'Swap sweet chaya and bakery snacks for moru, black tea or a boiled egg.',
    'Choose puttu or idli with kadala or sambar over parotta. Save parotta and beef fry for the weekend.',
  ];

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.utensils, color: fit.protein, size: 20),
                const SizedBox(width: Gap.xs),
                Expanded(
                  child: Text('Eating for recomp, Kerala style',
                      style: text.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            for (final p in _points)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6, right: Gap.xs),
                      child: Icon(LucideIcons.check, size: 14, color: fit.steps),
                    ),
                    Expanded(child: Text(p, style: text.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Card(
      color: colors.surfaceContainerHigh,
      child: Padding(
        padding: Insets.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: colors.onSurfaceVariant),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium),
                  const SizedBox(height: Gap.xxs),
                  Text(body, style: text.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
