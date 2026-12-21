import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/muscle_filter_chips.dart';
import 'create_exercise_sheet.dart';

/// Pick an exercise from the whole library (or create a new one). Returns the
/// chosen exercise, or null if the sheet was dismissed.
Future<Exercise?> showExercisePicker(
  BuildContext context, {
  String title = 'Add exercise',
}) {
  return showModalBottomSheet<Exercise>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ExercisePickerSheet(title: title),
  );
}

enum _Filter {
  all('All'),
  mine('My exercises'),
  gym('Gym'),
  home('Home'),
  cardio('Cardio'),
  stretch('Stretch'),
  warmup('Warm-up');

  const _Filter(this.label);
  final String label;

  bool matches(Exercise e) => switch (this) {
    _Filter.all => e.category.isPlannable,
    _Filter.mine => e.isCustom,
    _Filter.gym => e.category == WorkoutCategory.gym,
    _Filter.home => e.category == WorkoutCategory.home,
    _Filter.cardio => e.category == WorkoutCategory.cardio,
    _Filter.stretch => e.category == WorkoutCategory.cooldown,
    _Filter.warmup => e.category == WorkoutCategory.warmup,
  };
}

class ExercisePickerSheet extends ConsumerStatefulWidget {
  const ExercisePickerSheet({super.key, this.title = 'Add exercise'});

  final String title;

  @override
  ConsumerState<ExercisePickerSheet> createState() =>
      _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends ConsumerState<ExercisePickerSheet> {
  final _searchCtrl = TextEditingController();
  _Filter _filter = _Filter.all;
  MuscleGroup? _muscle;
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final created = await showCreateExerciseSheet(context);
    if (created != null && mounted) Navigator.of(context).pop(created);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final all = ref.watch(bundledExercisesProvider).value ?? const <Exercise>[];
    final q = _query.trim().toLowerCase();
    final items = all.where((e) {
      if (!_filter.matches(e)) return false;
      if (_muscle != null && e.muscleGroup != _muscle) return false;
      if (q.isEmpty) return true;
      return e.name.toLowerCase().contains(q) ||
          e.muscleGroup.label.toLowerCase().contains(q) ||
          e.equipment.toLowerCase().contains(q);
    }).toList();
    final height = MediaQuery.sizeOf(context).height;

    // The sheet resizes with the keyboard, so results never hide behind it.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: height * 0.85,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(widget.title, style: text.headlineMedium),
                  ),
                  TextButton.icon(
                    onPressed: _create,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Create new'),
                  ),
                ],
              ),
              TextField(
                controller: _searchCtrl,
                decoration: const InputDecoration(
                  hintText: 'Search exercise, muscle or equipment',
                  prefixIcon: Icon(LucideIcons.search),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: Gap.xs),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final f in _Filter.values)
                      Padding(
                        padding: const EdgeInsets.only(right: Gap.xs),
                        child: ChoiceChip(
                          label: Text(f.label),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                  ],
                ),
              ),
              MuscleFilterChips(
                selected: _muscle,
                onChanged: (m) => setState(() => _muscle = m),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.xxs),
                child: Text(
                  '${items.length} ${items.length == 1 ? 'exercise' : 'exercises'}',
                  style: text.labelLarge,
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('No exercise found', style: text.titleMedium),
                            const SizedBox(height: Gap.xs),
                            FilledButton.tonalIcon(
                              onPressed: _create,
                              icon: const Icon(LucideIcons.plus, size: 16),
                              label: const Text('Create it'),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final ex = items[i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(ex.name),
                            subtitle: Text(
                              '${ex.muscleGroup.label}, ${ex.equipment}',
                              style: text.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            trailing: ex.isCustom
                                ? const Icon(LucideIcons.user, size: 16)
                                : null,
                            onTap: () => Navigator.of(context).pop(ex),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
