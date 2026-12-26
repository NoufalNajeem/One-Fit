import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/online_exercise_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/exercise_search.dart';
import '../../core/widgets/muscle_filter_chips.dart';
import '../../core/widgets/name_field.dart';
import '../../core/widgets/exercise_thumb.dart';
import '../../core/widgets/undo_snack_bar.dart';

/// Builds a new routine, or edits [editing] (name, days, time, exercises).
///
/// The page keeps name, days and time fixed at the top and shows the chosen
/// exercises as a folded list; "Add / edit" opens [ExerciseSelectPage], a
/// full-screen search, so nothing jumps around while searching.
Future<void> showRoutineBuilder(
  BuildContext context,
  WidgetRef ref,
  List<Exercise> allExercises, {
  WorkoutRoutine? editing,
  VoidCallback? onSaved,
}) async {
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => RoutineEditorPage(
        allExercises: allExercises
            .where((e) => e.category.isPlannable)
            .toList(),
        editing: editing,
      ),
    ),
  );
  if (saved == true) onSaved?.call();
}

class RoutineEditorPage extends ConsumerStatefulWidget {
  const RoutineEditorPage({
    super.key,
    required this.allExercises,
    this.editing,
  });

  final List<Exercise> allExercises;
  final WorkoutRoutine? editing;

  @override
  ConsumerState<RoutineEditorPage> createState() => _RoutineEditorPageState();
}

class _RoutineEditorPageState extends ConsumerState<RoutineEditorPage> {
  static const _dayLabels = {
    DateTime.monday: 'Mon',
    DateTime.tuesday: 'Tue',
    DateTime.wednesday: 'Wed',
    DateTime.thursday: 'Thu',
    DateTime.friday: 'Fri',
    DateTime.saturday: 'Sat',
    DateTime.sunday: 'Sun',
  };

  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final List<Exercise> _all = [...widget.allExercises];

  /// Chosen exercises in routine order.
  late final List<String> _selected = [...?widget.editing?.exerciseIds];
  late final Set<int> _days =
      widget.editing != null && widget.editing!.weekdays.isNotEmpty
      ? widget.editing!.weekdays.toSet()
      : {DateTime.monday, DateTime.wednesday, DateTime.friday};
  late TimeOfDay _time = widget.editing != null
      ? TimeOfDay(
          hour: widget.editing!.preferredHour,
          minute: widget.editing!.preferredMinute,
        )
      : const TimeOfDay(hour: 18, minute: 0);

  /// The exercise list is folded to a short summary until opened.
  bool _listOpen = false;

