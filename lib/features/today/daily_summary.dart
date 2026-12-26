import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers/activity_provider.dart';
import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/day_summary.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/unit_converter.dart';
import 'energy_balance_view.dart';

/// The single "Daily summary" row on Today. Tapping it opens
/// [DailySummaryScreen].
class DailySummaryCard extends StatelessWidget {
  const DailySummaryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final text = context.text;
    return Card(
      child: ListTile(
        contentPadding: Insets.card,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: fit.accentText.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(
            LucideIcons.clipboardList,
            color: fit.accentText,
            size: 20,
          ),
        ),
        title: Text('Daily summary', style: text.titleMedium),
        subtitle: Text(
          'Calorie deficit or surplus by day, week and month, plus steps, macros, water and workouts.',
          style: text.bodyMedium,
        ),
        trailing: const Icon(LucideIcons.chevronRight, size: 18),
        onTap: () {
          Haptics.selection();
          Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const DailySummaryScreen()),
          );
        },
      ),
    );
  }
}

/// Whole-day summary with a picker for today and the six days before it
/// (one week of history).
class DailySummaryScreen extends ConsumerStatefulWidget {
  const DailySummaryScreen({super.key, this.initialView = SummaryView.day});

  /// Day, Week or Month (Kai opens Week or Month straight away).
  final SummaryView initialView;

  @override
  ConsumerState<DailySummaryScreen> createState() => _DailySummaryScreenState();
}

/// Which view the Daily summary opens on.
enum SummaryView { day, week, month }

class _DailySummaryScreenState extends ConsumerState<DailySummaryScreen> {
  /// 0 = today, 1 = yesterday ... 6 = six days ago.
  int _offset = 0;
  late SummaryView _view = widget.initialView;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final today = DateTime.now();
    final days = DaySummary.lastDays(today);
    final day = days[_offset];
    return Scaffold(
      appBar: AppBar(title: const Text('Daily summary')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.huge),
        children: [
          // Day, week or month: the week and month show the calorie
          // balance added up.
          SegmentedButton<SummaryView>(
            segments: const [
              ButtonSegment(value: SummaryView.day, label: Text('Day')),
              ButtonSegment(value: SummaryView.week, label: Text('Week')),
              ButtonSegment(value: SummaryView.month, label: Text('Month')),
            ],
            selected: {_view},
            showSelectedIcon: false,
            onSelectionChanged: (s) {
              Haptics.selection();
              setState(() => _view = s.first);
            },
          ),
          const SizedBox(height: Gap.md),
          if (_view == SummaryView.day) ...[
            _DayPicker(
              days: days,
              selected: _offset,
              onSelected: (i) {
                Haptics.selection();
                setState(() => _offset = i);
              },
            ),
            const SizedBox(height: Gap.md),
            Text(
              _offset == 0
                  ? 'Today, ${DateFormat.MMMMd().format(day)}'
                  : DateFormat.MMMMEEEEd().format(day),
              style: text.titleLarge,
            ),
            const SizedBox(height: Gap.md),
            DayBalanceCard(day: day),
            _SummaryBody(day: day, isToday: _offset == 0),
          ] else
            PeriodBalanceView(
              range: _view == SummaryView.week
                  ? BalanceRange.week
                  : BalanceRange.month,
            ),
          const SizedBox(height: Gap.xs),
          const BalanceExplainer(),
        ],
      ),
    );
  }
}

class _DayPicker extends StatelessWidget {
  const _DayPicker({
    required this.days,
    required this.selected,
    required this.onSelected,
  });

