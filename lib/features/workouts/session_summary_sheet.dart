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
import '../../core/widgets/exercise_thumb.dart';
import 'move_guide.dart';

String _formatDurationSeconds(int totalSeconds) {
  final mins = totalSeconds ~/ 60;
  final secs = totalSeconds % 60;
  if (mins == 0) return '${secs}s';
  return '${mins}m ${secs}s';
}

/// Reusable finished session summary & editable history detail view.
Future<void> showSessionDetailSheet(
  BuildContext context, {
  required WidgetRef ref,
  required WorkoutSession session,
  required List<WorkoutSession> allSessions,
  required Map<String, String> exerciseNameById,
  bool allowEditHistory = true,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SessionSummaryDetailScreen(
        session: session,
        allSessions: allSessions,
        exerciseNameById: exerciseNameById,
        allowEditHistory: allowEditHistory,
      ),
    ),
  );
}

class SessionSummaryDetailScreen extends ConsumerStatefulWidget {
  const SessionSummaryDetailScreen({
    super.key,
    required this.session,
    required this.allSessions,
    required this.exerciseNameById,
    this.allowEditHistory = true,
    this.suggestedStretches = const [],
  });

  /// Shown right after finishing: stretches to cool down with (a
  /// suggestion, not part of the workout).
  final List<Exercise> suggestedStretches;

  final WorkoutSession session;
  final List<WorkoutSession> allSessions;
  final Map<String, String> exerciseNameById;
  final bool allowEditHistory;

  @override
  ConsumerState<SessionSummaryDetailScreen> createState() =>
      _SessionSummaryDetailScreenState();
}

