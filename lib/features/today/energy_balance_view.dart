import 'package:clock/clock.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/activity_provider.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/energy_balance.dart';

final _nf = NumberFormat.decimalPattern();
String _n(num v) => _nf.format(v.round());

/// The energy day for [day] from what was logged: today from the live
/// numbers, earlier days from what was saved.
EnergyDay energyDayFor(WidgetRef ref, DateTime day) {
  final now = clock.now();
  final isToday =
      day.year == now.year && day.month == now.month && day.day == now.day;
  final profile = ref.watch(userProfileProvider);
  final sessions = ref.watch(workoutSessionsProvider);
  final weights = ref.watch(weightEntriesProvider);
  final key = FitStorage.dateKey(day);
  final steps = isToday
      ? ref.watch(activityProvider.select((a) => a.todaySteps))
      : (FitStorage.loadStepSnapshot(key)?.steps ?? 0);
  final foods = isToday
      ? ref.watch(foodLogProvider)
      : FitStorage.loadFoodLogsForDateKey(key);
  return EnergyBalance.day(
    day: day,
    profile: profile,
    steps: steps,
    foods: foods,
    sessions: sessions,
    weights: weights,
    now: isToday ? now : null,
  );
}

/// Every day of [start]..[end] up to today.
EnergyPeriod energyPeriodFor(WidgetRef ref, DateTime start, DateTime end) {
  final now = clock.now();
  final profile = ref.watch(userProfileProvider);
  final sessions = ref.watch(workoutSessionsProvider);
  final weights = ref.watch(weightEntriesProvider);
  final todaySteps = ref.watch(activityProvider.select((a) => a.todaySteps));
  // Rebuild when today's food changes; read every day's food once.
  ref.watch(foodLogProvider);
  final byDay = <String, List<FoodLogEntry>>{};
  for (final f in FitStorage.loadAllFoodLogs()) {
    (byDay[FitStorage.dateKey(f.loggedAt)] ??= []).add(f);
  }
  final todayKey = FitStorage.dateKey(now);
  return EnergyPeriod(
    start: start,
    end: end,
    days: [
      for (final d in EnergyBalance.daysBetween(start, end, now))
        () {
          final key = FitStorage.dateKey(d);
          final isToday = key == todayKey;
          return EnergyBalance.day(
            day: d,
            profile: profile,
            steps: isToday
                ? todaySteps
                : (FitStorage.loadStepSnapshot(key)?.steps ?? 0),
            foods: byDay[key] ?? const [],
            sessions: sessions,
            weights: weights,
            now: isToday ? now : null,
          );
        }(),
    ],
  );
}

/// Colour for a balance: on track for the goal, or not.
Color _tone(BuildContext context, double daily, int planned) =>
    EnergyBalance.onTrack(daily, planned)
    ? context.fit.success
    : context.fit.calories;

/// The big number: deficit or surplus, and what it is worth in body weight.
class BalanceHero extends StatelessWidget {
  const BalanceHero({
    super.key,
    required this.balance,
    required this.daily,
    required this.planned,
    required this.caption,
    this.note,
  });

  /// The total for the day or period.
  final double balance;