  final List<DateTime> days;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;
    return SizedBox(
      height: 64,
      // Today sits at the right edge; swipe right to go further back.
      child: ListView.separated(
        reverse: true,
        scrollDirection: Axis.horizontal,
        itemCount: days.length,
        separatorBuilder: (_, _) => const SizedBox(width: Gap.xs),
        itemBuilder: (context, i) {
          final d = days[i];
          final isSelected = i == selected;
          final label = i == 0 ? 'Today' : DateFormat.E().format(d);
          return Semantics(
            button: true,
            selected: isSelected,
            label:
                '${DateFormat.MMMMEEEEd().format(d)}${i == 0 ? ', today' : ''}',
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: Container(
                  width: 56,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colors.primary
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(Gap.md),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: text.labelMedium?.copyWith(
                            color: isSelected
                                ? colors.onPrimary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Text(
                        '${d.day}',
                        style: text.titleMedium?.copyWith(
                          color: isSelected ? colors.onPrimary : fit.accentText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SummaryBody extends ConsumerWidget {
  const _SummaryBody({required this.day, required this.isToday});

  final DateTime day;
  final bool isToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final numFmt = NumberFormat.decimalPattern();

    final profile = ref.watch(userProfileProvider);
    final plan = ref.watch(nutritionPlanProvider);
    final sessions = ref.watch(workoutSessionsProvider);
    final weights = ref.watch(weightEntriesProvider);

    // Today comes from the live providers; past days from what was saved.
    final key = FitStorage.dateKey(day);
    final int steps;
    final int activeMinutes;
    final List<FoodLogEntry> foods;
    final List<WaterLogEntry> water;
    if (isToday) {
      steps = ref.watch(activityProvider.select((a) => a.todaySteps));
      activeMinutes = ref.watch(
        activityProvider.select((a) => a.activeMinutes),
      );
      foods = ref.watch(foodLogProvider);
      water = ref.watch(waterLogProvider);
    } else {
      final snap = FitStorage.loadStepSnapshot(key);
      steps = snap?.steps ?? 0;
      activeMinutes = snap?.activeMinutes ?? 0;
      foods = FitStorage.loadFoodLogsForDateKey(key);
      water = FitStorage.loadWaterLogsForDateKey(key);
    }

    final s = DaySummary.compute(
      day: day,
      steps: steps,
      activeMinutes: activeMinutes,
      foods: foods,
      water: water,
      sessions: sessions,
      weights: weights,
      profile: profile,
    );
    final eaten = s.caloriesEaten.round();
    final target = plan.targetCalories.round();

    String grams(double v) => '${numFmt.format(v.round())} g';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isToday && !s.hasAnything)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Text(
              'Nothing was logged on this day.',
              style: text.bodyMedium,
            ),
          ),
        _SummarySection(
          icon: LucideIcons.footprints,
          color: fit.steps,
          title: 'Activity',
          rows: [
            _SummaryRow(
              label: 'Steps',
              value: numFmt.format(s.steps),
              note: 'of ${numFmt.format(profile.dailyStepGoal)}',
              progress: s.steps / profile.dailyStepGoal,
              color: fit.steps,
            ),
            _SummaryRow(
              label: 'Distance',
              value: '${s.distanceKm.toStringAsFixed(2)} km',
            ),
            _SummaryRow(
              label: 'Active time',
              value: '${s.activeMinutes} min',
              note: 'of 30',
              progress: s.activeMinutes / 30,
              color: fit.steps,
            ),
          ],
        ),
        _SummarySection(
          icon: LucideIcons.flame,
          color: fit.calories,
          title: 'Calories',
          rows: [
            _SummaryRow(
              label: 'Eaten',
              value: '${numFmt.format(eaten)} kcal',
              note: 'of ${numFmt.format(target)}',
              progress: target <= 0 ? 0 : eaten / target,
              color: eaten > target ? colors.error : fit.calories,
            ),
            _SummaryRow(
              label: 'Active burn',
              value: '${numFmt.format(s.burned.total)} kcal',
              note:
                  'Walking ${numFmt.format(s.burned.stepsKcal)}, workouts ${numFmt.format(s.burned.workoutKcal)}. The full balance is at the top.',
            ),
            _SummaryRow(label: 'Meals logged', value: '${s.meals}'),
          ],
        ),
        _SummarySection(
          icon: LucideIcons.beef,
          color: fit.protein,
          title: 'Protein, carbs and fat',
          rows: [
            _SummaryRow(
              label: 'Protein',
              value: grams(s.proteinG),
              note: 'of ${grams(plan.proteinGrams)}',
              progress: plan.proteinGrams <= 0
                  ? 0
                  : s.proteinG / plan.proteinGrams,
              color: fit.protein,
            ),
            _SummaryRow(
              label: 'Carbs',
              value: grams(s.carbsG),
              note: 'of ${grams(plan.carbsGrams)}',
              progress: plan.carbsGrams <= 0 ? 0 : s.carbsG / plan.carbsGrams,
              color: fit.carbs,
            ),
            _SummaryRow(
              label: 'Fat',
              value: grams(s.fatG),
              note: 'of ${grams(plan.fatGrams)}',
              progress: plan.fatGrams <= 0 ? 0 : s.fatG / plan.fatGrams,
              color: fit.fat,
            ),
          ],
        ),
        _SummarySection(
          icon: LucideIcons.droplets,
          color: fit.water,
          title: 'Water',
          rows: [
            _SummaryRow(
              label: 'Drunk',
              value: '${numFmt.format(s.waterMl)} ml',
              note: 'of ${numFmt.format(plan.waterGoalMl)}',
              progress: s.waterMl / plan.waterGoalMl,
              color: fit.water,
            ),
          ],
        ),
        _SummarySection(
          icon: LucideIcons.dumbbell,
          color: fit.accentText,
          title: 'Workouts',
          rows: s.sessions.isEmpty
              ? const [_SummaryRow(label: 'Sessions', value: 'None')]
              : [
                  _SummaryRow(
                    label: 'Sessions',
                    value: '${s.sessions.length}',
                    note:
                        '${s.workoutMinutes} min · ${numFmt.format(s.burned.workoutKcal)} kcal',
                  ),
                  for (final w in s.sessions)
                    _SummaryRow(
                      label: w.dayLabel ?? w.routineName,
                      value: '${numFmt.format(w.estimatedCalories)} kcal',
                      note:
                          '${w.completedSets} sets · ${(w.elapsedSeconds / 60).round()} min',
                    ),
                ],
        ),
        _SummarySection(
          icon: LucideIcons.scale,
          color: fit.accentText,
          title: 'Weight',
          rows: [
            _SummaryRow(
              label: 'Weigh-in',
              value: s.weightKg == null
                  ? 'None yet'
                  : UnitConverter.formatWeight(s.weightKg!, profile.unitSystem),
              note: profile.goalWeightKg == null
                  ? null
                  : 'goal ${UnitConverter.formatWeight(profile.goalWeightKg!, profile.unitSystem)}',
            ),
          ],
        ),
      ],
    );
  }
}

class _SummarySection extends StatelessWidget {
  const _SummarySection({
    required this.icon,
    required this.color,
    required this.title,
    required this.rows,
  });

  final IconData icon;
  final Color color;
  final String title;
  final List<_SummaryRow> rows;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Card(
        child: Padding(
          padding: Insets.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
                  Expanded(child: Text(title, style: text.titleMedium)),
                ],
              ),
              const SizedBox(height: Gap.xs),
              for (final row in rows) row,
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.note,
    this.progress,
    this.color,
  });

  final String label;
  final String value;
  final String? note;
  final double? progress;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: text.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: Gap.xs),
                Flexible(
                  flex: 2,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: value, style: text.titleMedium),
                        if (note != null)
                          TextSpan(text: '  $note', style: text.labelSmall),
                      ],
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
            if (progress != null) ...[
              const SizedBox(height: Gap.xxs),
              ClipRRect(
                borderRadius: BorderRadius.circular(Gap.xxs),
                child: LinearProgressIndicator(
                  value: progress!.clamp(0.0, 1.0),
                  minHeight: 6,
                  backgroundColor: fit.ringTrack,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    color ?? fit.calories,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
