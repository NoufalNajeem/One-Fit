import '../../core/widgets/name_field.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/haptics.dart';

/// Type of exercise offered when creating one.
enum _Kind {
  gym('Gym', WorkoutCategory.gym),
  home('Home', WorkoutCategory.home),
  cardio('Cardio', WorkoutCategory.cardio),
  stretch('Stretch', WorkoutCategory.cooldown);

  const _Kind(this.label, this.category);
  final String label;
  final WorkoutCategory category;
}

/// Opens the "Create exercise" sheet. Returns the saved exercise, or null.
Future<Exercise?> showCreateExerciseSheet(BuildContext context) {
  return showModalBottomSheet<Exercise>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _CreateExerciseSheet(),
  );
}

class _CreateExerciseSheet extends ConsumerStatefulWidget {
  const _CreateExerciseSheet();

  @override
  ConsumerState<_CreateExerciseSheet> createState() =>
      _CreateExerciseSheetState();
}

class _CreateExerciseSheetState extends ConsumerState<_CreateExerciseSheet> {
  final _name = TextEditingController();
  final _equipment = TextEditingController();
  final _notes = TextEditingController();
  _Kind _kind = _Kind.gym;
  MuscleGroup _muscle = MuscleGroup.chest;
  bool _timed = false;
  int _sets = 3;
  int _reps = 10;
  int _seconds = 30;
  int _rest = 90;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _equipment.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _isTimed =>
      _timed || _kind == _Kind.cardio || _kind == _Kind.stretch;

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    Haptics.light();
    setState(() => _saving = true);
    final timed = _isTimed;
    final minutes = _kind == _Kind.cardio;
    final exercise = Exercise(
      id: 'custom_ex_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      category: _kind.category,
      muscleGroup: _kind == _Kind.cardio ? MuscleGroup.fullBody : _muscle,
      difficulty: DifficultyLevel.beginner,
      equipment: _equipment.text.trim().isEmpty
          ? (_kind == _Kind.gym ? 'Gym' : 'Body only')
          : _equipment.text.trim(),
      defaultSets: timed && minutes ? 1 : _sets,
      defaultReps: timed
          ? (minutes
                ? '${(_seconds / 60).round().clamp(1, 180)} min'
                : '$_seconds sec')
          : '$_reps reps',
      restSeconds: _rest,
      instructions: _notes.text.trim().isEmpty
          ? const []
          : [_notes.text.trim()],
    );
    await ref.read(customExercisesProvider.notifier).add(exercise);
    if (mounted) Navigator.of(context).pop(exercise);
  }

  Widget _stepper(
    String label,
    String value,
    VoidCallback? onMinus,
    VoidCallback? onPlus,
  ) {
    return Row(
      children: [
        Expanded(child: Text(label, style: context.text.titleMedium)),
        IconButton.filledTonal(
          tooltip: 'Decrease $label',
          onPressed: onMinus,
          icon: const Icon(LucideIcons.minus),
        ),
        SizedBox(
          width: 64,
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: context.text.titleMedium,
          ),
        ),
        IconButton.filledTonal(
          tooltip: 'Increase $label',
          onPressed: onPlus,
          icon: const Icon(LucideIcons.plus),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final timed = _isTimed;
    final cardio = _kind == _Kind.cardio;
    // The Save button stays pinned below the scrolling form, so it is always
    // reachable (also with the keyboard open).
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.sm),
                children: [
                  Text('Create exercise', style: text.headlineMedium),
                  const SizedBox(height: Gap.sm),
                  NameField(
                    controller: _name,
                    label: 'Exercise name',
                    hint: 'Cable crossover',
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: Gap.md),
                  Text('Type', style: text.titleMedium),
                  const SizedBox(height: Gap.xs),
                  Wrap(
                    spacing: Gap.xs,
                    runSpacing: Gap.xs,
                    children: [
                      for (final k in _Kind.values)
                        ChoiceChip(
                          label: Text(k.label),
                          selected: _kind == k,
                          onSelected: (_) => setState(() => _kind = k),
                        ),
                    ],
                  ),
                  if (!cardio) ...[
                    const SizedBox(height: Gap.md),
                    Text('Main muscle', style: text.titleMedium),
                    const SizedBox(height: Gap.xs),
                    Wrap(
                      spacing: Gap.xs,
                      runSpacing: Gap.xs,
                      children: [
                        for (final m in MuscleGroup.values)
                          ChoiceChip(
                            label: Text(m.label),
                            selected: _muscle == m,
                            onSelected: (_) => setState(() => _muscle = m),
                          ),
                      ],
                    ),
                  ],
                  if (_kind == _Kind.gym || _kind == _Kind.home) ...[
                    const SizedBox(height: Gap.md),
                    Text('Counted in', style: text.titleMedium),
                    const SizedBox(height: Gap.xs),
                    Wrap(
                      spacing: Gap.xs,
                      children: [
                        ChoiceChip(
                          label: const Text('Reps'),
                          selected: !_timed,
                          onSelected: (_) => setState(() => _timed = false),
                        ),
                        ChoiceChip(
                          label: const Text('Time'),
                          selected: _timed,
                          onSelected: (_) => setState(() => _timed = true),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: Gap.md),
                  if (!cardio)
                    _stepper(
                      'Sets',
                      '$_sets',
                      _sets > 1 ? () => setState(() => _sets--) : null,
                      _sets < 10 ? () => setState(() => _sets++) : null,
                    ),
                  if (timed)
                    _stepper(
                      cardio ? 'Minutes' : 'Seconds',
                      cardio ? '${(_seconds / 60).round()}' : '$_seconds',
                      _seconds > (cardio ? 60 : 10)
                          ? () => setState(() => _seconds -= cardio ? 60 : 5)
                          : null,
                      _seconds < (cardio ? 10800 : 600)
                          ? () => setState(() => _seconds += cardio ? 60 : 5)
                          : null,
                    )
                  else
                    _stepper(
                      'Reps',
                      '$_reps',
                      _reps > 1 ? () => setState(() => _reps--) : null,
                      _reps < 50 ? () => setState(() => _reps++) : null,
                    ),
                  if (!cardio) ...[
                    const SizedBox(height: Gap.xs),
                    Text('Rest between sets', style: text.titleMedium),
                    const SizedBox(height: Gap.xs),
                    Wrap(
                      spacing: Gap.xs,
                      children: [
                        for (final r in [30, 60, 90, 120, 180])
                          ChoiceChip(
                            label: Text('${r}s'),
                            selected: _rest == r,
                            onSelected: (_) => setState(() => _rest = r),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: Gap.md),
                  TextField(
                    controller: _equipment,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Equipment (optional)',
                      hintText: 'Cable machine',
                    ),
                  ),
                  const SizedBox(height: Gap.sm),
                  TextField(
                    controller: _notes,
                    maxLines: 2,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Notes or how to do it (optional)',
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.lg,
                Gap.xs,
                Gap.lg,
                Gap.sm,
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _name.text.trim().isEmpty || _saving
                      ? null
                      : _save,
                  child: const Text('Save exercise'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