  /// Per day, for the on-track check.
  final double daily;
  final int planned;
  final String caption;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final tone = _tone(context, daily, planned);
    final word = EnergyBalance.word(balance);
    final kg = EnergyBalance.kgFor(balance);
    return Semantics(
      label:
          '$caption: $word ${_n(balance.abs())} kcal, about ${kg.abs().toStringAsFixed(2)} kilos',
      child: Container(
        width: double.infinity,
        padding: Insets.card,
        decoration: BoxDecoration(
          color: tone.withValues(alpha: 0.10),
          borderRadius: Radii.cardBorder,
          border: Border.all(color: tone.withValues(alpha: 0.35)),
        ),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(caption, style: text.titleSmall)),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Gap.sm,
                      vertical: Gap.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: tone.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(Gap.md),
                    ),
                    child: Text(
                      word,
                      style: text.labelLarge?.copyWith(color: tone),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xxs),
              Text(
                EnergyBalance.signed(balance, _nf.format),
                style: text.displaySmall?.copyWith(color: tone),
              ),
              Text(
                balance.abs() < 25
                    ? 'Eaten and burned are about even.'
                    : 'About ${kg.abs().toStringAsFixed(kg.abs() < 0.1 ? 2 : 1)} kg of body weight '
                          '${balance < 0 ? 'lost' : 'gained'} (7,700 kcal is about 1 kg).',
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
              if (note != null) ...[
                const SizedBox(height: Gap.xxs),
                Text(note!, style: text.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Eaten against burned, as two bars on one scale.
class InOutBars extends StatelessWidget {
  const InOutBars({super.key, required this.eaten, required this.burned});

  final double eaten;
  final double burned;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final top = [eaten, burned, 1.0].reduce((a, b) => a > b ? a : b);
    Widget bar(String label, double v, Color c) => Padding(
      padding: const EdgeInsets.only(bottom: Gap.xs),
      child: Row(
        children: [
          SizedBox(width: 64, child: Text(label, style: text.labelLarge)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Gap.xxs),
              child: LinearProgressIndicator(
                value: (v / top).clamp(0.0, 1.0),
                minHeight: 12,
                backgroundColor: fit.ringTrack,
                valueColor: AlwaysStoppedAnimation<Color>(c),
              ),
            ),
          ),
          const SizedBox(width: Gap.sm),
          SizedBox(
            width: 86,
            child: Text(
              '${_n(v)} kcal',
              textAlign: TextAlign.end,
              style: text.labelLarge,
            ),
          ),
        ],
      ),
    );
    return Column(
      children: [
        bar('Eaten', eaten, fit.calories),
        bar('Burned', burned, fit.steps),
      ],
    );
  }
}

/// Burned split into base, walking and workouts, then eaten and the
/// balance, as rows.
class BalanceBreakdown extends StatelessWidget {
  const BalanceBreakdown({
    super.key,
    required this.base,
    required this.resting,
    required this.walking,
    required this.workouts,
    required this.eaten,
    this.restingLabel,
  });

  final double base;
  final double? resting;
  final double walking;
  final double workouts;
  final double eaten;
  final String? restingLabel;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final burned = base + walking + workouts;
    final balance = eaten - burned;
    Widget row(
      String label,
      String value, {
      String? note,
      bool strong = false,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: strong ? text.titleSmall : text.bodyMedium),
                if (note != null)
                  Text(
                    note,
                    style: text.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Text(value, style: strong ? text.titleSmall : text.bodyMedium),
        ],
      ),
    );
    return Column(
      children: [
        row(
          'Base burn',
          '${_n(base)} kcal',
          note: resting == null
              ? 'Resting body and daily life'
              : 'Resting ${_n(resting!)} kcal, plus digesting food and daily life${restingLabel ?? ''}',
        ),
        row('Walking', '+${_n(walking)} kcal', note: 'From your steps'),
        row('Workouts', '+${_n(workouts)} kcal', note: 'Finished workouts'),
        const Divider(height: Gap.md),
        row('Burned', '${_n(burned)} kcal', strong: true),
        row('Eaten', '${_n(eaten)} kcal', strong: true),
        const Divider(height: Gap.md),
        row(
          'Balance',
          EnergyBalance.signed(balance, _nf.format),
          note: 'Eaten minus burned',
          strong: true,
        ),
      ],
    );
  }
}

/// Where a deficit came from: eating below the base, walking, workouts.
class DeficitSources extends StatelessWidget {
  const DeficitSources({
    super.key,
    required this.fromFood,
    required this.walking,
    required this.workouts,
  });