  bool get _isEditing => widget.editing != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickExercises() async {
    final result = await Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (_) => ExerciseSelectPage(
          allExercises: _all,
          selected: _selected,
          onFoundOnline: (ex) {
            if (!_all.any((e) => e.id == ex.id)) _all.add(ex);
          },
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _selected
          ..clear()
          ..addAll(result);
      });
    }
  }

  /// The tick next to the name: saves the name of a routine that exists
  /// right away; for a new one it just closes the keyboard.
  Future<void> _saveName() async {
    final e = widget.editing;
    final name = _name.text.trim();
    if (e == null || name.isEmpty || name == e.name) return;
    await ref
        .read(routinesProvider.notifier)
        .saveRoutine(e.copyWith(name: name));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(fitSnackBar(content: Text('Name saved')));
  }

  Future<void> _save() async {
    final editing = widget.editing;
    final title = _name.text.trim().isEmpty
        ? 'Custom routine (${_selected.length})'
        : _name.text.trim();
    final days = _days.toList()..sort();
    // Editing keeps the id, history and the sets/reps already planned for
    // exercises that stay.
    final keptPlans = {
      for (final pe in editing?.plannedExercises ?? const <PlannedExercise>[])
        pe.exerciseId: pe,
    };
    final routine = WorkoutRoutine(
      id: editing?.id ?? 'routine_${DateTime.now().microsecondsSinceEpoch}',
      name: title,
      exerciseIds: [..._selected],
      weekdays: days,
      preferredHour: _time.hour,
      preferredMinute: _time.minute,
      createdAt: editing?.createdAt ?? DateTime.now(),
      completedCount: editing?.completedCount ?? 0,
      dayLabel: editing?.dayLabel,
      plannedExercises: keptPlans.isEmpty
          ? const []
          : [
              for (final id in _selected)
                keptPlans[id] ?? PlannedExercise(exerciseId: id),
            ],
    );
    await ref.read(routinesProvider.notifier).saveRoutine(routine);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final byId = {for (final e in _all) e.id: e};
    final chosen = _selected
        .map((id) => byId[id])
        .whereType<Exercise>()
        .toList();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(false),
          icon: const Icon(LucideIcons.x),
        ),
        title: Text(_isEditing ? 'Edit routine' : 'New routine'),
      ),
      bottomNavigationBar: keyboard
          ? null
          : Material(
              color: colors.surfaceContainer,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Gap.lg,
                    Gap.xs,
                    Gap.lg,
                    Gap.xs,
                  ),
                  child: FilledButton.icon(
                    onPressed: _selected.isEmpty ? null : _save,
                    icon: const Icon(LucideIcons.check, size: 18),
                    label: Text(_isEditing ? 'Save changes' : 'Save routine'),
                  ),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.xl),
        children: [
          // Details: name, days and time.
          Card(
            child: Padding(
              padding: Insets.card,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NameField(
                    controller: _name,
                    label: 'Routine name',
                    hint: 'Upper body strength',
                    onSave: _saveName,
                  ),
                  const SizedBox(height: Gap.sm),
                  Row(
                    children: [
                      Icon(
                        LucideIcons.calendarDays,
                        size: 18,
                        color: fit.accentText,
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(child: Text('Schedule', style: text.titleSmall)),
                      TextButton.icon(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: _time,
                          );
                          if (picked != null) setState(() => _time = picked);
                        },
                        icon: const Icon(LucideIcons.clock, size: 16),
                        label: Text(_time.format(context)),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: Gap.xxs,
                    runSpacing: Gap.xxs,
                    children: [
                      for (final e in _dayLabels.entries)
                        FilterChip(
                          label: Text(e.value),
                          selected: _days.contains(e.key),
                          onSelected: (v) => setState(() {
                            if (v) {
                              _days.add(e.key);
                            } else {
                              _days.remove(e.key);
                            }
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Gap.sm),
          // Exercises: one folded line, or the full list to reorder.
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Gap.md,
                    Gap.sm,
                    Gap.sm,
                    Gap.xs,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.dumbbell,
                        size: 18,
                        color: fit.accentText,
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: Text(
                          'Exercises (${chosen.length})',
                          style: text.titleSmall,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: Gap.md,
                          ),
                        ),
                        onPressed: _pickExercises,
                        icon: Icon(
                          chosen.isEmpty
                              ? LucideIcons.plus
                              : LucideIcons.pencil,
                          size: 16,
                        ),
                        label: Text(
                          chosen.isEmpty ? 'Add exercises' : 'Add / edit',
                        ),
                      ),
                    ],
                  ),
                ),
                if (chosen.isEmpty)
                  InkWell(
                    onTap: _pickExercises,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Gap.md,
                        Gap.xs,
                        Gap.md,
                        Gap.md,
                      ),
                      child: Text(
                        'No exercises yet. Tap Add exercises to search the '
                        'library or online.',
                        style: text.bodyMedium,
                      ),
                    ),
                  )
                else ...[
                  const Divider(height: 1),
                  InkWell(
                    onTap: () => setState(() => _listOpen = !_listOpen),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Gap.md,
                        Gap.sm,
                        Gap.sm,
                        Gap.sm,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _listOpen
                                  ? 'Drag the handles to change the order'
                                  : chosen.first.name,
                              style: _listOpen
                                  ? text.labelMedium
                                  : text.bodyLarge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (!_listOpen && chosen.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(left: Gap.xs),
                              child: Text(
                                '+ ${chosen.length - 1} more',
                                style: text.labelLarge?.copyWith(
                                  color: fit.accentText,
                                ),
                              ),
                            ),
                          Icon(
                            _listOpen
                                ? LucideIcons.chevronUp
                                : LucideIcons.chevronDown,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_listOpen)
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: chosen.length,
                      onReorderItem: (from, to) => setState(() {
                        final ids = chosen.map((e) => e.id).toList();
                        final moved = ids.removeAt(from);
                        ids.insert(to.clamp(0, ids.length), moved);
                        _selected
                          ..clear()
                          ..addAll(ids);
                      }),
                      itemBuilder: (_, i) {
                        final e = chosen[i];
                        return ListTile(
                          key: ValueKey('chosen-${e.id}'),
                          dense: true,
                          contentPadding: const EdgeInsets.only(
                            left: Gap.xxs,
                            right: Gap.xs,
                          ),
                          leading: ReorderableDragStartListener(
                            index: i,
                            child: Padding(
                              padding: const EdgeInsets.all(Gap.xs),
                              child: Icon(
                                LucideIcons.gripVertical,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          title: Text('${i + 1}. ${e.name}'),
                          subtitle: Text(
                            '${e.muscleGroup.label} · ${e.equipment}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Remove ${e.name}',
                            onPressed: () =>
                                setState(() => _selected.remove(e.id)),
                            icon: const Icon(LucideIcons.x, size: 18),
                          ),
                        );
                      },
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen exercise search for a routine: search box, body-part chips,
/// results to tick, and Search online. Returns the chosen ids in order.
class ExerciseSelectPage extends ConsumerStatefulWidget {
  const ExerciseSelectPage({
    super.key,
    required this.allExercises,
    required this.selected,
    this.onFoundOnline,
  });

  final List<Exercise> allExercises;
  final List<String> selected;

  /// Called for an online exercise the person adds (already saved to My
  /// exercises), so the caller can show it.
  final ValueChanged<Exercise>? onFoundOnline;

  @override
  ConsumerState<ExerciseSelectPage> createState() => _ExerciseSelectPageState();
}

class _ExerciseSelectPageState extends ConsumerState<ExerciseSelectPage> {
  late final List<String> _selected = [...widget.selected];
  late final List<Exercise> _all = [...widget.allExercises];
  final _search = TextEditingController();
  String _query = '';
  MuscleGroup? _muscle;

  List<Exercise>? _online;
  String _onlineQuery = '';
  String? _onlineProblem;
  bool _onlineLoading = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(Exercise e, bool on) => setState(() {
    if (on) {
      if (!_selected.contains(e.id)) _selected.add(e.id);
    } else {
      _selected.remove(e.id);
    }
  });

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

  Future<void> _addOnline(Exercise ex, bool on) async {
    if (on) {
      await ref.read(customExercisesProvider.notifier).add(ex);
      if (!_all.any((e) => e.id == ex.id)) _all.add(ex);
      widget.onFoundOnline?.call(ex);
    }
    _toggle(ex, on);
  }

  Widget _onlineSection(BuildContext context) {
    final text = context.text;
    final q = _query.trim();
    final found = _online;
    final fresh = found != null && _onlineQuery == q;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: Gap.lg),
        if (!fresh || found.isEmpty)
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
        if (fresh && found.isNotEmpty) ...[
          Text('Found online (wger.de)', style: text.titleSmall),
          for (final ex in found)
            _ExerciseResultCard(
              exercise: ex,
              added: _selected.contains(ex.id),
              onTap: () => _addOnline(ex, !_selected.contains(ex.id)),
            ),
        ],
        const SizedBox(height: Gap.md),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final shown = ExerciseSearch.filter(
      _all.where((e) => _muscle == null || e.muscleGroup == _muscle).toList(),
      _query,
    );
    return PopScope<List<String>>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_selected);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Add exercises'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: Gap.sm),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: () => Navigator.of(context).pop(_selected),
                child: Text('Done (${_selected.length})'),
              ),
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _search,
                autofocus: widget.selected.isEmpty,
                textInputAction: TextInputAction.search,
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                decoration: InputDecoration(
                  hintText: 'Search exercise, muscle or equipment',
                  prefixIcon: const Icon(LucideIcons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () => setState(() {
                            _search.clear();
                            _query = '';
                          }),
                          icon: const Icon(LucideIcons.x),
                        ),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: Gap.xs),
              MuscleFilterChips(
                selected: _muscle,
                onChanged: (m) => setState(() => _muscle = m),
              ),
              Expanded(
                child: shown.isEmpty
                    ? ListView(
                        children: [
                          const SizedBox(height: Gap.md),
                          Text(
                            'No exercise found',
                            style: text.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                          _onlineSection(context),
                        ],
                      )
                    : ListView.builder(
                        itemCount: shown.length + 1,
                        itemBuilder: (_, i) {
                          if (i == shown.length) return _onlineSection(context);
                          final ex = shown[i];
                          return _ExerciseResultCard(
                            exercise: ex,
                            added: _selected.contains(ex.id),
                            onTap: () =>
                                _toggle(ex, !_selected.contains(ex.id)),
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

/// One exercise in the Add exercises list: name, muscle, equipment and
/// level, and an Add / Added button. The whole card toggles it.
class _ExerciseResultCard extends StatelessWidget {
  const _ExerciseResultCard({
    required this.exercise,
    required this.added,
    required this.onTap,
  });

  final Exercise exercise;
  final bool added;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final e = exercise;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.xs),
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: added
            ? RoundedRectangleBorder(
                borderRadius: Radii.cardBorder,
                side: BorderSide(color: colors.primary, width: 1.5),
              )
            : null,
        child: Semantics(
          button: true,
          selected: added,
          label: '${e.name}, ${added ? 'added' : 'not added'}',
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.md,
                Gap.sm,
                Gap.sm,
                Gap.sm,
              ),
              child: Row(
                children: [
                  ExerciseThumb(exercise: e, size: 56),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.name, style: text.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            '${e.muscleGroup.label} · ${e.equipment} · '
                            '${e.difficulty.label}',
                            style: text.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.xs),
                  ExcludeSemantics(
                    child: added
                        ? FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: Gap.sm,
                              ),
                            ),
                            onPressed: onTap,
                            icon: const Icon(LucideIcons.check, size: 16),
                            label: const Text('Added'),
                          )
                        : FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: Gap.sm,
                              ),
                              foregroundColor: fit.accentText,
                            ),
                            onPressed: onTap,
                            icon: const Icon(LucideIcons.plus, size: 16),
                            label: const Text('Add'),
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
