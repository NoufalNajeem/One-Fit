import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/fitness_models.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';
import '../utils/health_vitals_math.dart';
import 'heart_rate_chart.dart';

/// Sleep, heart rate and distance from a watch or band (through Health
/// Connect / Apple Health). Shows only values that really exist; with none,
/// an honest note on how to get them, plus [onConnect] if given.
class VitalsPanel extends StatelessWidget {
  const VitalsPanel({super.key, required this.vitals, this.onConnect});

  final HealthVitalsSnapshot? vitals;
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final v = vitals;
    final tiles = <Widget>[
      if (v?.sleepMinutes != null)
        _VitalTile(
          icon: LucideIcons.moon,
          color: fit.carbs,
          label: 'Sleep last night',
          value: HealthVitalsMath.formatSleep(v!.sleepMinutes!),
        ),
      if (v?.latestHeartRateBpm != null)
        _VitalTile(
          icon: LucideIcons.heartPulse,
          color: colors.error,
          label:
              'Measured ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(v!.latestHeartRateAt ?? v.updatedAt))}',
          value: '${v.latestHeartRateBpm} bpm',
        )
      else if (v?.avgHeartRateBpm != null)
        _VitalTile(
          icon: LucideIcons.heartPulse,
          color: colors.error,
          label: 'Average heart rate',
          value: '${v!.avgHeartRateBpm} bpm',
        ),
      if (v?.restingHeartRateBpm != null)
        _VitalTile(
          icon: LucideIcons.heart,
          color: colors.error,
          label: 'Resting heart rate',
          value: '${v!.restingHeartRateBpm} bpm',
        ),
      if (v?.healthDistanceKm != null)
        _VitalTile(
          icon: LucideIcons.route,
          color: fit.steps,
          label: 'Distance (watch/phone)',
          value: '${v!.healthDistanceKm!.toStringAsFixed(2)} km',
        ),
    ];

    if (tiles.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.watch, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: Gap.xs),
              Expanded(
                child: Text(
                  'No sleep or heart rate yet',
                  style: text.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.xxs),
          Text(
            'Wear a watch or band whose app saves to Health Connect '
            '(Android) or Apple Health, then sync. Fit One only shows '
            'numbers your devices really measured.',
            style: text.bodyMedium,
          ),
          if (onConnect != null) ...[
            const SizedBox(height: Gap.xs),
            TextButton.icon(
              onPressed: onConnect,
              icon: const Icon(LucideIcons.refreshCw, size: 16),
              label: const Text('Connect and sync'),
            ),
          ],
        ],
      );
    }

    final loc = MaterialLocalizations.of(context);
    final details = <String>[
      if (v!.heartRateReadings != null)
        'Heart rate today: ${v.heartRateReadings} '
            '${v.heartRateReadings == 1 ? 'reading' : 'readings'}'
            '${v.heartRateReadings! > 1 ? ', average ${v.avgHeartRateBpm}, range ${v.minHeartRateBpm} to ${v.maxHeartRateBpm} bpm' : ''}',
      if (v.sources.isNotEmpty) 'From ${v.sources.join(', ')}',
      'Checked ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(v.updatedAt))}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final twoUp = c.maxWidth >= 300;
            final w = twoUp ? (c.maxWidth - Gap.sm) / 2 : c.maxWidth;
            return Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [for (final t in tiles) SizedBox(width: w, child: t)],
            );
          },
        ),
        if (v.heartRateSeries.length >= 2) ...[
          const SizedBox(height: Gap.sm),
          Text('Heart rate today', style: text.titleSmall),
          const SizedBox(height: Gap.xs),
          HeartRateChart(series: v.heartRateSeries),
        ],
        const SizedBox(height: Gap.xs),
        Text(details.join(' · '), style: text.labelSmall),
        if (v.latestHeartRateAt != null &&
            v.updatedAt.difference(v.latestHeartRateAt!).inMinutes >= 15)
          Padding(
            padding: const EdgeInsets.only(top: Gap.xxs),
            child: Text(
              'Fit One checked Health Connect at '
              '${loc.formatTimeOfDay(TimeOfDay.fromDateTime(v.updatedAt))}; the '
              'newest heart rate there was measured at '
              '${loc.formatTimeOfDay(TimeOfDay.fromDateTime(v.latestHeartRateAt!))}'
              '${v.sources.isEmpty ? '' : ', so ${v.sources.first} has not sent newer readings yet'}. '
              'Opening the ${v.sources.isEmpty ? 'watch' : v.sources.first} app usually makes it send.',
              style: text.labelSmall,
            ),
          ),
      ],
    );
  }
}

class _VitalTile extends StatelessWidget {
  const _VitalTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    return Semantics(
      label: '$label: $value',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(Gap.sm),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(Radii.input),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: Gap.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: text.titleMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(label, style: text.labelSmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