  final double fromFood;
  final double walking;
  final double workouts;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final parts = <(String, double, Color)>[
      ('Food', fromFood > 0 ? fromFood : 0, fit.calories),
      ('Walking', walking, fit.steps),
      ('Workouts', workouts, fit.water),
    ];
    final total = parts.fold(0.0, (s, p) => s + p.$2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Where the deficit comes from', style: text.titleSmall),
        const SizedBox(height: Gap.xs),
        if (total <= 0)
          Text(
            'No deficit from food, walking or workouts yet.',
            style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          )
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(Gap.xs),
            child: SizedBox(
              height: 14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (_, v, c) in parts)
                    if (v > 0)
                      Expanded(
                        flex: (v / total * 1000).round().clamp(1, 1000),
                        child: ColoredBox(color: c),
                      ),
                ],
              ),
            ),
          ),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.md,
          runSpacing: Gap.xxs,
          children: [
            for (final (label, v, c) in parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: Gap.xxs),
                  Text('$label ${_n(v)} kcal', style: text.labelMedium),
                ],
              ),
          ],
        ),
        if (fromFood < -25) ...[
          const SizedBox(height: Gap.xxs),
          Text(
            'Food was ${_n(-fromFood)} kcal above your base burn.',
            style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

/// The calorie balance for one day, at the top of the Day view.
class DayBalanceCard extends ConsumerWidget {
  const DayBalanceCard({super.key, required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = context.text;
    final colors = context.colors;
    final d = energyDayFor(ref, day);
    final profile = ref.watch(userProfileProvider);
    final plan = ref.watch(nutritionPlanProvider);
    final planned = EnergyBalance.plannedDaily(profile);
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
                  Icon(LucideIcons.scale, color: context.fit.accentText),
                  const SizedBox(width: Gap.sm),
                  Text('Calorie balance', style: text.titleMedium),
                ],
              ),
              const SizedBox(height: Gap.sm),
              if (!d.foodLogged)
                Text(
                  d.partial
                      ? 'Log your food today to see your deficit or surplus.'
                      : 'No food was logged on this day, so there is no balance to show.',
                  style: text.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else ...[
                BalanceHero(
                  balance: d.balanceKcal,
                  daily: d.partial ? d.endOfDayBalanceKcal : d.balanceKcal,
                  planned: planned,
                  caption: d.partial ? 'Today so far' : 'This day',
                  note: d.partial
                      ? 'By midnight, if you eat nothing more: ${EnergyBalance.signed(d.endOfDayBalanceKcal, _nf.format)}'
                      : null,
                ),
                const SizedBox(height: Gap.sm),
                InOutBars(eaten: d.eatenKcal, burned: d.burnedKcal),
              ],
              const SizedBox(height: Gap.xs),
              BalanceBreakdown(
                base: d.baseKcal,
                resting: d.restingKcal,
                walking: d.walkingKcal.toDouble(),
                workouts: d.workoutKcal.toDouble(),
                eaten: d.eatenKcal,
                restingLabel: d.partial ? ' (so far today)' : null,
              ),
              if (d.foodLogged) ...[
                const SizedBox(height: Gap.sm),
                DeficitSources(
                  fromFood: d.deficitFromFood,
                  walking: d.walkingKcal.toDouble(),
                  workouts: d.workoutKcal.toDouble(),
                ),
              ],
              const SizedBox(height: Gap.sm),
              _PlanLine(
                planned: planned,
                maintenance: plan.tdee,
                activity: profile.activityLevel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The plan for comparison: the goal's daily deficit or surplus, and the
/// maintenance estimate from the activity level.
class _PlanLine extends StatelessWidget {
  const _PlanLine({
    required this.planned,
    required this.maintenance,
    required this.activity,
  });

  final int planned;
  final double maintenance;
  final ActivityLevel activity;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Gap.sm),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: Radii.inputBorder,
      ),
      child: Text(
        'Your plan: ${planned == 0 ? 'stay about even' : '${EnergyBalance.signed(planned.toDouble(), _nf.format)} a day'}. '
        'Maintenance for your activity level (${activity.label.toLowerCase()}): ${_n(maintenance)} kcal a day.',
        style: text.bodySmall,
      ),
    );
  }
}

enum BalanceRange { week, month }

/// The Week and Month views: the total, the average day, a bar per day,
/// where the deficit came from, and the weigh-ins as a check.
class PeriodBalanceView extends ConsumerStatefulWidget {
  const PeriodBalanceView({super.key, required this.range});

  final BalanceRange range;

  /// How far back the arrows go.
  static const maxBack = 12;

  @override
  ConsumerState<PeriodBalanceView> createState() => _PeriodBalanceViewState();
}

class _PeriodBalanceViewState extends ConsumerState<PeriodBalanceView> {
  int _back = 0;

  @override
  void didUpdateWidget(PeriodBalanceView old) {
    super.didUpdateWidget(old);
    if (old.range != widget.range) _back = 0;
  }

  (DateTime, DateTime) _bounds() {
    final now = clock.now();
    return switch (widget.range) {
      BalanceRange.week => EnergyBalance.weekOf(
        DateTime(now.year, now.month, now.day - 7 * _back),
      ),
      BalanceRange.month => EnergyBalance.monthOf(
        DateTime(now.year, now.month - _back, 1),
      ),
    };
  }

  String _title(DateTime start, DateTime end) {
    final week = widget.range == BalanceRange.week;
    if (_back == 0) return week ? 'This week' : 'This month';
    if (_back == 1) return week ? 'Last week' : 'Last month';
    return week
        ? '${DateFormat.MMMd().format(start)} to ${DateFormat.MMMd().format(end)}'
        : DateFormat.yMMMM().format(start);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final (start, end) = _bounds();
    final period = energyPeriodFor(ref, start, end);
    final profile = ref.watch(userProfileProvider);
    final planned = EnergyBalance.plannedDaily(profile);
    final weights = ref.watch(weightEntriesProvider);
    final change = EnergyBalance.weightChange(start, end, weights);
    final week = widget.range == BalanceRange.week;
    final unit = week ? 'week' : 'month';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Earlier $unit',
              onPressed: _back >= PeriodBalanceView.maxBack
                  ? null
                  : () => setState(() => _back++),
              icon: const Icon(LucideIcons.chevronLeft),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(_title(start, end), style: text.titleLarge),
                  Text(
                    '${DateFormat.MMMd().format(start)} to ${DateFormat.MMMd().format(end)}',
                    style: text.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Later $unit',
              onPressed: _back == 0 ? null : () => setState(() => _back--),
              icon: const Icon(LucideIcons.chevronRight),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        if (period.trackedDays == 0)
          Card(
            child: Padding(
              padding: Insets.card,
              child: Text(
                'No food logged this $unit. Log your meals and the balance shows here, day by day.',
                style: text.bodyMedium,
              ),
            ),
          )
        else ...[
          BalanceHero(
            balance: period.balanceKcal,
            daily: period.averageBalanceKcal,
            planned: planned,
            caption: week ? 'Balance this week' : 'Balance this month',
            note:
                'Average day ${EnergyBalance.signed(period.averageBalanceKcal, _nf.format)}. '
                'Plan ${planned == 0 ? 'about even' : EnergyBalance.signed(planned.toDouble(), _nf.format)} a day.',
          ),
          const SizedBox(height: Gap.xs),
          Text(
            '${period.trackedDays} of ${period.days.length} days with food logged'
            '${period.trackedDays < period.days.length ? '. Days without food are left out.' : '.'}',
            style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: Gap.sm),
          Card(
            child: Padding(
              padding: Insets.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Day by day', style: text.titleSmall),
                  const SizedBox(height: Gap.md),
                  _BalanceChart(period: period, week: week, planned: planned),
                  const SizedBox(height: Gap.xs),
                  Wrap(
                    spacing: Gap.md,
                    children: [
                      _Key(color: fit.success, label: 'On plan'),
                      _Key(color: fit.calories, label: 'Off plan'),
                      _Key(
                        color: colors.outlineVariant,
                        label: 'No food logged',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: Insets.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InOutBars(eaten: period.eatenKcal, burned: period.burnedKcal),
                  BalanceBreakdown(
                    base: period.baseKcal,
                    resting: null,
                    walking: period.walkingKcal,
                    workouts: period.workoutKcal,
                    eaten: period.eatenKcal,
                  ),
                  const SizedBox(height: Gap.sm),
                  DeficitSources(
                    fromFood: period.deficitFromFood,
                    walking: period.walkingKcal,
                    workouts: period.workoutKcal,
                  ),
                ],
              ),
            ),
          ),
          if (change != null)
            Card(
              child: ListTile(
                contentPadding: Insets.card,
                leading: Icon(LucideIcons.scale, color: fit.accentText),
                title: Text(
                  'Weigh-ins: ${change > 0 ? '+' : ''}${change.toStringAsFixed(1)} kg',
                ),
                subtitle: Text(
                  'The balance points to ${period.kgEquivalent > 0 ? '+' : ''}${period.kgEquivalent.toStringAsFixed(1)} kg. '
                  'Day-to-day water and food weight make the scale move more than this; trust the trend over a few weeks.',
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: Gap.xxs),
      Text(label, style: context.text.labelMedium),
    ],
  );
}

/// A bar per day: down for a deficit, up for a surplus; a grey stub for a
/// day without food logged.
class _BalanceChart extends StatelessWidget {
  const _BalanceChart({
    required this.period,
    required this.week,
    required this.planned,
  });

  final EnergyPeriod period;
  final bool week;
  final int planned;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fit = context.fit;
    final text = context.text;
    final days = period.days;
    final limit = EnergyBalance.chartLimit([
      for (final d in days)
        if (d.foodLogged) d.balanceKcal,
      planned.toDouble(),
    ]);
    // A full week or month of slots, so bars keep their place.
    final slots = week
        ? 7
        : DateTime(period.start.year, period.start.month + 1, 0).day;
    return SizedBox(
      height: 180,
      child: BarChart(
        BarChartData(
          minY: -limit,
          maxY: limit,
          alignment: BarChartAlignment.spaceAround,
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, _, rod, _) {
                final i = group.x;
                if (i >= days.length || !days[i].foodLogged) return null;
                final d = days[i];
                return BarTooltipItem(
                  '${DateFormat.MMMd().format(d.day)}\n${EnergyBalance.signed(d.balanceKcal, _nf.format)}',
                  text.labelMedium!.copyWith(color: colors.onInverseSurface),
                );
              },
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: limit / 2,
            getDrawingHorizontalLine: (v) => FlLine(
              color: v == 0
                  ? colors.outline
                  : colors.outlineVariant.withValues(alpha: 0.5),
              strokeWidth: v == 0 ? 1.2 : 1,
            ),
          ),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              if (planned != 0)
                HorizontalLine(
                  y: planned.toDouble(),
                  color: fit.accentText,
                  strokeWidth: 1,
                  dashArray: [4, 4],
                ),
            ],
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                interval: limit / 2,
                getTitlesWidget: (v, _) => Text(
                  v == 0 ? '0' : '${v > 0 ? '+' : ''}${_n(v)}',
                  style: text.labelSmall,
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                getTitlesWidget: (v, _) {
                  final i = v.toInt();
                  final date = DateTime(
                    period.start.year,
                    period.start.month,
                    period.start.day + i,
                  );
                  if (week) {
                    return Text(
                      DateFormat.E().format(date).substring(0, 1),
                      style: text.labelSmall,
                    );
                  }
                  final show = i == 0 || (i + 1) % 5 == 0;
                  return Text(
                    show ? '${date.day}' : '',
                    style: text.labelSmall,
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < slots; i++)
              () {
                final d = i < days.length ? days[i] : null;
                final logged = d != null && d.foodLogged;
                final v = logged ? d.balanceKcal : 0.0;
                return BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      fromY: 0,
                      toY: logged ? v : (d == null ? 0 : -limit * 0.04),
                      width: week ? 18 : 6,
                      borderRadius: BorderRadius.circular(3),
                      color: !logged
                          ? colors.outlineVariant
                          : (EnergyBalance.onTrack(v, planned)
                                ? fit.success
                                : fit.calories),
                    ),
                  ],
                );
              }(),
          ],
        ),
      ),
    );
  }
}

/// How the numbers are worked out, in plain words.
class BalanceExplainer extends StatelessWidget {
  const BalanceExplainer({super.key});

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Card(
      color: colors.surfaceContainerHigh,
      child: Theme(
        data: Theme.of(context)
            .copyWith(dividerColor: colors.surfaceContainerHigh),
        child: ExpansionTile(
          leading: Icon(LucideIcons.info, color: colors.onSurfaceVariant),
          title: Text('How this is worked out', style: text.titleSmall),
          childrenPadding: const EdgeInsets.fromLTRB(Gap.md, 0, Gap.md, Gap.md),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in const [
              'Base burn: your resting burn (from age, height, weight and sex) times 1.2, for digesting food and everyday life. It is what a desk-job day burns.',
              'Walking from your steps and finished workouts are added on top, so nothing is counted twice.',
              'Balance is eaten minus burned. Below zero is a deficit (weight going down), above is a surplus.',
              'Days with no food logged are left out of weeks and months, so a day you forgot to log does not look like a big deficit.',
              'Today counts your base burn up to now. All numbers are estimates; 7,700 kcal is about 1 kg of body weight.',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.xxs),
                child: Text('• $line', style: text.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}
