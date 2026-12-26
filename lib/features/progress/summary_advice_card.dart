import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/activity_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/day_summary.dart';
import '../../core/utils/summary_advice.dart';
import '../today/daily_summary.dart';

/// Today and the last 7 days (today first), today from the live providers,
/// past days from what was saved.
final lastSevenDaysProvider = Provider<List<DaySummary>>((ref) {
  final profile = ref.watch(userProfileProvider);
  final sessions = ref.watch(workoutSessionsProvider);
  final weights = ref.watch(weightEntriesProvider);
  final steps = ref.watch(activityProvider.select((a) => a.todaySteps));
  final active = ref.watch(activityProvider.select((a) => a.activeMinutes));
  final foods = ref.watch(foodLogProvider);
  final water = ref.watch(waterLogProvider);
  ref.watch(foodLogRevisionProvider);
  final days = DaySummary.lastDays(DateTime.now());
  return [
    for (final day in days)
      if (day == days.first)
        DaySummary.compute(
          day: day,
          steps: steps,
          activeMinutes: active,
          foods: foods,
          water: water,
          sessions: sessions,
          weights: weights,
          profile: profile,
        )
      else
        () {
          final key = FitStorage.dateKey(day);
          final snap = FitStorage.loadStepSnapshot(key);
          return DaySummary.compute(
            day: day,
            steps: snap?.steps ?? 0,
            activeMinutes: snap?.activeMinutes ?? 0,
            foods: FitStorage.loadFoodLogsForDateKey(key),
            water: FitStorage.loadWaterLogsForDateKey(key),
            sessions: sessions,
            weights: weights,
            profile: profile,
          );
        }(),
  ];
});

/// "Today" and "This week" at a glance, with what to improve.
class SummaryAdviceCard extends ConsumerStatefulWidget {
  const SummaryAdviceCard({super.key});

  @override
  ConsumerState<SummaryAdviceCard> createState() => _SummaryAdviceCardState();
}

class _SummaryAdviceCardState extends ConsumerState<SummaryAdviceCard> {
  bool _week = false;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final numFmt = NumberFormat.decimalPattern();
    final plan = ref.watch(nutritionPlanProvider);
    final stepGoal = ref.watch(
      userProfileProvider.select((p) => p.dailyStepGoal),
    );
    final days = ref.watch(lastSevenDaysProvider);
    final today = days.first;
    final week = WeekTotals.from(days);
    final advice = _week
        ? SummaryAdvice.forWeek(week, plan, stepGoal: stepGoal)
        : SummaryAdvice.forDay(today, plan, stepGoal: stepGoal, dayOver: false);

    final stats = _week
        ? <(String, String)>[
            ('Avg kcal', numFmt.format(week.avgCalories.round())),
            ('Avg protein', '${week.avgProteinG.round()} g'),
            ('Avg steps', numFmt.format(week.avgSteps)),
            ('Workouts', '${week.workouts}'),
          ]
        : <(String, String)>[
            ('kcal', numFmt.format(today.caloriesEaten.round())),
            ('Protein', '${today.proteinG.round()} g'),
            ('Water', '${(today.waterMl / 1000).toStringAsFixed(1)} L'),
            ('Steps', numFmt.format(today.steps)),
          ];

    return Card(
      child: Padding(
        padding: Insets.card,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(LucideIcons.clipboardList, color: fit.accentText),
                const SizedBox(width: Gap.sm),
                Expanded(child: Text('Summary', style: text.titleMedium)),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const DailySummaryScreen(),
                    ),
                  ),
                  child: const Text('Day by day'),
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Today')),
                ButtonSegment(value: true, label: Text('This week')),
              ],
              selected: {_week},
              onSelectionChanged: (s) => setState(() => _week = s.first),
            ),
            const SizedBox(height: Gap.sm),
            Row(
              children: [
                for (final s in stats)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          s.$2,
                          style: text.titleMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          maxLines: 1,
                        ),
                        Text(s.$1, style: text.labelSmall, maxLines: 1),
                      ],
                    ),
                  ),
              ],
            ),
            if (_week)
              Padding(
                padding: const EdgeInsets.only(top: Gap.xxs),
                child: Text(
                  'Last 7 days. Food averages use the ${week.daysWithFood} '
                  '${week.daysWithFood == 1 ? 'day' : 'days'} with food logged.',
                  style: text.labelSmall,
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: Gap.sm),
            Text(
              advice.first.isGood ? 'Doing well' : 'What to improve',
              style: text.labelLarge?.copyWith(color: colors.onSurfaceVariant),
            ),
            for (final a in advice) _AdviceRow(advice: a),
          ],
        ),
      ),
    );
  }
}

class _AdviceRow extends StatelessWidget {
  const _AdviceRow({required this.advice});

  final Advice advice;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final text = context.text;
    final (icon, color) = switch (advice.topic) {
      AdviceTopic.protein => (LucideIcons.beef, fit.protein),
      AdviceTopic.water => (LucideIcons.droplet, fit.water),
      AdviceTopic.steps => (LucideIcons.footprints, fit.steps),
      AdviceTopic.fat => (LucideIcons.droplets, fit.fat),
      AdviceTopic.carbs => (LucideIcons.wheat, fit.carbs),
      AdviceTopic.calories => (LucideIcons.flame, fit.calories),
      AdviceTopic.workout => (LucideIcons.dumbbell, fit.accentText),
      AdviceTopic.good => (LucideIcons.circleCheck, fit.success),
    };
    return Padding(
      padding: const EdgeInsets.only(top: Gap.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(advice.title, style: text.titleSmall),
                Text(advice.detail, style: text.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
