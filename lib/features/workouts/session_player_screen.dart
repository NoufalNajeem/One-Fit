import 'dart:async';

import 'package:confetti/confetti.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/notification_service.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/workout_analytics.dart';
import '../../core/widgets/progress_ring.dart';
import '../learn/learn_screen.dart';
import 'session_summary_sheet.dart';

enum _SessionPhase { warmup, workout, cooldown }

/// Guided workout session player with:
/// - Warm-up (dynamic) -> Workout -> Cool-down (static) phases
/// - Per-set direct weight & reps/seconds editing + steppers + SetType + optional RPE
/// - Previous-set hint & progressive overload suggestion
/// - Actual rest timer tracking + notifications
/// - Mid-session add/swap/reorder/add-set/delete-set + optional plan sync on finish
class SessionPlayerScreen extends ConsumerStatefulWidget {
  const SessionPlayerScreen({
    super.key,
    required this.session,
    required this.exercises,
    this.plannedExercises = const [],
    this.includeWarmup = true,
    this.sourceRoutine,
  });

  final WorkoutSession session;
  final List<Exercise> exercises;
  final List<PlannedExercise> plannedExercises;
  final bool includeWarmup;
  final WorkoutRoutine? sourceRoutine;

  @override
  ConsumerState<SessionPlayerScreen> createState() =>
      _SessionPlayerScreenState();
}

class _SessionPlayerScreenState extends ConsumerState<SessionPlayerScreen> {
  late WorkoutSession _session;
  late List<Exercise> _exercises;
  late List<PlannedExercise> _planned;
  late Map<String, Exercise> _allExercisesById;
  int _exerciseIndex = 0;
  bool _planModified = false;

  late _SessionPhase _phase;
  late RoutinePhasePlan _phasePlan;
  int _prepIndex = 0;
  Timer? _prepTimer;
  int _prepTotal = 30;
  int _prepRemaining = 30;
  bool _prepRunning = false;

  Timer? _elapsedTimer;
  Timer? _restTimer;
  int _restTotal = 90;
  int _restRemaining = 0;
  int _restElapsedThisBreak = 0;
  int? _lastActualRestSeconds;
  bool _restRunning = false;

  late double _weightStepKg;
  final Map<String, TextEditingController> _weightControllers = {};
  final Map<String, TextEditingController> _repsControllers = {};

  late final ConfettiController _confetti =
      ConfettiController(duration: const Duration(milliseconds: 1200));

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _exercises = List<Exercise>.from(widget.exercises);
    _weightStepKg = FitStorage.loadWeightStepKg();

    final catalog =
        ref.read(bundledExercisesProvider).value ?? widget.exercises;
    _allExercisesById = {
      for (final e in catalog) e.id: e,
      for (final e in widget.exercises) e.id: e,
    };

    if (widget.plannedExercises.isNotEmpty) {
      _planned = List<PlannedExercise>.from(widget.plannedExercises);
    } else {
      _planned = _exercises
          .map(
            (e) => PlannedExercise(
              exerciseId: e.id,
              targetSets: e.defaultSets,
              restSeconds: e.restSeconds,
            ),
          )
          .toList();
    }

    _phasePlan = HealthCalculators.selectWarmupAndCooldown(
      allExercises: _allExercisesById.values.toList(),
      routineExercises: _exercises,
    );

