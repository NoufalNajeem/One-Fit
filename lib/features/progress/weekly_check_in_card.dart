import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/goal_weight.dart';
import '../../core/utils/recomp_calculator.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/widgets/value_adjuster.dart';
import '../../core/utils/haptics.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// The goal a profile is working toward, for check-in purposes.
BodyGoal checkInGoalFor(UserProfile profile) =>
    profile.bodyGoal ??
    switch (profile.goalType) {
      GoalType.lose || GoalType.fatLoss => BodyGoal.cut,
      GoalType.gain || GoalType.weightGain => BodyGoal.leanBulk,
      GoalType.maintain => BodyGoal.recomp,
    };

/// Goal weight progress, with a one-tap way to switch to maintenance once the
/// goal is reached.
class GoalWeightCard extends ConsumerWidget {
  const GoalWeightCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider);
    final goalKg = profile.goalWeightKg;
    if (profile.goalType == GoalType.maintain || goalKg == null) {
      return const SizedBox.shrink();
    }
    final text = context.text;
    final fit = context.fit;
    final units = profile.unitSystem;
    final entries = ref.watch(weightEntriesProvider);
    final startKg = entries.isEmpty ? profile.weightKg : entries.first.weightKg;
    final nowKg = profile.weightKg;
    final reached = GoalWeight.reached(
      goal: profile.goalType,
      currentKg: nowKg,
      goalKg: goalKg,
    );
    final progress = GoalWeight.progress(
      startKg: startKg,
      currentKg: nowKg,
      goalKg: goalKg,
    );
    final toGo = (nowKg - goalKg).abs();
    final weeks = GoalWeight.weeksToGoal(
      goal: profile.goalType,
      currentKg: nowKg,
      goalKg: goalKg,
      pace: profile.goalPace,
    );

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
                Expanded(child: Text('Goal weight', style: text.titleMedium)),
                TextButton(
                  onPressed: () => showGoalWeightSheet(context),
                  child: const Text('Change'),
                ),
              ],
            ),
            Text(
              reached
                  ? 'You reached ${UnitConverter.formatWeight(goalKg, units)}.'
                  : '${UnitConverter.formatWeight(nowKg, units)} now, goal '
                        '${UnitConverter.formatWeight(goalKg, units)}',
              style: text.titleLarge,
            ),
            const SizedBox(height: Gap.xs),
            ClipRRect(
              borderRadius: BorderRadius.circular(Gap.xxs),
              child: LinearProgressIndicator(
                value: reached ? 1 : progress,
                minHeight: 8,
                backgroundColor: fit.ringTrack,
                valueColor: AlwaysStoppedAnimation<Color>(
                  reached ? fit.success : fit.steps,
                ),
              ),
            ),
            const SizedBox(height: Gap.xs),
            if (reached) ...[
              Text(
                'Switch to maintenance to hold this weight. Your calories and '
                'protein will be reset for it.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: Gap.sm),
              FilledButton(
                onPressed: () async {
                  await ref
                      .read(userProfileProvider.notifier)
                      .updateProfile(
                        profile.copyWith(
                          goalType: GoalType.maintain,
                          clearGoalWeight: true,
                          clearBodyGoal: true,
                          calorieAdjustmentKcal: 0,
                        ),
                      );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context)
                    ..clearSnackBars()
                    ..showSnackBar(
                      fitSnackBar(
                        content: Text('Now on maintenance. Nice work.'),
                      ),
                    );
                },
                child: const Text('Maintain this weight'),
              ),
            ] else
              Text(
                '${UnitConverter.formatWeight(toGo, units)} to go'
                '${weeks != null ? ', about $weeks weeks at your pace' : ''}.',
                style: text.bodyMedium,
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showGoalWeightSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _GoalWeightSheet(),
  );
}

class _GoalWeightSheet extends ConsumerStatefulWidget {
  const _GoalWeightSheet();

  @override
  ConsumerState<_GoalWeightSheet> createState() => _GoalWeightSheetState();
}

class _GoalWeightSheetState extends ConsumerState<_GoalWeightSheet> {
  late double _goalKg;

