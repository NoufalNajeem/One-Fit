import '../../core/utils/exercise_search.dart';
import '../../core/widgets/name_field.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/workout_analytics.dart';
import 'custom_split_page.dart';
import '../../core/widgets/undo_snack_bar.dart';

Future<void> showStarterSplitPickerSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final splits = WorkoutAnalytics.starterSplitTemplates();
  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetCtx) {
      final text = sheetCtx.text;
      final fit = sheetCtx.fit;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Starter weekly splits', style: text.headlineMedium),
              const SizedBox(height: Gap.xxs),
              Text(
                'Loads a full Mon–Sun plan you can customize anytime.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: Gap.md),
              // Your own split: a focus for each day.
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.xs),
                child: Card(
                  color: fit.accentText.withValues(alpha: 0.10),
                  child: ListTile(
                    contentPadding: Insets.card,
                    leading: Icon(
                      LucideIcons.slidersHorizontal,
                      color: fit.accentText,
                    ),
                    title: Text(
                      'Build your own split',
                      style: text.titleMedium,
                    ),
                    subtitle: Text(
                      'Pick what you train on each day of the week',
                      style: text.bodyMedium,
                    ),
                    trailing: FilledButton(
                      onPressed: () async {
                        Navigator.pop(sheetCtx);
                        final saved = await showCustomSplitPage(context);
                        if (saved == true && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            fitSnackBar(
                              content: Text(
                                'Custom split saved. Tap a day to change its exercises.',
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('Create'),
                    ),
                  ),
                ),
              ),
              ...splits.map(
                (split) => Padding(
                  padding: const EdgeInsets.only(bottom: Gap.xs),
                  child: Card(
                    child: ListTile(
                      contentPadding: Insets.card,
                      leading: Icon(
                        LucideIcons.calendarDays,
                        color: fit.accentText,
                      ),
                      title: Text(split.name, style: text.titleMedium),
                      subtitle: Text(split.subtitle, style: text.bodyMedium),
                      trailing: FilledButton.tonal(
                        onPressed: () async {
                          await ref
                              .read(routinesProvider.notifier)
                              .applySplitTemplate(split);
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              fitSnackBar(
                                content: Text('Applied ${split.name} split'),
                              ),
                            );
                          }
                        },
                        child: const Text('Apply'),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> showDayPlanEditorSheet(
  BuildContext context, {
  required WidgetRef ref,
  required int weekday,
  required List<Exercise> allExercises,
}) async {
  final weekly = ref.read(weeklyDayPlansProvider);
  final existing = weekly[weekday - 1];
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _DayPlanEditorScreen(
        weekday: weekday,
        initialPlan: existing,
        weeklyPlans: weekly,
        allExercises: allExercises,
      ),
    ),
  );
}

class _DayPlanEditorScreen extends ConsumerStatefulWidget {
  const _DayPlanEditorScreen({
    required this.weekday,
    required this.initialPlan,
    required this.weeklyPlans,
    required this.allExercises,
  });

  final int weekday;
  final WorkoutRoutine initialPlan;
  final List<WorkoutRoutine> weeklyPlans;
  final List<Exercise> allExercises;

  @override
  ConsumerState<_DayPlanEditorScreen> createState() =>
      _DayPlanEditorScreenState();
}

class _DayPlanEditorScreenState extends ConsumerState<_DayPlanEditorScreen> {
  late TextEditingController _labelCtrl;
  late bool _isRestDay;
  late List<PlannedExercise> _planned;
  late Map<String, Exercise> _byId;

  @override
  void initState() {
    super.initState();
    _isRestDay = widget.initialPlan.isRestDay;
    _labelCtrl = TextEditingController(
      text: widget.initialPlan.isRestDay ? '' : widget.initialPlan.displayLabel,
    );
    _planned = List<PlannedExercise>.from(
      widget.initialPlan.effectivePlannedExercises,
    );
    _byId = {for (final e in widget.allExercises) e.id: e};
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndClose() async {
    final label = _labelCtrl.text.trim().isEmpty
        ? 'Workout'
        : _labelCtrl.text.trim();
    await ref
        .read(routinesProvider.notifier)
        .saveDayPlan(
          weekday: widget.weekday,
          dayLabel: label,
          isRestDay: _isRestDay,
          plannedExercises: _planned,
        );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickExercises() async {
    var search = '';
    MuscleGroup? muscleFilter;
    final available = widget.allExercises
        .where((e) => e.category.isPlannable)
        .toList();
    final selected = _planned.map((e) => e.exerciseId).toSet();

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Builder(
              builder: (ctx) {
                final filtered = ExerciseSearch.filter(
                  available
                      .where(
                        (e) =>
                            muscleFilter == null ||
                            e.muscleGroup == muscleFilter,
                      )
                      .toList(),
                  search,
                );

                return DraggableScrollableSheet(
                  expand: false,
                  initialChildSize: 0.85,
                  maxChildSize: 0.95,
                  builder: (_, scrollCtrl) => Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Gap.lg,
                      0,
                      Gap.lg,
                      Gap.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Add exercises', style: ctx.text.headlineMedium),
                        const SizedBox(height: Gap.xs),
                        TextField(
                          decoration: const InputDecoration(
                            hintText: 'Search by name or muscle...',
                            prefixIcon: Icon(LucideIcons.search),
                          ),
                          onChanged: (v) => setSheetState(() => search = v),
                        ),
                        const SizedBox(height: Gap.xs),
                        SizedBox(
                          height: 40,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              ChoiceChip(
                                label: const Text('All'),
                                selected: muscleFilter == null,
                                onSelected: (_) =>
                                    setSheetState(() => muscleFilter = null),
                              ),
                              const SizedBox(width: Gap.xs),
                              ...MuscleGroup.values.map(
                                (m) => Padding(
                                  padding: const EdgeInsets.only(right: Gap.xs),
                                  child: ChoiceChip(
                                    label: Text(m.label),
                                    selected: muscleFilter == m,
                                    onSelected: (_) => setSheetState(
                                      () => muscleFilter = muscleFilter == m
                                          ? null
                                          : m,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: Gap.xs),
                        Expanded(
                          child: ListView.builder(
                            controller: scrollCtrl,
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final ex = filtered[i];
                              final checked = selected.contains(ex.id);
                              return CheckboxListTile(
                                value: checked,
                                title: Text(ex.name),
                                subtitle: Text(
                                  '${ex.muscleGroup.label} · ${ex.defaultSets}x${ex.defaultReps}',
                                ),
                                onChanged: (v) {
                                  setSheetState(() {
                                    if (v == true) {
                                      selected.add(ex.id);
                                    } else {
                                      selected.remove(ex.id);
                                    }
                                  });
                                },
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: Gap.sm),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () {
                              setState(() {
                                _planned = _planned
                                    .where(
                                      (p) => selected.contains(p.exerciseId),
                                    )
                                    .toList();
                                for (final id in selected) {
                                  if (!_planned.any(
                                    (p) => p.exerciseId == id,
                                  )) {
                                    final ex = _byId[id];
                                    final minR =
                                        int.tryParse(
                                          RegExp(r'\d+')
                                                  .firstMatch(
                                                    ex?.defaultReps ?? '8',
                                                  )
                                                  ?.group(0) ??
                                              '8',
                                        ) ??
                                        8;
                                    _planned.add(
                                      PlannedExercise(
                                        exerciseId: id,
                                        targetSets: ex?.defaultSets ?? 3,
                                        targetRepsMin: minR,
                                        targetRepsMax: minR + 2,
                                        restSeconds: ex?.restSeconds ?? 90,
                                      ),
                                    );
                                  }
                                }
                                if (_planned.isNotEmpty) _isRestDay = false;
                              });
                              Navigator.pop(sheetCtx);
                            },
                            child: Text('Done (${selected.length} selected)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _copyFromDay() async {
    final others = widget.weeklyPlans
        .where((p) => (p.weekdays.firstOrNull ?? 0) != widget.weekday)
        .toList();
    final chosen = await showDialog<WorkoutRoutine>(
      context: context,
      builder: (dlgCtx) => SimpleDialog(
        title: const Text('Copy from another day'),
        children: others.map((p) {
          final wd = p.weekdays.firstOrNull ?? 1;
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(dlgCtx, p),
            child: Text(
              '${WorkoutAnalytics.weekdayShortNames[wd - 1]}: ${p.isRestDay ? 'Rest day' : p.displayLabel} (${p.effectiveExerciseIds.length} ex)',
            ),
          );
        }).toList(),
      ),
    );
    if (chosen == null) return;
    setState(() {
      _isRestDay = chosen.isRestDay;
      _labelCtrl.text = chosen.isRestDay ? '' : chosen.displayLabel;
      _planned = List<PlannedExercise>.from(chosen.effectivePlannedExercises);
    });
  }

  Future<void> _duplicateToDay() async {
    final targetWd = await showDialog<int>(
      context: context,
      builder: (dlgCtx) => SimpleDialog(
        title: const Text('Duplicate this day to...'),
        children: List.generate(7, (idx) {
          final wd = idx + 1;
          if (wd == widget.weekday) return const SizedBox.shrink();
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(dlgCtx, wd),
            child: Text(WorkoutAnalytics.weekdayNames[idx]),
          );
        }),
      ),
    );
    if (targetWd == null) return;
    final label = _labelCtrl.text.trim().isEmpty
        ? 'Workout'
        : _labelCtrl.text.trim();
    await ref
        .read(routinesProvider.notifier)
        .saveDayPlan(
          weekday: targetWd,
          dayLabel: label,
          isRestDay: _isRestDay,
          plannedExercises: _planned,
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        fitSnackBar(
          content: Text(
            'Duplicated to ${WorkoutAnalytics.weekdayNames[targetWd - 1]}',
          ),
        ),
      );
    }
  }

  Future<void> _editTargets(int index) async {
    final current = _planned[index];
    var sets = current.targetSets;
    var minReps = current.targetRepsMin;
    var maxReps = current.targetRepsMax;
    var restSec = current.restSeconds;

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final text = ctx.text;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _byId[current.exerciseId]?.name ?? current.exerciseId,
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: Gap.md),
                  _TargetStepperRow(
                    label: 'Sets',
                    valueText: '$sets',
                    onMinus: sets > 1
                        ? () => setSheetState(() => sets--)
                        : null,
                    onPlus: sets < 10
                        ? () => setSheetState(() => sets++)
                        : null,
                  ),
                  _TargetStepperRow(
                    label: 'Min reps / s',
                    valueText: '$minReps',
                    onMinus: minReps > 1
                        ? () => setSheetState(() {
                            minReps--;
                            if (maxReps < minReps) maxReps = minReps;
                          })
                        : null,
                    onPlus: minReps < 60
                        ? () => setSheetState(() {
                            minReps++;
                            if (maxReps < minReps) maxReps = minReps;
                          })
                        : null,
                  ),
                  _TargetStepperRow(
                    label: 'Max reps / s',
                    valueText: '$maxReps',
                    onMinus: maxReps > minReps
                        ? () => setSheetState(() => maxReps--)
                        : null,
                    onPlus: maxReps < 120
                        ? () => setSheetState(() => maxReps++)
                        : null,
                  ),
                  _TargetStepperRow(
                    label: 'Rest',
                    valueText: '${restSec}s',
                    onMinus: restSec > 15
                        ? () => setSheetState(() => restSec -= 15)
                        : null,
                    onPlus: restSec < 300
                        ? () => setSheetState(() => restSec += 15)
                        : null,
                  ),
                  const SizedBox(height: Gap.md),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        setState(() {
                          _planned[index] = current.copyWith(
                            targetSets: sets,
                            targetRepsMin: minReps,
                            targetRepsMax: maxReps,
                            restSeconds: restSec,
                          );
                        });
                        Navigator.pop(sheetCtx);
                      },
                      child: const Text('Save exercise targets'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dayName = WorkoutAnalytics.weekdayNames[widget.weekday - 1];
    final text = context.text;
    final fit = context.fit;

    return Scaffold(
      appBar: AppBar(
        title: Text('$dayName plan'),
        actions: [
          FilledButton(onPressed: _saveAndClose, child: const Text('Save')),
          const SizedBox(width: Gap.sm),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.xxl),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Rest day'),
            subtitle: const Text('Mark this weekday as recovery'),
            value: _isRestDay,
            onChanged: (v) => setState(() => _isRestDay = v),
          ),
          if (!_isRestDay) ...[
            NameField(
              controller: _labelCtrl,
              label: 'Day label',
              hint: 'e.g. Chest + Pull, Push, Legs + Abs',
            ),
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              children: [
                ActionChip(
                  avatar: const Icon(LucideIcons.copy, size: 14),
                  label: const Text('Copy from another day'),
                  onPressed: _copyFromDay,
                ),
                ActionChip(
                  avatar: const Icon(LucideIcons.copyPlus, size: 14),
                  label: const Text('Duplicate day'),
                  onPressed: _duplicateToDay,
                ),
              ],
            ),
            const SizedBox(height: Gap.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Exercises (${_planned.length})', style: text.titleMedium),
                FilledButton.tonalIcon(
                  onPressed: _pickExercises,
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('Add exercises'),
                ),
              ],
            ),
            const SizedBox(height: Gap.xs),
            if (_planned.isEmpty)
              Card(
                child: Padding(
                  padding: Insets.card,
                  child: Text(
                    'No exercises added yet. Tap Add exercises to build this day.',
                    style: text.bodyMedium,
                  ),
                ),
              )
            else
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _planned.length,
                onReorderItem: (oldIndex, newIndex) {
                  setState(() {
                    final item = _planned.removeAt(oldIndex);
                    _planned.insert(newIndex, item);
                  });
                },
                itemBuilder: (_, idx) {
                  final p = _planned[idx];
                  final ex = _byId[p.exerciseId];
                  return Card(
                    key: ValueKey('${p.exerciseId}_$idx'),
                    margin: const EdgeInsets.only(bottom: Gap.xs),
                    child: ListTile(
                      leading: const Icon(LucideIcons.gripVertical, size: 18),
                      title: Text(
                        ex?.name ?? p.exerciseId,
                        style: text.titleMedium,
                      ),
                      subtitle: Text(
                        '${p.targetSets} sets × ${p.formattedReps} · ${p.restSeconds}s rest',
                        style: text.bodyMedium?.copyWith(color: fit.accentText),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Edit targets',
                            onPressed: () => _editTargets(idx),
                            icon: const Icon(
                              LucideIcons.slidersHorizontal,
                              size: 18,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove exercise',
                            onPressed: () =>
                                setState(() => _planned.removeAt(idx)),
                            icon: const Icon(LucideIcons.trash2, size: 18),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _TargetStepperRow extends StatelessWidget {
  const _TargetStepperRow({
    required this.label,
    required this.valueText,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final String valueText;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: context.text.bodyLarge)),
        IconButton(
          onPressed: onMinus,
          icon: const Icon(LucideIcons.minus, size: 18),
        ),
        SizedBox(
          width: 64,
          child: Text(
            valueText,
            textAlign: TextAlign.center,
            style: context.text.titleMedium,
          ),
        ),
        IconButton(
          onPressed: onPlus,
          icon: const Icon(LucideIcons.plus, size: 18),
        ),
      ],
    );
  }
}
