import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/exercise_search.dart';
import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/online_exercise_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/muscle_filter_chips.dart';
import 'create_exercise_sheet.dart';
import '../../core/widgets/exercise_thumb.dart';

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

  /// Results of "Search online" for [_onlineQuery].
  List<Exercise>? _online;
  String _onlineQuery = '';
  String? _onlineProblem;
  bool _onlineLoading = false;

  Future<void> _searchOnline() async {
    final q = _query.trim();
    if (q.length < 2) return;
    setState(() {
      _onlineLoading = true;
      _onlineProblem = null;
      _onlineQuery = q;
    });
    final res = await ref.read(onlineExerciseSourceProvider).search(q);
    if (!mounted) return;
    setState(() {
      _onlineLoading = false;
      _online = res.exercises;
      _onlineProblem =
          res.problem ??
          (res.exercises.isEmpty ? 'Nothing found online for "$q".' : null);
    });
  }

  /// Saves an online exercise as the person's own, then picks it.
  Future<void> _pickOnline(Exercise ex) async {
    await ref.read(customExercisesProvider.notifier).add(ex);
    if (mounted) Navigator.of(context).pop(ex);
  }

  Widget _onlineSection(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final q = _query.trim();
    final fresh = _online != null && _onlineQuery == q;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: Gap.lg),
        if (!fresh || _online!.isEmpty)
          OutlinedButton.icon(
            onPressed: _onlineLoading || q.length < 2 ? null : _searchOnline,
            icon: _onlineLoading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.globe, size: 16),
            label: Text(
              q.length < 2
                  ? 'Type a name to search online'
                  : 'Search online for "$q"',
            ),
          ),
        if (_onlineProblem != null && _onlineQuery == q)
          Padding(
            padding: const EdgeInsets.only(top: Gap.xs),
            child: Text(
              _onlineProblem!,
              style: text.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ),
        if (fresh && _online!.isNotEmpty) ...[
          Text('Found online (wger.de)', style: text.titleSmall),
          Text(
            'Tap one to add it; it is saved to My exercises.',
            style: text.labelSmall,
          ),
          for (final ex in _online!)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(ex.name),
              subtitle: Text(
                '${ex.muscleGroup.label}, ${ex.equipment}',
                style: text.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              trailing: const Icon(LucideIcons.plus, size: 18),
              onTap: () => _pickOnline(ex),
            ),
        ],
        const SizedBox(height: Gap.md),
      ],
    );
  }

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
    final items = ExerciseSearch.filter(
      all.where((e) {
        if (!_filter.matches(e)) return false;
        return _muscle == null || e.muscleGroup == _muscle;
      }).toList(),
      _query,
    );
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
                    ? ListView(
                        children: [
                          const SizedBox(height: Gap.lg),
                          Text(
                            'No exercise found',
                            style: text.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: Gap.xs),
                          Center(
                            child: FilledButton.tonalIcon(
                              onPressed: _create,
                              icon: const Icon(LucideIcons.plus, size: 16),
                              label: const Text('Create it'),
                            ),
                          ),
                          _onlineSection(context),
                        ],
                      )
                    : ListView.builder(
                        itemCount: items.length + 1,
                        itemBuilder: (_, i) {
                          if (i == items.length) return _onlineSection(context);
                          final ex = items[i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: ExerciseThumb(exercise: ex, size: 48),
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
