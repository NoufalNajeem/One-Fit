import '../../core/widgets/name_field.dart';

import 'dart:async';

import 'package:confetti/confetti.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/ble_provider.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/notification_service.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/ble_parsers.dart';
import '../../core/utils/health_calculators.dart';
import '../../core/utils/unit_converter.dart';
import '../../core/utils/workout_analytics.dart';
import '../../core/utils/workout_calories.dart';
import '../../core/widgets/progress_ring.dart';
import '../learn/learn_screen.dart';
import 'exercise_picker_sheet.dart';
import 'heart_rate_pill.dart';
import 'session_summary_sheet.dart';
import '../../core/utils/haptics.dart';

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
    this.resume = false,
  });

  final WorkoutSession session;
  final List<Exercise> exercises;
  final List<PlannedExercise> plannedExercises;
  final bool includeWarmup;
  final WorkoutRoutine? sourceRoutine;

  /// True when continuing a saved session: no ready screen, no warm-up, and
  /// the player picks up at the exercise and part it was left on.
  final bool resume;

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
  final ValueNotifier<int> _elapsed = ValueNotifier<int>(0);

  /// False until the person presses Start (new sessions only). The clock and
  /// the saved session begin at that moment, not when the screen opens.
  bool _started = false;
  bool _paused = false;
  bool _closing = false;
  late bool _includeWarmup;
  late TextEditingController _nameCtrl;
  Timer? _restTimer;
  int _restTotal = 90;
  int _restRemaining = 0;
  int _restElapsedThisBreak = 0;
  int? _lastActualRestSeconds;
  bool _restRunning = false;

  late double _weightStepKg;

  /// Average and peak from a Bluetooth heart rate monitor, while timed.
  final HeartRateStats _hrStats = HeartRateStats();
  final Map<String, TextEditingController> _weightControllers = {};
  final Map<String, TextEditingController> _repsControllers = {};

  late final ConfettiController _confetti = ConfettiController(
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _exercises = List<Exercise>.from(widget.exercises);
    ref.listenManual<BleDevicesState>(bleDevicesProvider, (prev, next) {
      if (next.bpm == null || next.bpmAt == prev?.bpmAt) return;
      if (_started && !_paused && !_closing) _hrStats.add(next.bpm!);
    });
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

    _includeWarmup = widget.includeWarmup;
    _nameCtrl = TextEditingController(
      text: _isCustom ? '' : (_session.dayLabel ?? _session.routineName),
    );

    if (widget.resume) {
      _orderExercisesLike(_session.exerciseOrder);
    }
    _phasePlan = _planPhases();

    if (widget.resume) {
      _started = true;
      _exerciseIndex = _exercises.isEmpty
          ? 0
          : _session.exerciseIndex.clamp(0, _exercises.length - 1);
      _phase = switch (_session.phase) {
        'warmup' when _phasePlan.warmups.isNotEmpty => _SessionPhase.warmup,
        'cooldown' when _phasePlan.cooldowns.isNotEmpty =>
          _SessionPhase.cooldown,
        _ => _SessionPhase.workout,
      };
      if (_phase != _SessionPhase.workout) {
        final list = _phase == _SessionPhase.warmup
            ? _phasePlan.warmups
            : _phasePlan.cooldowns;
        _initPrepTimerFor(list.first);
      }
      _elapsed.value = _session.elapsedSeconds;
      _startClock();
    } else {
      _phase = _SessionPhase.workout;
    }
  }

  bool get _isCustom => _session.routineId.startsWith('custom_session_');

  RoutinePhasePlan _planPhases() => HealthCalculators.selectWarmupAndCooldown(
    allExercises: _allExercisesById.values.toList(),
    routineExercises: _exercises,
  );

  /// Reorders [_exercises] to follow [order] (ids), keeping any extras last.
  void _orderExercisesLike(List<String> order) {
    if (order.isEmpty) return;
    final byId = {for (final e in _exercises) e.id: e};
    final sorted = <Exercise>[
      for (final id in order) ?byId.remove(id),
      ...byId.values,
    ];
    _exercises = sorted;
    final plannedById = {for (final p in _planned) p.exerciseId: p};
    _planned = [
      for (final e in _exercises)
        plannedById[e.id] ?? WorkoutAnalytics.plannedFor(e),
    ];
  }

  void _startClock() {
    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_started || _paused || !_session.isInProgress) return;
      _session = _session.copyWith(elapsedSeconds: _session.elapsedSeconds + 1);
      _elapsed.value = _session.elapsedSeconds;
      if (_session.elapsedSeconds % 10 == 0) unawaited(_save());
    });
  }

  /// Presses Start: the clock begins, the session is stored, and the
  /// warm-up (if chosen) comes first.
  Future<void> _start() async {
    if (_started) return;
    Haptics.medium();
    _session = _session.copyWith(
      startedAt: DateTime.now(),
      dayLabel: _isCustom && _nameCtrl.text.trim().isNotEmpty
          ? _nameCtrl.text.trim()
          : null,
    );
    _phasePlan = _planPhases();
    final warm =
        _includeWarmup &&
        _exercises.isNotEmpty &&
        _phasePlan.warmups.isNotEmpty;
    setState(() {
      _started = true;
      _exerciseIndex = 0;
      _prepIndex = 0;
      if (warm) {
        _phase = _SessionPhase.warmup;
        _initPrepTimerFor(_phasePlan.warmups.first);
      } else {
        _phase = _SessionPhase.workout;
      }
    });
    _startClock();
    await _save();
  }

  /// Stores the session together with where the person is in it.
  Future<void> _save() {
    if (!_started || _closing) return Future.value();
    _session = _session.copyWith(
      exerciseOrder: _exercises.map((e) => e.id).toList(),
      exerciseIndex: _exerciseIndex,
      phase: _phase.name,
    );
    return ref.read(workoutSessionsProvider.notifier).saveSession(_session);
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _elapsed.dispose();
    _nameCtrl.dispose();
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
        Haptics.medium();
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
      unawaited(_save());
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
        unawaited(_save());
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
    unawaited(_save());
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
    await _save();

    if (nextDone && _exercises.isNotEmpty) {
      Haptics.light();
      final planned = _plannedFor(_exercises[_exerciseIndex]);
      final restSecs = planned.restSeconds > 0
          ? planned.restSeconds
          : _session.defaultRestSeconds;
      _startRest(restSecs);
    }
  }

  Future<void> _updateSet(WorkoutSetLog updated) async {
    final updatedLogs = _session.setLogs.map((s) {
      if (s.exerciseId == updated.exerciseId &&
          s.setIndex == updated.setIndex) {
        return updated;
      }
      return s;
    }).toList();
    setState(() {
      _session = _session.copyWith(setLogs: updatedLogs);
    });
    await _save();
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
    await _save();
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
    final otherLogs = _session.setLogs.where(
      (s) => s.exerciseId != target.exerciseId,
    );
    _planModified = true;
    setState(() {
      _session = _session.copyWith(setLogs: [...otherLogs, ...reindexed]);
    });
    for (final s in reindexed) {
      _syncRepsControllerText(s);
    }
    await _save();
  }

  /// A small caption, then [-] [number box] [+]. The keyboard's Done key (or a
  /// tap anywhere else) ends typing, so no cursor is left blinking.
  Widget _numberStepper({
    required String caption,
    required TextEditingController controller,
    required bool decimal,
    required String decreaseTip,
    required String increaseTip,
    required VoidCallback onDecrease,
    required VoidCallback onIncrease,
    required ValueChanged<String> onChanged,
    String? hint,
  }) {
    final text = context.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: Gap.xxs, bottom: 2),
          child: Text(caption, style: text.labelSmall),
        ),
        Row(
          children: [
            IconButton(
              tooltip: decreaseTip,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
              onPressed: onDecrease,
              icon: const Icon(LucideIcons.minus, size: 16),
            ),
            Expanded(
              child: TextField(
                controller: controller,
                keyboardType: TextInputType.numberWithOptions(decimal: decimal),
                textInputAction: TextInputAction.done,
                textAlign: TextAlign.center,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]'),
                  ),
                ],
                decoration: InputDecoration(
                  isDense: true,
                  hintText: hint,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 12,
                  ),
                ),
                onChanged: onChanged,
                onSubmitted: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
              ),
            ),
            IconButton(
              tooltip: increaseTip,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
              onPressed: onIncrease,
              icon: const Icon(LucideIcons.plus, size: 16),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _pickAndAddExercise({bool swapCurrent = false}) async {
    final chosen = await showExercisePicker(
      context,
      title: swapCurrent ? 'Swap exercise' : 'Add exercise',
    );
    if (chosen == null || !mounted) return;
    _allExercisesById[chosen.id] = chosen;

    final plannedItem = WorkoutAnalytics.plannedFor(chosen);
    final history = ref.read(workoutSessionsProvider);
    final newLogs = WorkoutAnalytics.buildInitialSetLogsForSession(
      routineId: _session.routineId,
      plannedExercises: [plannedItem],
      exerciseById: _allExercisesById,
      historySessions: history,
      startingSets: 1,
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
        final withoutOld = _session.setLogs
            .where((s) => s.exerciseId != oldEx.id)
            .toList();
        _session = _session.copyWith(setLogs: [...withoutOld, ...newLogs]);
      } else {
        _exercises.add(chosen);
        _planned.add(plannedItem);
        _session = _session.copyWith(
          setLogs: [..._session.setLogs, ...newLogs],
        );
        _exerciseIndex = _exercises.length - 1;
      }
    });
    await _save();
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
              child: Text(
                '$step kg (${(step * 2).toStringAsFixed(step == 1.25 ? 1 : 0)} lb)',
              ),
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
        Haptics.medium();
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
          Haptics.selection();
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
    if (_session.completedSets == 0) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dlgCtx) => AlertDialog(
          title: const Text('No sets logged'),
          content: const Text(
            'You have not marked any set as done. Discard this workout, or keep going?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlgCtx, false),
              child: const Text('Keep going'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dlgCtx, true),
              child: const Text('Discard workout'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
      _closing = true;
      _finishActiveRestInterval();
      _elapsedTimer?.cancel();
      _prepTimer?.cancel();
      await ref
          .read(workoutSessionsProvider.notifier)
          .discardSession(_session.id);
      if (mounted) Navigator.of(context).pop();
      return;
    }

    _closing = true;
    _finishActiveRestInterval();
    _elapsedTimer?.cancel();
    _prepTimer?.cancel();

    final estKcal = WorkoutCalories.sessionKcal(
      session: _session,
      exerciseById: _allExercisesById,
      profile: ref.read(userProfileProvider),
    );
    final finished = _session.copyWith(
      finishedAt: DateTime.now(),
      estimatedCalories: estKcal,
      avgHeartRateBpm: _hrStats.average,
      maxHeartRateBpm: _hrStats.maximum,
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
        await ref
            .read(routinesProvider.notifier)
            .saveRoutine(
              r.copyWith(
                plannedExercises: syncedPlanned,
                exerciseIds: _exercises.map((e) => e.id).toList(),
              ),
            );
      }
    }

    if (mounted && _isCustom && _exercises.isNotEmpty) {
      final name = await showDialog<String>(
        context: context,
        builder: (_) =>
            _SaveRoutineDialog(initialName: _session.dayLabel ?? 'My workout'),
      );
      if (name != null && name.trim().isNotEmpty) {
        await ref
            .read(routinesProvider.notifier)
            .saveRoutine(
              WorkoutRoutine(
                id: 'routine_${DateTime.now().microsecondsSinceEpoch}',
                name: name.trim(),
                exerciseIds: _exercises.map((e) => e.id).toList(),
                weekdays: const [],
                preferredHour: 18,
                preferredMinute: 0,
                createdAt: DateTime.now(),
                plannedExercises: [
                  for (final ex in _exercises)
                    _plannedFor(ex)
                        .copyWith(targetSets: _setsFor(ex.id).length),
                ],
              ),
            );
      }
    }

    if (!mounted) return;
    Haptics.medium();
    if (!MediaQuery.disableAnimationsOf(context)) {
      _confetti.play();
    }

    final allSessions = ref.read(workoutSessionsProvider);
    final nameById = {for (final e in _allExercisesById.values) e.id: e.name};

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

    final Widget body;
    if (!_started) {
      body = _buildReadyView(context);
    } else if (_phase != _SessionPhase.workout) {
      body = _buildPrepPhaseView(context);
    } else if (_exercises.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.dumbbell, size: 36, color: fit.accentText),
              const SizedBox(height: Gap.sm),
              Text('Custom workout', style: text.headlineMedium),
              const SizedBox(height: Gap.xs),
              Text(
                'Add your first exercise whenever you are ready.',
                style: text.bodyMedium,
                textAlign: TextAlign.center,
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
      );
    } else {
      body = _buildWorkoutPhaseView(context, units, allSessions);
    }

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && _started && !_closing) unawaited(_save());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isCustom && _session.dayLabel == null
                ? 'Custom workout'
                : (_session.dayLabel ?? _session.routineName),
          ),
          actions: [
            if (_started) ...[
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
          ],
        ),
        body: Stack(
          children: [
            Column(
              children: [
                if (_started) _buildStatusBar(context),
                Expanded(child: body),
              ],
            ),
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
      ),
    );
  }

  String _clock(int secs) =>
      '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';

  /// Time, estimated calories and pause, shown above every part of a session.
  Widget _buildStatusBar(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final profile = ref.watch(userProfileProvider);
    final ble = ref.watch(bleDevicesProvider);
    final bpm = ble.heartRate.isConnected ? ble.bpm : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xxs, Gap.sm, 0),
      child: ValueListenableBuilder<int>(
        valueListenable: _elapsed,
        builder: (_, secs, _) {
          final kcal = WorkoutCalories.sessionKcal(
            session: _session,
            exerciseById: _allExercisesById,
            profile: profile,
            elapsedSeconds: secs,
          );
          return Semantics(
            label:
                'Workout time ${_clock(secs)}, about $kcal calories burned${bpm != null ? ', heart rate $bpm' : ''}${_paused ? ', paused' : ''}',
            child: Row(
              children: [
                Expanded(
                  child: ExcludeSemantics(
                    child: Wrap(
                      spacing: Gap.md,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.timer, size: 18, color: fit.steps),
                            const SizedBox(width: Gap.xxs),
                            Text(_clock(secs), style: text.titleMedium),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.flame,
                              size: 18,
                              color: fit.calories,
                            ),
                            const SizedBox(width: Gap.xxs),
                            Text('~$kcal kcal', style: text.titleMedium),
                          ],
                        ),
                        if (bpm != null)
                          HeartRatePill(
                            bpm: bpm,
                            age: profile.ageAtYear(DateTime.now().year),
                          ),
                      ],
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => _paused = !_paused),
                  icon: Icon(
                    _paused ? LucideIcons.play : LucideIcons.pause,
                    size: 16,
                  ),
                  label: Text(_paused ? 'Resume timer' : 'Pause'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _removeFromReady(Exercise ex) {
    setState(() {
      final idx = _exercises.indexWhere((e) => e.id == ex.id);
      if (idx < 0) return;
      _exercises.removeAt(idx);
      _planned = _planned.where((p) => p.exerciseId != ex.id).toList();
      _session = _session.copyWith(
        setLogs: _session.setLogs.where((l) => l.exerciseId != ex.id).toList(),
      );
      _exerciseIndex = 0;
    });
  }

  /// Shown before a new session: nothing is timed or stored until Start.
  Widget _buildReadyView(BuildContext context) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.xxl),
      children: [
        Text(
          _isCustom ? 'Custom workout' : _session.routineName,
          style: text.headlineMedium,
        ),
        const SizedBox(height: Gap.xxs),
        Text(
          'The timer starts when you press Start.',
          style: text.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        if (_isCustom) ...[
          const SizedBox(height: Gap.md),
          NameField(
            controller: _nameCtrl,
            label: 'Workout name (optional)',
            dialogTitle: 'Workout name',
            hint: 'Chest and triceps',
          ),
        ],
        const SizedBox(height: Gap.md),
        Text(
          _exercises.isEmpty ? 'Exercises' : 'Exercises (${_exercises.length})',
          style: text.titleMedium,
        ),
        const SizedBox(height: Gap.xs),
        if (_exercises.isEmpty)
          Card(
            child: Padding(
              padding: Insets.card,
              child: Text(
                'No exercises yet. Add some now, or after you start.',
                style: text.bodyMedium,
              ),
            ),
          )
        else
          for (final ex in _exercises)
            Card(
              child: ListTile(
                title: Text(ex.name),
                subtitle: Text(
                  '${_plannedFor(ex).targetSets} sets, ${ex.defaultReps}',
                  style: text.bodyMedium,
                ),
                trailing: IconButton(
                  tooltip: 'Remove ${ex.name}',
                  icon: const Icon(LucideIcons.x, size: 18),
                  onPressed: () => _removeFromReady(ex),
                ),
              ),
            ),
        const SizedBox(height: Gap.xs),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => _pickAndAddExercise(),
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Add exercise'),
          ),
        ),
        const SizedBox(height: Gap.md),
        Text('Rest between sets', style: text.titleMedium),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          children: [
            for (final sec in [60, 90, 120, 180])
              ChoiceChip(
                label: Text('${sec}s'),
                selected: _session.defaultRestSeconds == sec,
                onSelected: (_) => setState(
                  () => _session = _session.copyWith(defaultRestSeconds: sec),
                ),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Dynamic warm-up first'),
          value: _includeWarmup,
          onChanged: (v) => setState(() => _includeWarmup = v),
        ),
        const SizedBox(height: Gap.sm),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _start,
            icon: const Icon(LucideIcons.play, size: 18),
            label: const Text('Start workout'),
          ),
        ),
        const SizedBox(height: Gap.xs),
        Text(
          'Calories burned are estimated from your weight, height, age, the sets and reps you log, and the time you take.',
          style: text.labelSmall?.copyWith(color: fit.accentText),
        ),
      ],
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
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: Gap.sm,
          children: [
            Text(
              'Exercise ${_exerciseIndex + 1} of ${_exercises.length}',
              style: text.labelSmall,
            ),
            Text(
              '~${WorkoutCalories.exerciseKcal(exerciseId: ex.id, session: _session, exerciseById: _allExercisesById, profile: ref.read(userProfileProvider)).round()} kcal in this exercise',
              style: text.labelLarge?.copyWith(color: fit.calories),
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
              Flexible(
                child: Text(
                  'Target: $overloadHint',
                  style: text.labelLarge?.copyWith(color: fit.steps),
                ),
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
                    progress: _restTotal <= 0 ? 0 : _restRemaining / _restTotal,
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
            Expanded(
              child: Text(
                'Sets (target ${planned.formattedReps}${sets.firstOrNull?.isTimed == true ? 's' : ''})',
                style: text.titleMedium,
              ),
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

          final kcalText = s.completed
              ? '+${WorkoutCalories.setKcal(set: s, exercise: ex, profile: ref.read(userProfileProvider)).round()} kcal'
              : null;

          final weightField = _numberStepper(
            caption: units == UnitSystem.imperial ? 'lb' : 'kg',
            controller: wCtrl,
            decimal: true,
            hint: '—',
            decreaseTip: 'Decrease weight',
            increaseTip: 'Increase weight',
            onDecrease: () => _adjustSetWeight(s, -stepDisplay, units),
            onIncrease: () => _adjustSetWeight(s, stepDisplay, units),
            onChanged: (txt) {
              final v = double.tryParse(txt.trim().replaceAll(',', '.'));
              final kg = v == null
                  ? null
                  : (units == UnitSystem.imperial
                        ? UnitConverter.lbToKg(v)
                        : v);
              _updateSet(s.copyWith(weightKg: kg, clearWeight: kg == null));
            },
          );
          final repsField = _numberStepper(
            caption: s.isTimed ? 'seconds' : 'reps',
            controller: rCtrl,
            decimal: false,
            decreaseTip: 'Decrease reps',
            increaseTip: 'Increase reps',
            onDecrease: () => _adjustSetReps(s, -1),
            onIncrease: () => _adjustSetReps(s, 1),
            onChanged: (txt) {
              final v = int.tryParse(txt.trim());
              if (v != null && v >= 0) _updateSet(s.copyWith(reps: v));
            },
          );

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
                        // Wraps instead of overflowing on narrow phones or
                        // with large text.
                        Expanded(
                          child: Wrap(
                            spacing: Gap.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Set ${s.setIndex + 1}',
                                style: text.titleMedium,
                              ),
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(s.setType.label),
                                onPressed: () async {
                                  final next =
                                      SetType.values[(s.setType.index + 1) %
                                          SetType.values.length];
                                  await _updateSet(s.copyWith(setType: next));
                                },
                              ),
                              if (kcalText != null)
                                Text(
                                  kcalText,
                                  style: text.labelLarge?.copyWith(
                                    color: fit.calories,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (sets.length > 1)
                          IconButton(
                            tooltip: 'Delete set',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 40,
                              minHeight: 40,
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
                    // Side by side when there is room, stacked when not.
                    LayoutBuilder(
                      builder: (context, c) {
                        final scale = MediaQuery.textScalerOf(context)
                            .scale(1.0);
                        final stack = c.maxWidth < 270 * scale;
                        if (s.isTimed) return repsField;
                        if (stack) {
                          return Column(
                            children: [
                              weightField,
                              const SizedBox(height: Gap.xs),
                              repsField,
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: weightField),
                            const SizedBox(width: Gap.sm),
                            Expanded(child: repsField),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: Gap.xs),
                    Wrap(
                      spacing: Gap.xxs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: Gap.xxs),
                          child: Text(
                            s.rpe != null ? 'RPE ${s.rpe}' : 'Optional RPE:',
                            style: text.labelSmall,
                          ),
                        ),
                        for (final rpeVal in [7, 8, 9, 10])
                          ChoiceChip(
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
                    ? () {
                        setState(() => _exerciseIndex--);
                        unawaited(_save());
                      }
                    : null,
                icon: const Icon(LucideIcons.arrowLeft, size: 18),
                label: const Text('Previous'),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: _exerciseIndex < _exercises.length - 1
                  ? FilledButton.icon(
                      onPressed: () {
                        setState(() => _exerciseIndex++);
                        unawaited(_save());
                      },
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: Gap.xxs,
                          ),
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
                              : (_prepRemaining == 0
                                    ? 'Restart'
                                    : 'Start timer'),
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
                Expanded(child: Text(entry.value, style: text.bodyMedium)),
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
                  : (isWarmup ? 'Begin main workout' : 'Finish workout'),
            ),
          ),
        ),
      ],
    );
  }
}

/// Asks for a name when a custom workout is saved as a routine.
class _SaveRoutineDialog extends StatefulWidget {
  const _SaveRoutineDialog({required this.initialName});

  final String initialName;

  @override
  State<_SaveRoutineDialog> createState() => _SaveRoutineDialogState();
}

class _SaveRoutineDialogState extends State<_SaveRoutineDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save as a routine?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Keep these exercises and sets so you can start the same workout again.',
          ),
          const SizedBox(height: Gap.sm),
          TextField(
            controller: _ctrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Routine name'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: const Text('Save routine'),
        ),
      ],
    );
  }
}