class _SessionSummaryDetailScreenState
    extends ConsumerState<SessionSummaryDetailScreen> {
  late WorkoutSession _session;

  /// The stretch suggestion was skipped.
  bool _stretchSkipped = false;

  /// Exercise breakdown cards that are open (by exercise name). All start
  /// folded to one line each, so a long workout stays short.
  final Set<String> _open = {};

  @override
  void initState() {
    super.initState();
    _session = widget.session;
  }

  Future<void> _editSet(WorkoutSetLog target) async {
    final unitSystem = ref.read(userProfileProvider).unitSystem;
    final displayWeight = target.weightKg == null
        ? ''
        : (unitSystem == UnitSystem.imperial
                  ? UnitConverter.kgToLb(target.weightKg!)
                  : target.weightKg!)
              .toStringAsFixed(1);
    final wCtrl = TextEditingController(text: displayWeight);
    final rCtrl = TextEditingController(text: '${target.reps}');

    final updated = await showDialog<WorkoutSetLog>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text('Edit set ${target.setIndex + 1}'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: wCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText:
                      'Weight (${unitSystem == UnitSystem.imperial ? 'lb' : 'kg'})',
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: rCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: target.isTimed ? 'Seconds' : 'Reps',
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final rawW = double.tryParse(wCtrl.text.trim());
              final nextKg = rawW == null
                  ? null
                  : (unitSystem == UnitSystem.imperial
                        ? UnitConverter.lbToKg(rawW)
                        : rawW);
              final nextReps = (int.tryParse(rCtrl.text.trim()) ?? target.reps)
                  .clamp(0, 999);
              Navigator.pop(
                dlgCtx,
                target.copyWith(
                  weightKg: nextKg,
                  clearWeight: nextKg == null,
                  reps: nextReps,
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    wCtrl.dispose();
    rCtrl.dispose();

    if (updated == null) return;
    final nextLogs = _session.setLogs.map((s) {
      if (s.exerciseId == updated.exerciseId &&
          s.setIndex == updated.setIndex) {
        return updated;
      }
      return s;
    }).toList();
    setState(() => _session = _session.copyWith(setLogs: nextLogs));
    await ref.read(workoutSessionsProvider.notifier).saveSession(_session);
  }

  Future<void> _deleteSession() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Text('Delete workout session?'),
        content: const Text('This removes the logged sets from your history.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx, true),
            child: Text('Delete', style: TextStyle(color: dlgCtx.colors.error)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await ref
        .read(workoutSessionsProvider.notifier)
        .discardSession(_session.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final units = ref.watch(userProfileProvider).unitSystem;
    final numFmt = NumberFormat.decimalPattern();

    final summary = WorkoutAnalytics.computeSessionSummary(
      session: _session,
      allSessions: widget.allSessions,
      exerciseNameById: widget.exerciseNameById,
    );

    final volText = units == UnitSystem.imperial
        ? '${numFmt.format(UnitConverter.kgToLb(summary.totalVolumeKg).round())} lb'
        : '${numFmt.format(summary.totalVolumeKg.round())} kg';

    return Scaffold(
      appBar: AppBar(
        title: Text(_session.dayLabel ?? _session.routineName),
        actions: [
          if (widget.allowEditHistory)
            IconButton(
              tooltip: 'Delete session',
              onPressed: _deleteSession,
              icon: Icon(LucideIcons.trash2, color: colors.error),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.xxl),
        children: [
          Text(
            DateFormat.yMMMEd().add_jm().format(_session.startedAt),
            style: text.bodyMedium,
          ),
          const SizedBox(height: Gap.sm),
          if (widget.suggestedStretches.isNotEmpty && !_stretchSkipped) ...[
            _StretchSuggestion(
              stretches: widget.suggestedStretches,
              onSkip: () => setState(() => _stretchSkipped = true),
            ),
            const SizedBox(height: Gap.sm),
          ],
          Card(
            child: Padding(
              padding: Insets.card,
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _SummaryStat(
                        'Duration',
                        _formatDurationSeconds(summary.durationSeconds),
                      ),
                      _SummaryStat(
                        'Active / Rest',
                        '${_formatDurationSeconds(summary.activeSeconds)} / ${_formatDurationSeconds(summary.restSeconds)}',
                      ),
                      _SummaryStat(
                        'Calories',
                        '~${numFmt.format(_session.estimatedCalories)} kcal',
                        highlight: fit.calories,
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Calories are an estimate (above resting), from your body details, sets, reps and time.',
                      style: text.labelSmall,
                    ),
                  ),
                  const Divider(height: Gap.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _SummaryStat('Exercises', '${summary.exerciseCount}'),
                      _SummaryStat('Sets', '${summary.completedSets}'),
                      _SummaryStat('Total reps', '${summary.totalReps}'),
                      _SummaryStat(
                        'Volume',
                        volText,
                        highlight: fit.accentText,
                      ),
                    ],
                  ),
                  if (_session.avgHeartRateBpm != null) ...[
                    const Divider(height: Gap.lg),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _SummaryStat(
                          'Avg heart rate',
                          '${_session.avgHeartRateBpm} bpm',
                          highlight: context.colors.error,
                        ),
                        if (_session.maxHeartRateBpm != null)
                          _SummaryStat(
                            'Peak heart rate',
                            '${_session.maxHeartRateBpm} bpm',
                            highlight: context.colors.error,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (summary.prs.isNotEmpty) ...[
            const SizedBox(height: Gap.md),
            Text('Personal records', style: text.titleMedium),
            const SizedBox(height: Gap.xs),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: summary.prs.map((pr) {
                final badgeValue = pr.label == 'Best volume'
                    ? '${pr.weightKg.round()} kg vol'
                    : '${UnitConverter.formatWeight(pr.weightKg, units)} × ${pr.reps}';
                return Chip(
                  avatar: Icon(
                    LucideIcons.trophy,
                    size: 16,
                    color: fit.accentText,
                  ),
                  label: Text('${pr.label}: ${pr.exerciseName} $badgeValue'),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: Text('Exercise breakdown', style: text.titleMedium),
              ),
              TextButton(
                onPressed: () => setState(() {
                  final names = summary.exerciseTables.map(
                    (t) => t.exerciseName,
                  );
                  if (_open.length >= summary.exerciseTables.length) {
                    _open.clear();
                  } else {
                    _open.addAll(names);
                  }
                }),
                child: Text(
                  _open.length >= summary.exerciseTables.length
                      ? 'Hide all sets'
                      : 'Show all sets',
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.xs),
          ...summary.exerciseTables.map((table) {
            final open = _open.contains(table.exerciseName);
            final done = table.sets.where((s) => s.completed).length;
            return Padding(
              padding: const EdgeInsets.only(bottom: Gap.xs),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => setState(() {
                        if (open) {
                          _open.remove(table.exerciseName);
                        } else {
                          _open.add(table.exerciseName);
                        }
                      }),
                      child: Padding(
                        padding: Insets.card,
                        child: Row(
                          children: [
                            Icon(
                              done == 0
                                  ? LucideIcons.circle
                                  : LucideIcons.circleCheck,
                              size: 18,
                              color: done == 0
                                  ? colors.onSurfaceVariant
                                  : fit.steps,
                            ),
                            const SizedBox(width: Gap.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    table.exerciseName,
                                    style: text.titleMedium,
                                  ),
                                  Text(
                                    done == 0
                                        ? 'Not done'
                                        : '$done of ${table.sets.length} '
                                              'sets · ${table.totalReps} reps'
                                              '${table.volumeKg > 0 ? ' · ${table.volumeKg.round()} kg' : ''}',
                                    style: text.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              open
                                  ? LucideIcons.chevronUp
                                  : LucideIcons.chevronDown,
                              size: 20,
                              color: colors.onSurfaceVariant,
                              semanticLabel: open ? 'Hide sets' : 'Show sets',
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (open)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Gap.md,
                          0,
                          Gap.md,
                          Gap.sm,
                        ),
                        child: Column(
                          children: [
                            const Divider(height: Gap.sm),
                            ...table.sets.map((s) {
                              final wStr =
                                  s.weightKg == null || s.effectiveWeightKg == 0
                                  ? 'Bodyweight'
                                  : UnitConverter.formatWeight(
                                      s.effectiveWeightKg,
                                      units,
                                    );
                              final repUnit = s.isTimed ? 's' : 'reps';
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  s.completed
                                      ? LucideIcons.circleCheck
                                      : LucideIcons.circle,
                                  size: 18,
                                  color: s.completed
                                      ? fit.steps
                                      : colors.onSurfaceVariant,
                                ),
                                title: Text(
                                  'Set ${s.setIndex + 1} (${s.setType.label}): $wStr × ${s.reps} $repUnit',
                                  style: text.bodyLarge,
                                ),
                                subtitle:
                                    s.rpe != null || s.actualRestSeconds != null
                                    ? Text(
                                        [
                                          if (s.rpe != null) 'RPE ${s.rpe}',
                                          if (s.actualRestSeconds != null)
                                            'Rest ${s.actualRestSeconds}s',
                                        ].join(' · '),
                                        style: text.bodyMedium,
                                      )
                                    : null,
                                trailing: widget.allowEditHistory
                                    ? IconButton(
                                        tooltip: 'Edit set',
                                        onPressed: () => _editSet(s),
                                        icon: const Icon(
                                          LucideIcons.pencil,
                                          size: 16,
                                        ),
                                      )
                                    : null,
                              );
                            }),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: Gap.md),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat(this.label, this.value, {this.highlight});

  final String label;
  final String value;
  final Color? highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.text.labelSmall),
        const SizedBox(height: Gap.xxs),
        Text(
          value,
          style: context.text.titleMedium?.copyWith(color: highlight),
        ),
      ],
    );
  }
}

/// "Cool down with a stretch": the stretches picked for the muscles just
/// trained, with how long to hold each.
class _StretchSuggestion extends StatelessWidget {
  const _StretchSuggestion({required this.stretches, required this.onSkip});

  final List<Exercise> stretches;

  /// Hides the suggestion.
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final total = stretches.fold<int>(
      0,
      (s, e) => s + (e.restSeconds > 0 ? e.restSeconds : 30),
    );
    final minutes = (total / 60).ceil();
    void open() => StretchListPage.open(context, stretches);
    return Card(
      child: InkWell(
        borderRadius: Radii.cardBorder,
        onTap: open,
        child: Padding(
          padding: Insets.card,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.wind, color: fit.water),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text(
                      'Suggested: stretch for about $minutes min',
                      style: text.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xxs),
              Text(
                'Stretching the muscles you just trained helps you cool down '
                'and feel less stiff tomorrow.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: Gap.xs),
              for (final e in stretches)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
                  child: Row(
                    children: [
                      ExerciseThumb(exercise: e, size: 40),
                      const SizedBox(width: Gap.sm),
                      Expanded(child: Text(e.name, style: text.bodyLarge)),
                      const SizedBox(width: Gap.sm),
                      Text(
                        '${e.restSeconds > 0 ? e.restSeconds : 30} s',
                        style: text.labelLarge?.copyWith(color: fit.accentText),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: Gap.xs),
              Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: open,
                    icon: const Icon(LucideIcons.play, size: 16),
                    label: const Text('Start stretching'),
                  ),
                  const SizedBox(width: Gap.xs),
                  TextButton(onPressed: onSkip, child: const Text('Skip')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
