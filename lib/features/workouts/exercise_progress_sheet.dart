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
import '../../core/utils/unit_converter.dart';
import '../../core/utils/workout_analytics.dart';

enum _ExChartMetric { weight, e1rm, volume }

Future<void> showExerciseDetailAndProgress(
  BuildContext context,
  Exercise ex,
) async {
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (ctx, scrollCtrl) => _ExerciseDetailProgressSheet(
        exercise: ex,
        scrollController: scrollCtrl,
      ),
    ),
  );
}

class _ExerciseDetailProgressSheet extends ConsumerStatefulWidget {
  const _ExerciseDetailProgressSheet({
    required this.exercise,
    required this.scrollController,
  });

  final Exercise exercise;
  final ScrollController scrollController;

  @override
  ConsumerState<_ExerciseDetailProgressSheet> createState() =>
      _ExerciseDetailProgressSheetState();
}

class _ExerciseDetailProgressSheetState
    extends ConsumerState<_ExerciseDetailProgressSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  _ExChartMetric _metric = _ExChartMetric.weight;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final ex = widget.exercise;
    final sessions = ref.watch(workoutSessionsProvider);
    final units = ref.watch(userProfileProvider).unitSystem;
    final report = WorkoutAnalytics.computeExerciseProgress(
      exerciseId: ex.id,
      sessions: sessions,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ex.name, style: text.headlineMedium),
              const SizedBox(height: Gap.xxs),
              Text(
                '${ex.muscleGroup.label} — ${ex.difficulty.label} — ${ex.equipment}',
                style: text.bodyMedium?.copyWith(color: fit.accentText),
              ),
            ],
          ),
        ),
        TabBar(
          controller: _tabs,
          indicatorColor: colors.primary,
          labelColor: fit.accentText,
          unselectedLabelColor: colors.onSurfaceVariant,
          tabs: const [
            Tab(text: 'Instructions'),
            Tab(text: 'Progress & PRs'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              ListView(
                controller: widget.scrollController,
                padding: const EdgeInsets.all(Gap.lg),
                children: [
                  if (ex.imageAssetPaths.isNotEmpty) ...[
                    SizedBox(
                      height: 160,
                      child: Row(
                        children: ex.imageAssetPaths
                            .map(
                              (path) => Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: Gap.xxs,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: Radii.cardBorder,
                                    child: Image.asset(
                                      path,
                                      fit: BoxFit.cover,
                                      cacheWidth: 320,
                                      excludeFromSemantics: true,
                                      errorBuilder: (_, _, _) => Container(
                                        color: colors.surfaceContainerHigh,
                                        child: const Icon(LucideIcons.dumbbell),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: Gap.md),
                  ],
                  Wrap(
                    spacing: Gap.xs,
                    children: [
                      Chip(label: Text('${ex.defaultSets} sets')),
                      Chip(label: Text(ex.defaultReps)),
                      Chip(label: Text('${ex.restSeconds} s rest')),
                    ],
                  ),
                  const SizedBox(height: Gap.md),
                  Text('Instructions', style: text.titleMedium),
                  const SizedBox(height: Gap.xs),
                  ...ex.instructions.asMap().entries.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: Gap.xs),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${entry.key + 1}. ',
                            style: text.labelLarge?.copyWith(
                              color: fit.accentText,
                            ),
                          ),
                          Expanded(
                            child: Text(entry.value, style: text.bodyMedium),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              _buildProgressTab(context, report, units),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProgressTab(
    BuildContext context,
    ExerciseProgressReport report,
    UnitSystem units,
  ) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;

    if (report.points.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Text(
            'Complete a workout with ${widget.exercise.name} to see charts and personal records here.',
            style: text.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    double valFor(ExerciseHistoryPoint p) => switch (_metric) {
      _ExChartMetric.weight =>
        units == UnitSystem.imperial
            ? UnitConverter.kgToLb(p.bestWeightKg)
            : p.bestWeightKg,
      _ExChartMetric.e1rm =>
        units == UnitSystem.imperial
            ? UnitConverter.kgToLb(p.bestE1rmKg)
            : p.bestE1rmKg,
      _ExChartMetric.volume =>
        units == UnitSystem.imperial
            ? UnitConverter.kgToLb(p.volumeKg)
            : p.volumeKg,
    };

    final spots = [
      for (var i = 0; i < report.points.length; i++)
        FlSpot(i.toDouble(), valFor(report.points[i])),
    ];
    final maxY = spots.fold(0.0, (m, s) => math.max(m, s.y));

    return ListView(
      padding: const EdgeInsets.all(Gap.lg),
      children: [
        Card(
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Personal records', style: text.titleMedium),
                const SizedBox(height: Gap.sm),
                Wrap(
                  spacing: Gap.lg,
                  runSpacing: Gap.sm,
                  children: [
                    _PrCell(
                      'Heaviest weight',
                      report.heaviestWeightKg > 0
                          ? UnitConverter.formatWeight(
                              report.heaviestWeightKg,
                              units,
                            )
                          : 'Bodyweight',
                    ),
                    _PrCell(
                      'Most reps',
                      '${report.mostRepsCount}${report.mostRepsWeightKg > 0 ? ' @ ${UnitConverter.formatWeight(report.mostRepsWeightKg, units)}' : ''}',
                    ),
                    _PrCell(
                      'Best e1RM',
                      report.bestE1rmKg > 0
                          ? UnitConverter.formatWeight(report.bestE1rmKg, units)
                          : '—',
                    ),
                    _PrCell(
                      'Best volume',
                      report.bestSessionVolumeKg > 0
                          ? '${(units == UnitSystem.imperial ? UnitConverter.kgToLb(report.bestSessionVolumeKg) : report.bestSessionVolumeKg).round()} ${units == UnitSystem.imperial ? 'lb' : 'kg'}'
                          : '—',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        SegmentedButton<_ExChartMetric>(
          segments: const [
            ButtonSegment(
              value: _ExChartMetric.weight,
              label: Text('Best weight'),
            ),
            ButtonSegment(value: _ExChartMetric.e1rm, label: Text('Est. 1RM')),
            ButtonSegment(value: _ExChartMetric.volume, label: Text('Volume')),
          ],
          selected: {_metric},
          onSelectionChanged: (s) => setState(() => _metric = s.first),
        ),
        const SizedBox(height: Gap.sm),
        Card(
          child: Padding(
            padding: Insets.card,
            child: SizedBox(
              height: 180,
              child: RepaintBoundary(
                child: Semantics(
                  label: 'Exercise progress chart',
                  value: '${report.points.length} sessions recorded',
                  child: ExcludeSemantics(
                    child: LineChart(
                      LineChartData(
                        minY: 0,
                        maxY: math.max(10, maxY * 1.15),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: colors.outlineVariant.withValues(alpha: 0.4),
                            strokeWidth: 1,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: const FlTitlesData(
                          topTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 40,
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            color: fit.accentText,
                            barWidth: 3,
                            isCurved: spots.length > 2,
                            dotData: const FlDotData(show: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        Text('Past sessions', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        ...report.points.reversed.map(
          (p) => Card(
            child: ListTile(
              dense: true,
              title: Text(
                DateFormat.yMMMd().format(p.date),
                style: text.titleMedium,
              ),
              subtitle: Text(
                p.completedSets
                    .map(
                      (s) => s.effectiveWeightKg > 0
                          ? '${UnitConverter.formatWeight(s.effectiveWeightKg, units)}×${s.reps}'
                          : '${s.reps} reps',
                    )
                    .join(' · '),
                style: text.bodyMedium,
              ),
              trailing: Text(
                p.bestE1rmKg > 0
                    ? 'e1RM ${UnitConverter.formatWeight(p.bestE1rmKg, units)}'
                    : '',
                style: text.labelLarge?.copyWith(color: fit.accentText),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PrCell extends StatelessWidget {
  const _PrCell(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.labelSmall),
        Text(
          value,
          style: context.text.titleMedium?.copyWith(
            color: context.fit.accentText,
          ),
        ),
      ],
    );
  }
}