    if (!widget.includeWarmup ||
        _session.completedSets > 0 ||
        _exercises.isEmpty ||
        _phasePlan.warmups.isEmpty) {
      _phase = _SessionPhase.workout;
    } else {
      _phase = _SessionPhase.warmup;
      _initPrepTimerFor(_phasePlan.warmups.first);
    }

    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_session.isInProgress) return;
      _session = _session.copyWith(elapsedSeconds: _session.elapsedSeconds + 1);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(workoutSessionsProvider.notifier).saveSession(_session);
      }
    });
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _restTimer?.cancel();
    _prepTimer?.cancel();
    _confetti.dispose();
    for (final c in _weightControllers.values) {
      c.dispose();
    }
    for (final c in _repsControllers.values) {
      c.dispose();
    }
    NotificationService.instance.cancelRestTimer();
    super.dispose();
  }

  String _setKey(WorkoutSetLog s) => '${s.exerciseId}#${s.setIndex}';

  TextEditingController _weightCtrlFor(WorkoutSetLog s, UnitSystem units) {
    final key = _setKey(s);
    final formatted = s.weightKg == null
        ? ''
        : (units == UnitSystem.imperial
                ? UnitConverter.kgToLb(s.weightKg!)
                : s.weightKg!)
            .toStringAsFixed(s.weightKg! % 1 == 0 ? 0 : 1);
    return _weightControllers.putIfAbsent(
      key,
      () => TextEditingController(text: formatted),
    );
  }

  TextEditingController _repsCtrlFor(WorkoutSetLog s) {
    final key = _setKey(s);
    return _repsControllers.putIfAbsent(
      key,
      () => TextEditingController(text: '${s.reps}'),
    );
  }

  void _syncWeightControllerText(WorkoutSetLog s, UnitSystem units) {
    final ctrl = _weightControllers[_setKey(s)];
    if (ctrl == null) return;
    final nextText = s.weightKg == null
        ? ''
        : (units == UnitSystem.imperial
                ? UnitConverter.kgToLb(s.weightKg!)
                : s.weightKg!)
            .toStringAsFixed(s.weightKg! % 1 == 0 ? 0 : 1);
    if (ctrl.text != nextText) ctrl.text = nextText;
  }

  void _syncRepsControllerText(WorkoutSetLog s) {
    final ctrl = _repsControllers[_setKey(s)];
    if (ctrl == null) return;
    final nextText = '${s.reps}';
    if (ctrl.text != nextText) ctrl.text = nextText;
  }

  void _initPrepTimerFor(Exercise item) {
    _prepTimer?.cancel();
    final secs = item.restSeconds > 0 ? item.restSeconds : 30;
    _prepTotal = secs;
    _prepRemaining = secs;
    _prepRunning = false;
  }

  void _togglePrepTimer() {
    if (_prepRunning) {
      _prepTimer?.cancel();
      setState(() => _prepRunning = false);
      return;
    }
    if (_prepRemaining <= 0) _prepRemaining = _prepTotal;
    setState(() => _prepRunning = true);
    _prepTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (_prepRemaining <= 1) {
        t.cancel();
        HapticFeedback.mediumImpact();
        setState(() {
          _prepRemaining = 0;
          _prepRunning = false;
        });
      } else {
        setState(() => _prepRemaining -= 1);
      }
    });
  }

  Future<void> _skipWarmup() async {
    _prepTimer?.cancel();
    final skips = await FitStorage.recordWarmupSkipped();
    if (!mounted) return;
    if (skips >= 3) {
      final doWarmupInstead = await showDialog<bool>(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          title: const Text('Warm-up reminder'),
          content: Text(
            'You skipped warm-ups $skips sessions in a row. Just 4 minutes of dynamic movement raises joint warmth and reduces cold-lift strain.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx, false),
              child: const Text('Continue to workout'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dlgCtx, true),
              child: const Text('Do warm-up'),
            ),
          ],
        ),
      );
      if (doWarmupInstead == true) return;
    }
    if (mounted) {
      setState(() {
        _phase = _SessionPhase.workout;
        _prepRunning = false;
      });
    }
  }

  Future<void> _advancePrepStep() async {
    _prepTimer?.cancel();
    final list = _phase == _SessionPhase.warmup
        ? _phasePlan.warmups
        : _phasePlan.cooldowns;
    if (_prepIndex < list.length - 1) {
      final nextIdx = _prepIndex + 1;
      setState(() {
        _prepIndex = nextIdx;
        _initPrepTimerFor(list[nextIdx]);
      });
      return;
    }

    if (_phase == _SessionPhase.warmup) {
      await FitStorage.resetWarmupSkips();
      if (mounted) {
        setState(() {
          _phase = _SessionPhase.workout;
          _prepIndex = 0;
          _prepRunning = false;
        });
      }
    } else {
      await _finishWorkout();
    }
  }

  void _startCooldown() {
    _finishActiveRestInterval();
    if (_phasePlan.cooldowns.isEmpty) {
      _finishWorkout();
      return;
    }
    setState(() {
      _phase = _SessionPhase.cooldown;
      _prepIndex = 0;
      _initPrepTimerFor(_phasePlan.cooldowns.first);
    });
  }

  List<WorkoutSetLog> _setsFor(String exerciseId) {
    return _session.setLogs.where((s) => s.exerciseId == exerciseId).toList()
      ..sort((a, b) => a.setIndex.compareTo(b.setIndex));
  }

  PlannedExercise _plannedFor(Exercise ex) {
    for (final p in _planned) {
      if (p.exerciseId == ex.id) return p;
    }
    return PlannedExercise(
      exerciseId: ex.id,
      targetSets: ex.defaultSets,
      restSeconds: ex.restSeconds,
    );
  }

  void _finishActiveRestInterval() {
    if (_restRunning && _restElapsedThisBreak > 0) {
      _lastActualRestSeconds = _restElapsedThisBreak;
      _session = _session.copyWith(
        restSeconds: _session.restSeconds + _restElapsedThisBreak,
      );
    }
    _restTimer?.cancel();
    _restRunning = false;
    _restElapsedThisBreak = 0;
    NotificationService.instance.cancelRestTimer();
  }

  Future<void> _toggleSet(WorkoutSetLog target) async {
    final nextDone = !target.completed;
    int? restTakenForThisSet;
    if (nextDone && (_restRunning || _lastActualRestSeconds != null)) {
      if (_restRunning) _finishActiveRestInterval();
      restTakenForThisSet = _lastActualRestSeconds;
    }

    final updatedLogs = _session.setLogs.map((s) {
      if (s.exerciseId == target.exerciseId && s.setIndex == target.setIndex) {
        return s.copyWith(
          completed: nextDone,
          completedAt: nextDone ? DateTime.now() : null,
          actualRestSeconds: restTakenForThisSet ?? s.actualRestSeconds,
        );
      }
      return s;
    }).toList();

    setState(() {
      _session = _session.copyWith(setLogs: updatedLogs);
    });
    await ref.read(workoutSessionsProvider.notifier).saveSession(_session);

    if (nextDone && _exercises.isNotEmpty) {
      HapticFeedback.lightImpact();
      final planned = _plannedFor(_exercises[_exerciseIndex]);
      final restSecs = planned.restSeconds > 0
          ? planned.restSeconds
          : _session.defaultRestSeconds;
      _startRest(restSecs);
    }
  }

  Future<void> _updateSet(WorkoutSetLog updated) async {
    final updatedLogs = _session.setLogs.map((s) {
      if (s.exerciseId == updated.exerciseId && s.setIndex == updated.setIndex) {
        return updated;
      }
      return s;
    }).toList();
    setState(() {
      _session = _session.copyWith(setLogs: updatedLogs);
    });
    await ref.read(workoutSessionsProvider.notifier).saveSession(_session);
  }

  Future<void> _adjustSetWeight(
    WorkoutSetLog target,
    double deltaDisplayUnits,
    UnitSystem units,
  ) async {
    final currentDisplay = target.weightKg == null
        ? 0.0
        : (units == UnitSystem.imperial
            ? UnitConverter.kgToLb(target.weightKg!)
            : target.weightKg!);
    final nextDisplay = (currentDisplay + deltaDisplayUnits).clamp(0.0, 1000.0);
    final nextKg = units == UnitSystem.imperial
        ? UnitConverter.lbToKg(nextDisplay)
        : nextDisplay;
    final nextSet = target.copyWith(weightKg: nextKg);
    _syncWeightControllerText(nextSet, units);
    await _updateSet(nextSet);
  }

  Future<void> _adjustSetReps(WorkoutSetLog target, int delta) async {
    final nextReps = (target.reps + delta).clamp(0, 999);
    final nextSet = target.copyWith(reps: nextReps);
    _syncRepsControllerText(nextSet);
    await _updateSet(nextSet);
  }

  Future<void> _addSetToCurrent() async {
    if (_exercises.isEmpty) return;
    final ex = _exercises[_exerciseIndex];
    final current = _setsFor(ex.id);
    final last = current.isNotEmpty ? current.last : null;
    final newSet = WorkoutSetLog(
      exerciseId: ex.id,
      setIndex: current.length,
      reps: last?.reps ?? 10,
      weightKg: last?.weightKg,
      completed: false,
      isTimed: WorkoutAnalytics.isTimedExercise(ex),
    );
    _planModified = true;
    setState(() {
      _session = _session.copyWith(setLogs: [..._session.setLogs, newSet]);
    });
    await ref.read(workoutSessionsProvider.notifier).saveSession(_session);
  }

  Future<void> _deleteSet(WorkoutSetLog target) async {
    final remainingForEx = _setsFor(target.exerciseId)
        .where((s) => s.setIndex != target.setIndex)
        .toList();
    if (remainingForEx.isEmpty) return;

    _weightControllers.remove(_setKey(target))?.dispose();
    _repsControllers.remove(_setKey(target))?.dispose();

    final reindexed = [
      for (var i = 0; i < remainingForEx.length; i++)
        remainingForEx[i].copyWith(setIndex: i),
    ];
    final otherLogs =
        _session.setLogs.where((s) => s.exerciseId != target.exerciseId);
    _planModified = true;
    setState(() {
      _session = _session.copyWith(setLogs: [...otherLogs, ...reindexed]);
    });
    for (final s in reindexed) {
      _syncRepsControllerText(s);
    }
    await ref.read(workoutSessionsProvider.notifier).saveSession(_session);
  }

  Future<void> _pickAndAddExercise({bool swapCurrent = false}) async {
    var search = '';
    final pool = _allExercisesById.values
        .where((e) =>
            e.category == WorkoutCategory.gym ||
            e.category == WorkoutCategory.home)
        .toList();

    final chosen = await showModalBottomSheet<Exercise>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = search.trim().toLowerCase();
          final filtered = pool.where((e) {
            if (q.isEmpty) return true;
            return e.name.toLowerCase().contains(q) ||
                e.muscleGroup.label.toLowerCase().contains(q);
          }).toList();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.8,
            maxChildSize: 0.95,
            builder: (_, ctrl) => Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    swapCurrent ? 'Swap exercise' : 'Add exercise',
                    style: ctx.text.headlineMedium,
                  ),
                  const SizedBox(height: Gap.xs),
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search exercise or muscle...',
                      prefixIcon: Icon(LucideIcons.search),
                    ),
                    onChanged: (v) => setSheetState(() => search = v),
                  ),
                  const SizedBox(height: Gap.xs),
                  Expanded(
                    child: ListView.builder(
                      controller: ctrl,
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final ex = filtered[i];
                        return ListTile(
                          title: Text(ex.name),
                          subtitle: Text(ex.muscleGroup.label),
                          onTap: () => Navigator.pop(sheetCtx, ex),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (chosen == null) return;

    final plannedItem = PlannedExercise(
      exerciseId: chosen.id,
      targetSets: chosen.defaultSets,
      restSeconds: chosen.restSeconds,
    );
    final history = ref.read(workoutSessionsProvider);
    final newLogs = WorkoutAnalytics.buildInitialSetLogsForSession(
      routineId: _session.routineId,
      plannedExercises: [plannedItem],
      exerciseById: _allExercisesById,
      historySessions: history,
    );

    _planModified = true;
    setState(() {
      if (swapCurrent && _exercises.isNotEmpty) {
        final oldEx = _exercises[_exerciseIndex];
        _exercises[_exerciseIndex] = chosen;
        _planned = [
          for (final p in _planned)
            if (p.exerciseId == oldEx.id) plannedItem else p,
        ];
        final withoutOld =
            _session.setLogs.where((s) => s.exerciseId != oldEx.id).toList();
        _session = _session.copyWith(setLogs: [...withoutOld, ...newLogs]);
      } else {
        _exercises.add(chosen);
        _planned.add(plannedItem);
        _session = _session.copyWith(setLogs: [..._session.setLogs, ...newLogs]);
        _exerciseIndex = _exercises.length - 1;
      }
    });
    await ref.read(workoutSessionsProvider.notifier).saveSession(_session);
  }

  Future<void> _reorderExercises() async {
    if (_exercises.length < 2) return;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reorder exercises', style: ctx.text.headlineMedium),
                const SizedBox(height: Gap.sm),
                SizedBox(
                  height: 300,
                  child: ReorderableListView.builder(
                    itemCount: _exercises.length,
                    onReorderItem: (oldIndex, newIndex) {
                      setSheetState(() {
                        setState(() {
                          final moved = _exercises.removeAt(oldIndex);
                          _exercises.insert(newIndex, moved);
                          if (oldIndex < _planned.length) {
                            final movedP = _planned.removeAt(oldIndex);
                            _planned.insert(
                              newIndex.clamp(0, _planned.length),
                              movedP,
                            );
                          }
                          _exerciseIndex = 0;
                          _planModified = true;
                        });
                      });
                    },
                    itemBuilder: (_, idx) => ListTile(
                      key: ValueKey('re_${_exercises[idx].id}_$idx'),
                      leading: const Icon(LucideIcons.gripVertical, size: 18),
                      title: Text(_exercises[idx].name),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _configureWeightStep() async {
    final chosen = await showDialog<double>(
      context: context,
      builder: (dlgCtx) => SimpleDialog(
        title: const Text('Weight step increment'),
        children: [
          for (final step in [1.25, 2.5, 5.0])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dlgCtx, step),
              child: Text('$step kg (${(step * 2).toStringAsFixed(step == 1.25 ? 1 : 0)} lb)'),
            ),
        ],
      ),
    );
    if (chosen == null) return;
    await FitStorage.saveWeightStepKg(chosen);
    if (mounted) setState(() => _weightStepKg = chosen);
  }

  void _startRest(int seconds) {
    _finishActiveRestInterval();
    setState(() {
      _restTotal = seconds;
      _restRemaining = seconds;
      _restElapsedThisBreak = 0;
      _restRunning = true;
    });
    NotificationService.instance.scheduleRestTimerDone(seconds);
    _restTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      _restElapsedThisBreak += 1;
      if (_restRemaining <= 1) {
        t.cancel();
        _lastActualRestSeconds = _restElapsedThisBreak;
        _session = _session.copyWith(
          restSeconds: _session.restSeconds + _restElapsedThisBreak,
        );
        _restElapsedThisBreak = 0;
        HapticFeedback.mediumImpact();
        SemanticsService.sendAnnouncement(
          View.of(context),
          'Rest complete. Ready for next set.',
          TextDirection.ltr,
        );
        setState(() {
          _restRemaining = 0;
          _restRunning = false;
        });
      } else {
        setState(() => _restRemaining -= 1);
        if (_restRemaining == 10) {
          HapticFeedback.selectionClick();
        }
      }
    });
  }

  void _adjustRest(int deltaSeconds) {
    if (!_restRunning) return;
    final next = (_restRemaining + deltaSeconds).clamp(5, 300);
    setState(() {
      _restRemaining = next;
      if (next > _restTotal) _restTotal = next;
    });
    NotificationService.instance.scheduleRestTimerDone(next);
  }

  Future<void> _finishWorkout() async {
    _finishActiveRestInterval();
    _elapsedTimer?.cancel();
    _prepTimer?.cancel();

    final estKcal = (_session.completedSets * 12).clamp(20, 900);
    final finished = _session.copyWith(
      finishedAt: DateTime.now(),
      estimatedCalories: estKcal,
    );
    await ref.read(workoutSessionsProvider.notifier).saveSession(finished);
    await ref
        .read(routinesProvider.notifier)
        .incrementCompleted(finished.routineId);

    // Optional prompt to write mid-session edits back to source plan.
    if (mounted && _planModified && widget.sourceRoutine != null) {
      final r = widget.sourceRoutine!;
      final updatePlan = await showDialog<bool>(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          title: Text("Update ${r.displayLabel}'s plan?"),
          content: const Text(
            'Save the added/reordered exercises and set counts back to this day plan for next time?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx, false),
              child: const Text('Keep session only'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dlgCtx, true),
              child: const Text('Save to plan'),
            ),
          ],
        ),
      );
      if (updatePlan == true) {
        final syncedPlanned = [
          for (final ex in _exercises)
            _plannedFor(ex).copyWith(targetSets: _setsFor(ex.id).length),
        ];
        await ref.read(routinesProvider.notifier).saveRoutine(
              r.copyWith(
                plannedExercises: syncedPlanned,
                exerciseIds: _exercises.map((e) => e.id).toList(),
              ),
            );
      }
    }

    if (!mounted) return;
    HapticFeedback.mediumImpact();
    if (!MediaQuery.disableAnimationsOf(context)) {
      _confetti.play();
    }

    final allSessions = ref.read(workoutSessionsProvider);
    final nameById = {
      for (final e in _allExercisesById.values) e.id: e.name,
    };

    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => SessionSummaryDetailScreen(
          session: finished,
          allSessions: allSessions,
          exerciseNameById: nameById,
          allowEditHistory: false,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final units = ref.watch(userProfileProvider).unitSystem;
    final allSessions = ref.watch(workoutSessionsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(_session.dayLabel ?? _session.routineName),
        actions: [
          IconButton(
            tooltip: 'Weight increment step',
            onPressed: _configureWeightStep,
            icon: const Icon(LucideIcons.slidersHorizontal, size: 18),
          ),
          TextButton(
            onPressed: _finishWorkout,
            child: const Text('Finish'),
          ),
        ],
      ),
      body: Stack(
        children: [
          if (_phase != _SessionPhase.workout)
            _buildPrepPhaseView(context)
          else if (_exercises.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(Gap.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.dumbbell, size: 36, color: fit.accentText),
                    const SizedBox(height: Gap.sm),
                    Text('Empty session', style: text.headlineMedium),
                    const SizedBox(height: Gap.xs),
                    Text(
                      'Add your first exercise whenever you are ready.',
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: Gap.md),
                    FilledButton.icon(
                      onPressed: () => _pickAndAddExercise(),
                      icon: const Icon(LucideIcons.plus, size: 18),
                      label: const Text('Add exercise'),
                    ),
                  ],
                ),
              ),
            )
          else
            _buildWorkoutPhaseView(context, units, allSessions),
          Align(
            alignment: Alignment.topCenter,
            child: RepaintBoundary(
              child: ConfettiWidget(
                confettiController: _confetti,
                blastDirectionality: BlastDirectionality.explosive,
                numberOfParticles: 24,
                colors: [colors.primary, fit.steps, fit.water, fit.fat],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkoutPhaseView(
    BuildContext context,
    UnitSystem units,
    List<WorkoutSession> allSessions,
  ) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final ex = _exercises[_exerciseIndex];
    final planned = _plannedFor(ex);
    final sets = _setsFor(ex.id);
    final prevExSets = WorkoutAnalytics.findPreviousExerciseSetsForDayPlan(
      sessions: allSessions,
      routineId: _session.routineId,
      exerciseId: ex.id,
    );
    final overloadHint = WorkoutAnalytics.suggestProgressiveOverload(
      planned: planned,
      previousSets: prevExSets,
      unitSystem: units,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.xxl),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Exercise ${_exerciseIndex + 1} of ${_exercises.length}',
              style: text.labelSmall,
            ),
            Text(
              '${(_session.elapsedSeconds ~/ 60).toString().padLeft(2, '0')}:${(_session.elapsedSeconds % 60).toString().padLeft(2, '0')}',
              style: text.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        Text(ex.name, style: text.headlineMedium),
        if (overloadHint != null) ...[
          const SizedBox(height: Gap.xxs),
          Row(
            children: [
              Icon(LucideIcons.trendingUp, size: 15, color: fit.steps),
              const SizedBox(width: Gap.xxs),
              Text(
                'Target: $overloadHint',
                style: text.labelLarge?.copyWith(color: fit.steps),
              ),
            ],
          ),
        ],
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: [
            ActionChip(
              avatar: const Icon(LucideIcons.plus, size: 14),
              label: const Text('Add exercise'),
              onPressed: () => _pickAndAddExercise(),
            ),
            ActionChip(
              avatar: const Icon(LucideIcons.refreshCw, size: 14),
              label: const Text('Swap'),
              onPressed: () => _pickAndAddExercise(swapCurrent: true),
            ),
            if (_exercises.length > 1)
              ActionChip(
                avatar: const Icon(LucideIcons.arrowUpDown, size: 14),
                label: const Text('Reorder'),
                onPressed: _reorderExercises,
              ),
          ],
        ),
        if (_restRunning || _lastActualRestSeconds != null) ...[
          const SizedBox(height: Gap.sm),
          Card(
            child: Padding(
              padding: Insets.card,
              child: Row(
                children: [
                  ProgressRing(
                    progress:
                        _restTotal <= 0 ? 0 : _restRemaining / _restTotal,
                    color: _restRunning ? colors.primary : fit.steps,
                    trackColor: fit.ringTrack,
                    stroke: 8,
                    size: 64,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _restRunning
                            ? '$_restRemaining s'
                            : '${_lastActualRestSeconds ?? 0} s',
                        style: text.titleMedium,
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _restRunning
                              ? 'Rest timer (${_restElapsedThisBreak}s elapsed)'
                              : 'Actual rest taken: ${_lastActualRestSeconds}s',
                          style: text.titleMedium,
                        ),
                        if (_restRunning) ...[
                          const SizedBox(height: Gap.xs),
                          Wrap(
                            spacing: Gap.xs,
                            children: [
                              FilledButton.tonal(
                                onPressed: () => _adjustRest(-15),
                                child: const Text('-15s'),
                              ),
                              FilledButton.tonal(
                                onPressed: () => _adjustRest(15),
                                child: const Text('+15s'),
                              ),
                              TextButton(
                                onPressed: () {
                                  setState(_finishActiveRestInterval);
                                },
                                child: const Text('End rest'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: Gap.md),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Sets (target ${planned.formattedReps}${sets.firstOrNull?.isTimed == true ? 's' : ''})',
              style: text.titleMedium,
            ),
            TextButton.icon(
              onPressed: _addSetToCurrent,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add set'),
            ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        ...sets.map((s) {
          final prev = prevExSets
              .where((p) => p.setIndex == s.setIndex && p.completed)
              .firstOrNull;
          final prevText = prev == null
              ? 'Prev: —'
              : (prev.weightKg != null && prev.weightKg! > 0
                  ? 'Prev: ${UnitConverter.formatWeight(prev.weightKg!, units)} × ${prev.reps}'
                  : 'Prev: ${prev.reps}${prev.isTimed ? 's' : ' reps'}');

          final stepDisplay = units == UnitSystem.imperial
              ? (_weightStepKg * 2).roundToDouble()
              : _weightStepKg;
          final wCtrl = _weightCtrlFor(s, units);
          final rCtrl = _repsCtrlFor(s);

          return Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: Card(
              child: Padding(
                padding: Insets.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Set ${s.setIndex + 1}', style: text.titleMedium),
                        const SizedBox(width: Gap.xs),
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(s.setType.label),
                          onPressed: () async {
                            final next = SetType.values[(s.setType.index + 1) %
                                SetType.values.length];
                            await _updateSet(s.copyWith(setType: next));
                          },
                        ),
                        const Spacer(),
                        if (sets.length > 1)
                          IconButton(
                            tooltip: 'Delete set',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: () => _deleteSet(s),
                            icon: const Icon(LucideIcons.trash2, size: 16),
                          ),
                        IconButton(
                          tooltip: s.completed ? 'Completed' : 'Mark set done',
                          iconSize: 28,
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () => _toggleSet(s),
                          icon: Icon(
                            s.completed
                                ? LucideIcons.circleCheck
                                : LucideIcons.circle,
                            color: s.completed
                                ? fit.steps
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.xs),
                      child: Text(prevText, style: text.bodyMedium),
                    ),
                    Row(
                      children: [
                        if (!s.isTimed) ...[
                          Expanded(
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: 'Decrease weight',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 40,
                                  ),
                                  onPressed: () =>
                                      _adjustSetWeight(s, -stepDisplay, units),
                                  icon: const Icon(LucideIcons.minus, size: 16),
                                ),
                                Expanded(
                                  child: TextField(
                                    controller: wCtrl,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    textAlign: TextAlign.center,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 10,
                                      ),
                                      labelText: units == UnitSystem.imperial
                                          ? 'lb'
                                          : 'kg',
                                      hintText: '—',
                                    ),
                                    onChanged: (txt) {
                                      final v = double.tryParse(txt.trim());
                                      final kg = v == null
                                          ? null
                                          : (units == UnitSystem.imperial
                                              ? UnitConverter.lbToKg(v)
                                              : v);
                                      _updateSet(s.copyWith(
                                        weightKg: kg,
                                        clearWeight: kg == null,
                                      ));
                                    },
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Increase weight',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 40,
                                  ),
                                  onPressed: () =>
                                      _adjustSetWeight(s, stepDisplay, units),
                                  icon: const Icon(LucideIcons.plus, size: 16),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                        ],
                        Expanded(
                          child: Row(
                            children: [
                              IconButton(
                                tooltip: 'Decrease reps',
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 40,
                                ),
                                onPressed: () => _adjustSetReps(s, -1),
                                icon: const Icon(LucideIcons.minus, size: 16),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: rCtrl,
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 10,
                                    ),
                                    labelText: s.isTimed ? 'sec' : 'reps',
                                  ),
                                  onChanged: (txt) {
                                    final v = int.tryParse(txt.trim());
                                    if (v != null && v >= 0) {
                                      _updateSet(s.copyWith(reps: v));
                                    }
                                  },
                                ),
                              ),
                              IconButton(
                                tooltip: 'Increase reps',
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 40,
                                ),
                                onPressed: () => _adjustSetReps(s, 1),
                                icon: const Icon(LucideIcons.plus, size: 16),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.xxs),
                    Row(
                      children: [
                        Text(
                          s.rpe != null ? 'RPE ${s.rpe}' : 'Optional RPE:',
                          style: text.labelSmall,
                        ),
                        const SizedBox(width: Gap.xs),
                        for (final rpeVal in [7, 8, 9, 10])
                          Padding(
                            padding: const EdgeInsets.only(right: Gap.xxs),
                            child: ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text('$rpeVal'),
                              selected: s.rpe == rpeVal,
                              onSelected: (sel) => _updateSet(
                                s.copyWith(
                                  rpe: sel ? rpeVal : null,
                                  clearRpe: !sel,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: Gap.md),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _exerciseIndex > 0
                    ? () => setState(() => _exerciseIndex--)
                    : null,
                icon: const Icon(LucideIcons.arrowLeft, size: 18),
                label: const Text('Previous'),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: _exerciseIndex < _exercises.length - 1
                  ? FilledButton.icon(
                      onPressed: () => setState(() => _exerciseIndex++),
                      icon: const Icon(LucideIcons.arrowRight, size: 18),
                      label: const Text('Next exercise'),
                    )
                  : FilledButton.icon(
                      onPressed: _phasePlan.cooldowns.isNotEmpty
                          ? _startCooldown
                          : _finishWorkout,
                      icon: Icon(
                        _phasePlan.cooldowns.isNotEmpty
                            ? LucideIcons.wind
                            : LucideIcons.check,
                        size: 18,
                      ),
                      label: Text(
                        _phasePlan.cooldowns.isNotEmpty
                            ? 'Cool-down'
                            : 'Finish workout',
                      ),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPrepPhaseView(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final isWarmup = _phase == _SessionPhase.warmup;
    final items = isWarmup ? _phasePlan.warmups : _phasePlan.cooldowns;
    final item = items[_prepIndex];

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.xxl),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Chip(
              avatar: Icon(
                isWarmup ? LucideIcons.flame : LucideIcons.wind,
                size: 16,
                color: isWarmup ? fit.calories : fit.water,
              ),
              label: Text(
                '${isWarmup ? 'Dynamic warm-up' : 'Static cool-down'} · ${_prepIndex + 1}/${items.length}',
              ),
            ),
            TextButton(
              onPressed: isWarmup ? _skipWarmup : _finishWorkout,
              child: Text(isWarmup ? 'Skip warm-up' : 'Skip cool-down'),
            ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        Card(
          color: colors.surfaceContainerHigh,
          child: Padding(
            padding: Insets.card,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        isWarmup ? 'Why warm up?' : 'Why stretch after?',
                        style: text.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const LearnScreen(initialTab: LearnTab.warmup),
                        ),
                      ),
                      child: const Text('Learn'),
                    ),
                  ],
                ),
                Text(
                  isWarmup
                      ? 'Dynamic warm-ups raise muscle temperature and prepare your exact working joints without hurting lifting strength. Save long static holds for after training.'
                      : 'Calm 20–30 second static holds on warm muscles release post-session tension and maintain healthy range of motion.',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        Text(item.name, style: text.headlineMedium),
        const SizedBox(height: Gap.xxs),
        Text(
          item.defaultReps,
          style: text.titleMedium?.copyWith(color: fit.accentText),
        ),
        if (item.imageAssetPaths.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          ClipRRect(
            borderRadius: Radii.cardBorder,
            child: SizedBox(
              height: 150,
              child: Row(
                children: item.imageAssetPaths
                    .map(
                      (path) => Expanded(
                        child: Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: Gap.xxs),
                          child: Image.asset(
                            path,
                            fit: BoxFit.cover,
                            cacheWidth: 320,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => Container(
                              color: colors.surfaceContainerHigh,
                              child: Icon(
                                LucideIcons.activity,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
        const SizedBox(height: Gap.md),
        Card(
          child: Padding(
            padding: Insets.card,
            child: Row(
              children: [
                ProgressRing(
                  progress: _prepTotal <= 0 ? 0 : _prepRemaining / _prepTotal,
                  color: isWarmup ? fit.calories : fit.water,
                  trackColor: fit.ringTrack,
                  stroke: 8,
                  size: 72,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('$_prepRemaining s', style: text.titleMedium),
                  ),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Step timer', style: text.titleMedium),
                      const SizedBox(height: Gap.xs),
                      FilledButton.tonalIcon(
                        onPressed: _togglePrepTimer,
                        icon: Icon(
                          _prepRunning ? LucideIcons.pause : LucideIcons.play,
                          size: 16,
                        ),
                        label: Text(
                          _prepRunning
                              ? 'Pause timer'
                              : (_prepRemaining == 0 ? 'Restart' : 'Start timer'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.md),
        ...item.instructions.asMap().entries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: Gap.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${entry.key + 1}. ',
                      style: text.labelLarge?.copyWith(color: fit.accentText),
                    ),
                    Expanded(
                      child: Text(entry.value, style: text.bodyMedium),
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: Gap.lg),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _advancePrepStep,
            icon: const Icon(LucideIcons.arrowRight, size: 18),
            label: Text(
              _prepIndex < items.length - 1
                  ? 'Next movement'
                  : (isWarmup ? 'Start workout' : 'Finish workout'),
            ),
          ),
        ),
      ],
    );
  }
}