  @override
  void initState() {
    super.initState();
    final p = ref.read(userProfileProvider);
    _goalKg =
        p.goalWeightKg ??
        GoalWeight.suggest(
          goal: p.goalType,
          weightKg: p.weightKg,
          heightCm: p.heightCm,
        ) ??
        p.weightKg;
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    final text = context.text;
    final colors = context.colors;
    final units = profile.unitSystem;
    final check = GoalWeight.check(
      goal: profile.goalType,
      currentKg: profile.weightKg,
      goalKg: _goalKg,
      heightCm: profile.heightCm,
    );
    final lose = profile.goalType.losing;
    final min = lose
        ? (GoalWeight.minHealthyKg(profile.heightCm) - 5).clamp(30.0, 300.0)
        : profile.weightKg + 0.5;
    final max = lose ? profile.weightKg - 0.5 : 300.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        Gap.lg,
        0,
        Gap.lg,
        MediaQuery.viewInsetsOf(context).bottom + Gap.lg,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Goal weight', style: text.headlineMedium),
            const SizedBox(height: Gap.sm),
            ValueAdjuster(
              label: 'Goal weight',
              value: _goalKg.clamp(min, max < min ? min : max).toDouble(),
              min: min,
              max: max < min ? min : max,
              step: units == UnitSystem.metric ? 0.5 : UnitConverter.lbToKg(1),
              valueText: UnitConverter.formatWeight(_goalKg, units),
              inputText: units == UnitSystem.metric
                  ? _goalKg.toStringAsFixed(1)
                  : UnitConverter.kgToLb(_goalKg).toStringAsFixed(1),
              inputSuffix: units == UnitSystem.metric ? 'kg' : 'lb',
              parseInput: (t) {
                final n = double.tryParse(t.trim().replaceAll(',', '.'));
                if (n == null) return null;
                return units == UnitSystem.metric ? n : UnitConverter.lbToKg(n);
              },
              onChanged: (v) => setState(() => _goalKg = v),
            ),
            if (check.error != null)
              Text(
                check.error!,
                style: text.bodyMedium?.copyWith(color: colors.error),
              )
            else if (check.warning != null)
              Text(
                check.warning!,
                style: text.bodyMedium?.copyWith(color: context.fit.warning),
              ),
            const SizedBox(height: Gap.md),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: check.isValid
                    ? () async {
                        await ref
                            .read(userProfileProvider.notifier)
                            .updateProfile(
                              profile.copyWith(goalWeightKg: _goalKg),
                            );
                        if (context.mounted) Navigator.pop(context);
                      }
                    : null,
                child: const Text('Save goal weight'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Weekly check-in: reads weight, waist and lifting over the last 4 weeks and
/// can apply the suggested calorie change to the daily target in one tap.
class WeeklyCheckInCard extends ConsumerWidget {
  const WeeklyCheckInCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final profile = ref.watch(userProfileProvider);
    final goal = checkInGoalFor(profile);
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
      CheckInVerdict.recompWorking => (LucideIcons.circleCheck, fit.success),
      CheckInVerdict.tooFast => (LucideIcons.trendingDown, fit.warning),
      CheckInVerdict.stalled => (LucideIcons.clock, fit.warning),
      CheckInVerdict.wrongDirection => (LucideIcons.refreshCw, colors.error),
      CheckInVerdict.needMoreData => (
        LucideIcons.clock,
        colors.onSurfaceVariant,
      ),
    };

    final rows = <(String, String)>[
      if (result.weightChangePctPerWeek != null)
        ('Weight', '${_signed(result.weightChangePctPerWeek!, 2)}% a week'),
      if (result.waistChangeCm != null)
        ('Waist', '${_signed(result.waistChangeCm!, 1)} cm in 4 weeks'),
      if (result.strengthChangePct != null)
        ('Strength', '${_signed(result.strengthChangePct!, 1)}% in 4 weeks'),
    ];

    final suggestion = result.calorieAdjustment;
    final canApply = suggestion != 0 && profile.onboardingComplete;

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
                    'Weekly check-in: ${result.verdict.label}',
                    style: text.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            Text(result.message, style: text.bodyMedium),
            if (rows.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.xxs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 84,
                        child: Text(r.$1, style: text.labelLarge),
                      ),
                      Expanded(child: Text(r.$2, style: text.bodyMedium)),
                    ],
                  ),
                ),
            ],
            if (profile.calorieAdjustmentKcal != 0)
              Padding(
                padding: const EdgeInsets.only(top: Gap.xs),
                child: Text(
                  'Your target includes a weekly tweak of '
                  '${profile.calorieAdjustmentKcal > 0 ? '+' : ''}${profile.calorieAdjustmentKcal} kcal.',
                  style: text.labelSmall,
                ),
              ),
            if (canApply) ...[
              const SizedBox(height: Gap.sm),
              FilledButton.tonal(
                onPressed: () async {
                  Haptics.light();
                  final next = (profile.calorieAdjustmentKcal + suggestion)
                      .clamp(-400, 400);
                  await ref
                      .read(userProfileProvider.notifier)
                      .updateProfile(
                        profile.copyWith(calorieAdjustmentKcal: next),
                      );
                  if (!context.mounted) return;
                  final plan = ref.read(nutritionPlanProvider);
                  ScaffoldMessenger.of(context)
                    ..clearSnackBars()
                    ..showSnackBar(
                      fitSnackBar(
                        content: Text(
                          'Daily target is now '
                          '${NumberFormat.decimalPattern().format(plan.targetCalories.round())} kcal',
                        ),
                      ),
                    );
                },
                child: Text(
                  suggestion > 0
                      ? 'Eat $suggestion kcal more a day'
                      : 'Eat ${-suggestion} kcal less a day',
                ),
              ),
            ],
            const SizedBox(height: Gap.xs),
            Text(
              'Based on the last 4 weeks. Log your weight every week for the best advice.',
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
