import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../theme/app_tokens.dart';

/// Today's heart rate as a line (5-minute averages), from midnight to now.
/// Gaps longer than 30 minutes (watch off, not synced) break the line so it
/// never draws readings that do not exist.
class HeartRateChart extends StatelessWidget {
  const HeartRateChart({super.key, required this.series, this.height = 160});

  final List<(DateTime, int)> series;
  final double height;

  static double _hours(DateTime t) => t.hour + t.minute / 60;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final line = colors.error;
    if (series.length < 2) {
      return const SizedBox.shrink();
    }
    final bpms = [for (final p in series) p.$2];
    final minY = (bpms.reduce(math.min) - 10).clamp(30, 220).toDouble();
    final maxY = (bpms.reduce(math.max) + 10).clamp(60, 230).toDouble();

    // Split into segments wherever readings are more than 30 min apart.
    final segments = <List<FlSpot>>[[]];
    for (var i = 0; i < series.length; i++) {
      if (i > 0 && series[i].$1.difference(series[i - 1].$1).inMinutes > 30) {
        segments.add([]);
      }
      segments.last.add(FlSpot(_hours(series[i].$1), series[i].$2.toDouble()));
    }
    final last = series.last;
    final endX = math.max(_hours(last.$1), 1.0);

    return Semantics(
      label: 'Heart rate today',
      value:
          'From ${bpms.reduce(math.min)} to ${bpms.reduce(math.max)} beats per minute, latest ${last.$2}',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox(
            height: height,
            child: LineChart(
              duration: motionDuration(context, Motion.medium),
              LineChartData(
                minX: 0,
                // A whole hour, so the last axis label is not drawn twice.
                maxX: math.max(endX.ceilToDouble(), 6),
                minY: minY,
                maxY: maxY,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 20,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: colors.outlineVariant,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => colors.surfaceContainerHigh,
                    getTooltipItems: (spots) => [
                      for (final s in spots)
                        LineTooltipItem(
                          '${s.y.round()} bpm\n${s.x.floor()}:${((s.x % 1) * 60).round().toString().padLeft(2, '0')}',
                          text.labelSmall!,
                        ),
                    ],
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
                      reservedSize: 32,
                      interval: 20,
                      getTitlesWidget: (v, meta) =>
                          v == meta.min || v == meta.max
                          ? const SizedBox.shrink()
                          : Text(v.toStringAsFixed(0), style: text.labelSmall),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      interval: 6,
                      getTitlesWidget: (v, _) {
                        // Only 12 AM, 6 AM, 12 PM, 6 PM (no extra edge label).
                        if (v % 6 != 0) return const SizedBox.shrink();
                        final h = v.round();
                        final label = h == 0
                            ? '12 AM'
                            : h == 12
                            ? '12 PM'
                            : h < 12
                            ? '$h AM'
                            : '${h - 12} PM';
                        return Text(label, style: text.labelSmall);
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  for (final seg in segments)
                    LineChartBarData(
                      spots: seg,
                      isCurved: true,
                      curveSmoothness: 0.2,
                      preventCurveOverShooting: true,
                      color: line,
                      barWidth: 2,
                      dotData: FlDotData(
                        show: seg.length == 1,
                        getDotPainter: (_, _, _, _) =>
                            FlDotCirclePainter(radius: 2.5, color: line),
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: line.withValues(alpha: 0.08),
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
