import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/sensor_health_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import 'settings_cards.dart';

Future<void> showHealthReportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const HealthReportSheet(),
  );
}

/// Shows, for each kind of data, what Health Connect / Apple Health actually
/// holds for the last 2 days and which app wrote it. Answers "is my watch
/// sending anything?" without guessing.
class HealthReportSheet extends StatefulWidget {
  const HealthReportSheet({super.key, this.load});

  /// Test hook; defaults to reading Health.
  final Future<List<HealthTypeReport>> Function()? load;

  @override
  State<HealthReportSheet> createState() => _HealthReportSheetState();
}

class _HealthReportSheetState extends State<HealthReportSheet> {
  late Future<List<HealthTypeReport>> _future = _load();

  Future<List<HealthTypeReport>> _load() =>
      (widget.load ?? SensorHealthService.instance.fetchHealthReport)();

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final loc = MaterialLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
        child: FutureBuilder<List<HealthTypeReport>>(
          future: _future,
          builder: (context, snap) {
            final rows = snap.data ?? const <HealthTypeReport>[];
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('What $healthName shares', style: text.headlineMedium),
                const SizedBox(height: Gap.xxs),
                Text(
                  'Records from the last 2 days. If a row says 0, your watch '
                  'app is not writing that data to $healthName yet.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: Gap.sm),
                if (snap.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.all(Gap.xl),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (rows.isEmpty)
                  Text(
                    '$healthName is not available on this device.',
                    style: text.bodyMedium,
                  )
                else
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final r in rows)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              r.problem != null
                                  ? LucideIcons.circleAlert
                                  : r.records > 0
                                  ? LucideIcons.circleCheck
                                  : LucideIcons.circleMinus,
                              color: r.problem != null
                                  ? colors.error
                                  : r.records > 0
                                  ? fit.success
                                  : colors.onSurfaceVariant,
                            ),
                            title: Text(r.label),
                            subtitle: Text(
                              r.problem ??
                                  (r.records == 0
                                      ? 'No records'
                                      : [
                                          '${r.records} ${r.records == 1 ? 'record' : 'records'}',
                                          if (r.latestValue != null)
                                            'latest ${r.latestValue}',
                                          if (r.latestAt != null)
                                            '${loc.formatShortMonthDay(r.latestAt!)} ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(r.latestAt!))}',
                                          if (r.sources.isNotEmpty)
                                            r.sources.join(', '),
                                        ].join(' · ')),
                              style: text.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: Gap.sm),
                Text(
                  'Missing data? In your watch app (for example Noise), turn '
                  'on $healthName sync for each type, sync the watch, then '
                  'open $healthName > App permissions > Fit One and allow '
                  'all. Some watch apps only send steps.',
                  style: text.labelSmall,
                ),
                const SizedBox(height: Gap.xs),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _future = _load()),
                    icon: const Icon(LucideIcons.refreshCw, size: 16),
                    label: const Text('Check again'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
