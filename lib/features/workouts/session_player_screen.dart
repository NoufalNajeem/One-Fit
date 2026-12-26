import 'package:clock/clock.dart';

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
import '../../core/widgets/exercise_thumb.dart';
import '../../core/widgets/progress_ring.dart';
import '../learn/learn_screen.dart';
import 'exercise_picker_sheet.dart';
import 'heart_rate_pill.dart';
import 'routine_builder_page.dart';
import 'move_guide.dart';
import 'session_summary_sheet.dart';
import '../../core/utils/workout_log_order.dart';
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

  /// How many players are open (0 or 1), so a tap on the workout
  /// notification does not open a second one.
  static int openCount = 0;

  @override
  ConsumerState<SessionPlayerScreen> createState() =>
      _SessionPlayerScreenState();
}

/// Column titles above the set rows.
class _SetTableHeader extends StatelessWidget {
  const _SetTableHeader({required this.weightUnit, required this.repsLabel});

  final String weightUnit;
  final String repsLabel;

  @override
  Widget build(BuildContext context) {
    final style = context.text.labelSmall;
    Widget cell(String t, {int flex = 0, double? width}) {
      final child = Text(t, textAlign: TextAlign.center, style: style);
      return width != null
          ? SizedBox(width: width, child: child)
          : Expanded(flex: flex, child: child);
    }

    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.xxs, vertical: 2),
        child: Row(
          children: [
            cell('SET', width: 44),
            cell('PREVIOUS', flex: 3),
            const SizedBox(width: Gap.xxs),
            cell(weightUnit, flex: 2),
            const SizedBox(width: Gap.xs),
            cell(repsLabel, flex: 2),
            const SizedBox(width: Gap.xs),
            SizedBox(
              width: 44,
              child: Icon(
                LucideIcons.check,
                size: 14,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionPlayerScreenState extends ConsumerState<SessionPlayerScreen>
    with WidgetsBindingObserver {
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
    SessionPlayerScreen.openCount++;
    WidgetsBinding.instance.addObserver(this);
    _session = widget.session;
    _exercises = List<Exercise>.from(widget.exercises);
    ref.listenManual<BleDevicesState>(bleDevicesProvider, (prev, next) {
      if (next.bpm == null || next.bpmAt == prev?.bpmAt) return;
      if (_started && !_paused && !_closing) _hrStats.add(next.bpm!);
    });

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
      // The clock kept running while the person was away (up to a limit).
      _session = _session.advanceClock(clock.now());
      // A session saved while paused (or before this version) restarts now.
      if (_session.lastTickAt == null) {
        _session = _session.copyWith(lastTickAt: clock.now());
      }
      _elapsed.value = _session.elapsedSeconds;
      _startClock();
      NotificationService.instance.cancelWorkoutInProgress();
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
      _tick();
      if (_session.elapsedSeconds % 10 == 0) unawaited(_save());
    });
  }

  /// Counts from the wall clock, so time keeps adding up even when ticks
  /// stop (screen off, app in the background).
  void _tick() {
    _session = _session.advanceClock(clock.now());
    _elapsed.value = _session.elapsedSeconds;
  }

  /// The part of a second already run when Pause was pressed, so it is not
  /// lost on Resume.
  Duration _pauseCarry = Duration.zero;

  void _togglePause() {
    setState(() {
      final now = clock.now();
      if (_paused) {
        _session = _session.copyWith(lastTickAt: now.subtract(_pauseCarry));
      } else {
        _tick();
        final tick = _session.lastTickAt;
        _pauseCarry = tick == null ? Duration.zero : now.difference(tick);
        if (_pauseCarry.isNegative || _pauseCarry.inSeconds > 0) {
          _pauseCarry = Duration.zero;
        }
        _session = _session.copyWith(lastTickAt: null);
      }
      _paused = !_paused;
    });
    unawaited(_save());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_started || _closing || !_session.isInProgress) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!_paused) _tick();
      unawaited(_save());
      NotificationService.instance.showWorkoutInProgress(
        name: _session.dayLabel ?? _session.routineName,
        elapsedSeconds: _session.elapsedSeconds,
        exercise: _nextExerciseName(),
      );
    } else if (state == AppLifecycleState.resumed) {
      if (!_paused) setState(_tick);
      NotificationService.instance.cancelWorkoutInProgress();
    }
  }

  /// The first exercise with a set still to do.
  String? _nextExerciseName() {
    for (final ex in _exercises) {
      if (_setsFor(ex.id).any((s) => !s.completed)) return ex.name;
    }
    return null;
  }

  /// Presses Start: the clock begins, the session is stored, and the
  /// warm-up (if chosen) comes first.
  Future<void> _start() async {
    if (_started) return;
    Haptics.medium();
    _session = _session.copyWith(
      startedAt: clock.now(),
      lastTickAt: clock.now(),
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
    SessionPlayerScreen.openCount--;
    WidgetsBinding.instance.removeObserver(this);
    _elapsedTimer?.cancel();
    _elapsed.dispose();
    _nameCtrl.dispose();
    _restTimer?.cancel();
    _restOverTimer?.cancel();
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

  /// Every exercise still to do is open (its sets showing) unless the
  /// person closed it; finished ones close and move to the bottom unless
  /// the person opened one again.
  final _closedIds = <String>{};
  final _reopenedDoneIds = <String>{};

  bool _allDone(String id) {
    final sets = _setsFor(id);
    return sets.isNotEmpty && sets.every((s) => s.completed);
  }

  bool _isOpen(String id) =>
      _allDone(id) ? _reopenedDoneIds.contains(id) : !_closedIds.contains(id);

  void _setOpen(String id, bool open) => setState(() {
    if (_allDone(id)) {
      open ? _reopenedDoneIds.add(id) : _reopenedDoneIds.remove(id);
    } else {
      open ? _closedIds.remove(id) : _closedIds.add(id);
    }
  });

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
          completedAt: nextDone ? clock.now() : null,
          actualRestSeconds: restTakenForThisSet ?? s.actualRestSeconds,
        );
      }
      return s;
    }).toList();

    setState(() {
      _session = _session.copyWith(setLogs: updatedLogs);
      // Last set of this exercise done: it closes and moves to the bottom.
      if (nextDone &&
          updatedLogs
              .where((s) => s.exerciseId == target.exerciseId)
              .every((s) => s.completed)) {
        _reopenedDoneIds.remove(target.exerciseId);
      }
    });
    await _save();

    final exIdx = _exercises.indexWhere((e) => e.id == target.exerciseId);
    if (nextDone && exIdx >= 0) {
      Haptics.light();
      _exerciseIndex = exIdx;
      final planned = _plannedFor(_exercises[exIdx]);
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

  Future<void> _addSetTo(Exercise ex) async {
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
  /// One set as one compact row: type badge, previous, weight, reps, done.
  /// Swipe left to delete (when there is more than one set).
  Widget _setRow(
    WorkoutSetLog s, {
    required bool canDelete,
    required UnitSystem units,
    WorkoutSetLog? prev,
  }) {
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final wCtrl = _weightCtrlFor(s, units);
    final rCtrl = _repsCtrlFor(s);
    final prevText = prev == null
        ? '—'
        : (prev.weightKg != null && prev.weightKg! > 0
              ? '${UnitConverter.formatWeight(prev.weightKg!, units).replaceAll(' ', '')} × ${prev.reps}'
              : '${prev.reps}${prev.isTimed ? ' s' : ''}');
    final badge = switch (s.setType) {
      SetType.working => '${s.setIndex + 1}',
      SetType.warmup => 'W',
      SetType.dropSet => 'D',
      SetType.failure => 'F',
    };
    final badgeColor = switch (s.setType) {
      SetType.working => colors.onSurface,
      SetType.warmup => fit.fat,
      SetType.dropSet => fit.carbs,
      SetType.failure => colors.error,
    };

    Widget field(
      TextEditingController c, {
      required bool decimal,
      required String label,
      required ValueChanged<String> onChanged,
      String? hint,
    }) => Semantics(
      label: label,
      textField: true,
      child: TextField(
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        textInputAction: TextInputAction.done,
        textAlign: TextAlign.center,
        style: text.titleMedium,
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]'),
          ),
        ],
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          filled: true,
          fillColor: s.completed
              ? Colors.transparent
              : colors.surfaceContainerHigh,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Gap.xs),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 2,
            vertical: 10,
          ),
        ),
        onChanged: onChanged,
        onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      ),
    );

    final row = Container(
      margin: const EdgeInsets.only(bottom: 2),
      padding: const EdgeInsets.symmetric(horizontal: Gap.xxs, vertical: 4),
      decoration: BoxDecoration(
        color: s.completed ? fit.steps.withValues(alpha: 0.14) : null,
        borderRadius: BorderRadius.circular(Gap.xs),
      ),
      child: Row(
        children: [
          // Set type: tap the badge to change it.
          SizedBox(
            width: 44,
            child: PopupMenuButton<SetType>(
              tooltip: 'Set ${s.setIndex + 1}, ${s.setType.label}. Change type',
              initialValue: s.setType,
              onSelected: (t) => _updateSet(s.copyWith(setType: t)),
              itemBuilder: (_) => [
                for (final t in SetType.values)
                  PopupMenuItem(value: t, child: Text(t.label)),
              ],
              child: Container(
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(Gap.xs),
                ),
                child: Text(
                  badge,
                  style: text.titleSmall?.copyWith(color: badgeColor),
                ),
              ),
            ),
          ),
          // Previous: tap to copy it into this set.
          Expanded(
            flex: 3,
            child: InkWell(
              borderRadius: BorderRadius.circular(Gap.xs),
              onTap: prev == null
                  ? null
                  : () {
                      final kg = prev.weightKg;
                      final copied = s.copyWith(
                        weightKg: kg,
                        clearWeight: kg == null,
                        reps: prev.reps,
                      );
                      _syncWeightControllerText(copied, units);
                      _syncRepsControllerText(copied);
                      _updateSet(
                        s.copyWith(
                          weightKg: kg,
                          clearWeight: kg == null,
                          reps: prev.reps,
                        ),
                      );
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.xs),
                child: Text(
                  prevText,
                  textAlign: TextAlign.center,
                  style: text.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          const SizedBox(width: Gap.xxs),
          Expanded(
            flex: 2,
            child: s.isTimed
                ? Center(child: Text('—', style: text.titleMedium))
                : field(
                    wCtrl,
                    decimal: true,
                    hint: '—',
                    label: 'Set ${s.setIndex + 1} weight',
                    onChanged: (txt) {
                      final v = double.tryParse(
                        txt.trim().replaceAll(',', '.'),
                      );
                      final kg = v == null
                          ? null
                          : (units == UnitSystem.imperial
                                ? UnitConverter.lbToKg(v)
                                : v);
                      _updateSet(
                        s.copyWith(weightKg: kg, clearWeight: kg == null),
                      );
                    },
                  ),
          ),
          const SizedBox(width: Gap.xs),
          Expanded(
            flex: 2,
            child: field(
              rCtrl,
              decimal: false,
              label: 'Set ${s.setIndex + 1} ${s.isTimed ? 'seconds' : 'reps'}',
              onChanged: (txt) {
                final v = int.tryParse(txt.trim());
                if (v != null && v >= 0) _updateSet(s.copyWith(reps: v));
              },
            ),
          ),
          const SizedBox(width: Gap.xs),
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton.filled(
              tooltip: s.completed ? 'Completed' : 'Mark set done',
              style: IconButton.styleFrom(
                backgroundColor: s.completed
                    ? fit.steps
                    : colors.surfaceContainerHigh,
                foregroundColor: s.completed
                    ? colors.surface
                    : colors.onSurfaceVariant,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Gap.xs),
                ),
              ),
              onPressed: () => _toggleSet(s),
              icon: const Icon(LucideIcons.check, size: 20),
            ),
          ),
        ],
      ),
    );

    if (!canDelete) return row;
    return Dismissible(
      key: ValueKey('set-${s.exerciseId}-${s.setIndex}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: Gap.md),
        decoration: BoxDecoration(
          color: colors.error.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(Gap.xs),
        ),
        child: Icon(LucideIcons.trash2, color: colors.error),
      ),
      onDismissed: (_) => _deleteSet(s),
      child: row,
    );
  }

  Future<void> _pickAndAddExercise({Exercise? swap}) async {
    final swapCurrent = swap != null;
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
      final swapAt = swap == null
          ? -1
          : _exercises.indexWhere((e) => e.id == swap.id);
      if (swapAt >= 0) {
        final oldEx = _exercises[swapAt];
        _exercises[swapAt] = chosen;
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

  /// Removes [ex] from this workout (asks first when sets are done).
  Future<void> _removeExercise(Exercise ex) async {
    final done = _setsFor(ex.id).where((s) => s.completed).length;
    if (done > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dlg) => AlertDialog(
          title: Text('Remove ${ex.name}?'),
          content: Text(
            '$done done ${done == 1 ? 'set' : 'sets'} will be removed from '
            'this workout.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlg, false),
              child: const Text('Keep'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dlg, true),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    _planModified = true;
    setState(() {
      _exercises.removeWhere((e) => e.id == ex.id);
      _planned = _planned.where((p) => p.exerciseId != ex.id).toList();
      _session = _session.copyWith(
        setLogs: _session.setLogs.where((l) => l.exerciseId != ex.id).toList(),
      );
      _exerciseIndex = 0;
    });
    await _save();
  }

  /// Asks, then throws the workout away.
  Future<void> _discardWorkout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: const Text('Discard workout?'),
        content: const Text(
          'The time and every set logged in this workout will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, false),
            child: const Text('Keep going'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlg, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _closing = true;
    _finishActiveRestInterval();
    _elapsedTimer?.cancel();
    _prepTimer?.cancel();
    await NotificationService.instance.cancelWorkoutInProgress();
    await ref
        .read(workoutSessionsProvider.notifier)
        .discardSession(_session.id);
    if (mounted) Navigator.of(context).pop();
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

  void _startRest(int seconds) {
    _finishActiveRestInterval();
    setState(() {
      _restTotal = seconds;
      _restRemaining = seconds;
      _restElapsedThisBreak = 0;
      _restRunning = true;
    });
    _restOverTimer?.cancel();
    _restJustEnded = false;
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
        _alertRestOver();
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

    if (!_paused) _tick();
    _closing = true;
    _finishActiveRestInterval();
    _elapsedTimer?.cancel();
    _prepTimer?.cancel();
    unawaited(NotificationService.instance.cancelWorkoutInProgress());

    final estKcal = WorkoutCalories.sessionKcal(
      session: _session,
      exerciseById: _allExercisesById,
      profile: ref.read(userProfileProvider),
    );
    final finished = _session.copyWith(
      lastTickAt: null,
      finishedAt: clock.now(),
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
                id: 'routine_${clock.now().microsecondsSinceEpoch}',
                name: name.trim(),
                exerciseIds: _exercises.map((e) => e.id).toList(),
                weekdays: const [],
                preferredHour: 18,
                preferredMinute: 0,
                createdAt: clock.now(),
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
          suggestedStretches: _phasePlan.cooldowns,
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
          // Once started, going back only minimises the workout: the clock
          // keeps running and a bar at the bottom of the app brings it back.
          leading: _started
              ? IconButton(
                  tooltip: 'Minimise workout',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(LucideIcons.chevronDown),
                )
              : null,
          title: Text(
            _isCustom && _session.dayLabel == null
                ? 'Custom workout'
                : (_session.dayLabel ?? _session.routineName),
          ),
          actions: [
            if (!_started && _canEditRoutine)
              IconButton(
                tooltip: 'Edit routine',
                onPressed: _editRoutine,
                icon: const Icon(LucideIcons.pencil),
              ),
            if (_started) ...[
              TextButton(
                onPressed: _finishWorkout,
                child: const Text('Finish workout'),
              ),
              PopupMenuButton<String>(
                tooltip: 'More',
                icon: const Icon(LucideIcons.ellipsisVertical),
                onSelected: (v) {
                  if (v == 'reorder') _reorderExercises();
                  if (v == 'discard') _discardWorkout();
                },
                itemBuilder: (_) => [
                  if (_exercises.length > 1)
                    const PopupMenuItem(
                      value: 'reorder',
                      child: Text('Reorder exercises'),
                    ),
                  const PopupMenuItem(
                    value: 'discard',
                    child: Text('Discard workout'),
                  ),
                ],
              ),
            ],
          ],
        ),
        bottomNavigationBar:
            _started && _phase == _SessionPhase.workout && _exercises.isNotEmpty
            ? _buildActionBar(context)
            : null,
        body: Stack(
          children: [
            Column(
              children: [
                if (_started) _buildStatusBar(context),
                // Rest stays pinned under the timer, never scrolled away.
                if (_started &&
                    _phase == _SessionPhase.workout &&
                    (_restRunning || _restJustEnded))
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
                    child: _restRow(context),
                  ),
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

  static final ButtonStyle _compact = TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: Gap.xs),
    minimumSize: const Size(44, 44),
  );

  /// The main actions where thumbs rest: add an exercise, and finish.
  /// Stretches are suggested on the summary after finishing.
  Widget _buildActionBar(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.sm, Gap.xs, Gap.sm, Gap.xs),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => _pickAndAddExercise(),
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Add exercise'),
                  ),
                ),
              ),
              const SizedBox(width: Gap.xs),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _finishWorkout,
                  icon: const Icon(LucideIcons.check, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Finish workout'),
                  ),
                ),
              ),
            ],
          ),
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
                            age: profile.ageAtYear(clock.now().year),
                          ),
                      ],
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _togglePause,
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

  /// The routine this session came from, kept up to date when the order
  /// changes or the routine is edited from here.
  late WorkoutRoutine? _routine = widget.sourceRoutine;

  /// Week-day plans are edited in the week editor, not here.
  bool get _canEditRoutine =>
      _routine != null &&
      !_routine!.isTemplate &&
      !_routine!.id.startsWith('week_day_');

  /// Moves an exercise before Start and saves the new order to the routine.
  Future<void> _reorderReady(int oldIndex, int newIndex) async {
    setState(() {
      final moved = _exercises.removeAt(oldIndex);
      _exercises.insert(newIndex.clamp(0, _exercises.length), moved);
      final byId = {for (final p in _planned) p.exerciseId: p};
      _planned = [
        for (final e in _exercises)
          byId[e.id] ?? WorkoutAnalytics.plannedFor(e),
      ];
    });
    final r = _routine;
    if (r == null || r.isTemplate) return;
    final order = _exercises.map((e) => e.id).toList();
    final plans = {
      for (final p in r.effectivePlannedExercises) p.exerciseId: p,
    };
    final updated = r.copyWith(
      exerciseIds: [
        ...order.where(r.effectiveExerciseIds.contains),
        ...r.effectiveExerciseIds.where((id) => !order.contains(id)),
      ],
      plannedExercises: r.plannedExercises.isEmpty
          ? r.plannedExercises
          : [
              for (final id in order)
                if (plans[id] != null) plans[id]!,
              for (final p in r.plannedExercises)
                if (!order.contains(p.exerciseId)) p,
            ],
    );
    _routine = updated;
    await ref.read(routinesProvider.notifier).saveRoutine(updated);
  }

  /// Opens the routine editor, then shows the edited routine here.
  Future<void> _editRoutine() async {
    final r = _routine;
    if (r == null) return;
    final all = await ref.read(bundledExercisesProvider.future);
    if (!mounted) return;
    await showRoutineBuilder(context, ref, all, editing: r);
    if (!mounted) return;
    final updated = ref
        .read(routinesProvider)
        .where((x) => x.id == r.id)
        .firstOrNull;
    if (updated == null) return;
    final byId = {for (final e in all) e.id: e};
    for (final e in all) {
      _allExercisesById[e.id] = e;
    }
    final planned = updated.effectivePlannedExercises;
    setState(() {
      _routine = updated;
      _planned = List<PlannedExercise>.from(planned);
      _exercises = planned
          .map((p) => byId[p.exerciseId])
          .whereType<Exercise>()
          .toList();
      _session = _session.copyWith(
        dayLabel: updated.displayLabel,
        setLogs: WorkoutAnalytics.buildInitialSetLogsForSession(
          routineId: updated.id,
          plannedExercises: planned,
          exerciseById: _allExercisesById,
          historySessions: ref.read(workoutSessionsProvider),
          startingSets: 1,
        ),
      );
      _phasePlan = _planPhases();
    });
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
        // The name is in the bar at the top; no second heading here.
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
        if (_exercises.length > 1)
          Text('Drag the handle to change the order.', style: text.labelSmall),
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
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _exercises.length,
            onReorderItem: _reorderReady,
            itemBuilder: (_, i) {
              final ex = _exercises[i];
              return Card(
                key: ValueKey('ready-${ex.id}'),
                margin: const EdgeInsets.only(bottom: Gap.xs),
                child: ListTile(
                  contentPadding: const EdgeInsets.only(left: Gap.xxs),
                  leading: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: Semantics(
                          label: 'Drag to move ${ex.name}',
                          child: Padding(
                            padding: const EdgeInsets.all(Gap.xs),
                            child: Icon(
                              LucideIcons.gripVertical,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      ExerciseThumb(exercise: ex, size: 44),
                    ],
                  ),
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
              );
            },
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

  /// Every exercise on one page, each with its sets, like a training log.
  Widget _buildWorkoutPhaseView(
    BuildContext context,
    UnitSystem units,
    List<WorkoutSession> allSessions,
  ) {
    final text = context.text;
    final done = _session.completedSets;
    final total = _session.setLogs.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.xxl),
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Gap.xs, bottom: Gap.xxs),
          child: Text(
            '${_exercises.length} '
            '${_exercises.length == 1 ? 'exercise' : 'exercises'} · '
            '$done of $total sets done',
            style: text.labelMedium,
          ),
        ),
        for (final (i, ex) in workoutLogOrder(
          _exercises,
          _session.setLogs,
        ).indexed)
          _isOpen(ex.id)
              ? _exerciseSection(context, ex, i, units, allSessions)
              : _exerciseClosed(context, ex, i),
      ],
    );
  }

  /// A closed exercise: photo, name and how many sets are done. Tap to
  /// open it.
  Widget _exerciseClosed(BuildContext context, Exercise ex, int index) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final sets = _setsFor(ex.id);
    final done = sets.where((s) => s.completed).length;
    final allDone = sets.isNotEmpty && done == sets.length;
    return Padding(
      key: ValueKey('exercise-${ex.id}'),
      padding: EdgeInsets.only(top: index == 0 ? Gap.xs : Gap.sm),
      child: Material(
        color: colors.surfaceContainerHigh,
        borderRadius: Radii.cardBorder,
        child: InkWell(
          borderRadius: Radii.cardBorder,
          onTap: () => _setOpen(ex.id, true),
          child: Padding(
            padding: const EdgeInsets.all(Gap.sm),
            child: Row(
              children: [
                ExerciseThumb(exercise: ex, size: 52),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ex.name, style: text.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        allDone
                            ? 'Done, ${sets.length} ${sets.length == 1 ? 'set' : 'sets'}'
                            : '$done of ${sets.length} ${sets.length == 1 ? 'set' : 'sets'}',
                        style: text.labelMedium?.copyWith(
                          color: allDone ? fit.steps : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  allDone ? LucideIcons.circleCheck : LucideIcons.chevronDown,
                  size: 20,
                  color: allDone ? fit.steps : colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The open exercise: photo, name, quiet kcal, menu, target, its sets and
  /// Add set.
  Widget _exerciseSection(
    BuildContext context,
    Exercise ex,
    int index,
    UnitSystem units,
    List<WorkoutSession> allSessions,
  ) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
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
    final kcal = WorkoutCalories.exerciseKcal(
      exerciseId: ex.id,
      session: _session,
      exerciseById: _allExercisesById,
      profile: ref.read(userProfileProvider),
    ).round();
    final allDone = sets.isNotEmpty && sets.every((s) => s.completed);
    final timed = sets.firstOrNull?.isTimed == true;

    return Padding(
      key: ValueKey('exercise-${ex.id}'),
      padding: EdgeInsets.only(top: index == 0 ? Gap.xs : Gap.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (allDone) ...[
                Icon(LucideIcons.circleCheck, size: 18, color: fit.steps),
                const SizedBox(width: Gap.xxs),
              ],
              Expanded(
                child: Text(
                  ex.name,
                  style: text.titleMedium?.copyWith(color: fit.accentText),
                ),
              ),
              // Calories matter for the whole session, not each set: a quiet
              // mark here, the total at the end.
              Semantics(
                label: 'About $kcal calories in this exercise',
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.flame,
                        size: 14,
                        color: colors.onSurfaceVariant,
                      ),
                      Text('$kcal', style: text.labelSmall),
                    ],
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More for ${ex.name}',
                icon: const Icon(LucideIcons.ellipsisVertical, size: 20),
                onSelected: (v) {
                  if (v == 'swap') _pickAndAddExercise(swap: ex);
                  if (v == 'reorder') _reorderExercises();
                  if (v == 'remove') _removeExercise(ex);
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'swap',
                    child: Text('Swap exercise'),
                  ),
                  if (_exercises.length > 1)
                    const PopupMenuItem(
                      value: 'reorder',
                      child: Text('Reorder exercises'),
                    ),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove exercise'),
                  ),
                ],
              ),
              IconButton(
                tooltip: 'Close ${ex.name}',
                visualDensity: VisualDensity.compact,
                onPressed: () => _setOpen(ex.id, false),
                icon: const Icon(LucideIcons.chevronUp, size: 20),
              ),
            ],
          ),
          Text(
            'Target ${planned.formattedReps}${timed ? ' s' : ' reps'}'
            '${overloadHint != null ? ' · $overloadHint' : ''}',
            style: text.labelMedium?.copyWith(
              color: overloadHint != null ? fit.steps : null,
            ),
          ),
          const SizedBox(height: Gap.xxs),
          _SetTableHeader(
            weightUnit: units == UnitSystem.imperial ? 'LB' : 'KG',
            repsLabel: timed ? 'SEC' : 'REPS',
          ),
          for (final s in sets)
            _setRow(
              s,
              canDelete: sets.length > 1,
              units: units,
              prev: prevExSets
                  .where((p) => p.setIndex == s.setIndex && p.completed)
                  .firstOrNull,
            ),
          const SizedBox(height: Gap.xxs),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => _addSetTo(ex),
            icon: const Icon(LucideIcons.plus, size: 18),
            label: Text('Add set', semanticsLabel: 'Add set to ${ex.name}'),
          ),
        ],
      ),
    );
  }

  /// Rest: one slim row at the top of the list while resting.
  /// True for a few seconds after a rest ends, while the bar shows
  /// "Rest over".
  bool _restJustEnded = false;
  Timer? _restOverTimer;

  /// Rest finished: two strong buzzes and a green "Rest over" bar for 5 s
  /// (the notification also fires if the app is in the background).
  void _alertRestOver() {
    Haptics.heavy();
    Future<void>.delayed(const Duration(milliseconds: 250), Haptics.heavy);
    _restOverTimer?.cancel();
    _restJustEnded = true;
    _restOverTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _restJustEnded = false);
    });
  }

  Widget _restRow(BuildContext context) {
    final fit = context.fit;
    final colors = context.colors;
    final text = context.text;
    final over = !_restRunning && _restJustEnded;
    return Container(
      margin: const EdgeInsets.only(top: Gap.xs),
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.sm,
        vertical: Gap.xxs,
      ),
      decoration: BoxDecoration(
        color: over
            ? fit.success.withValues(alpha: 0.22)
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Gap.sm),
        border: over ? Border.all(color: fit.success, width: 1.5) : null,
      ),
      child: Row(
        children: [
          if (over)
            SizedBox(
              width: 32,
              height: 32,
              child: Icon(LucideIcons.bellRing, color: fit.success),
            )
          else
            ProgressRing(
              progress: _restTotal <= 0 ? 0 : _restRemaining / _restTotal,
              color: colors.primary,
              trackColor: fit.ringTrack,
              stroke: 4,
              size: 32,
              child: const SizedBox.shrink(),
            ),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                over ? 'Rest over. Next set!' : 'Rest ${_restRemaining}s',
                style: text.titleMedium?.copyWith(
                  color: over ? fit.success : null,
                ),
              ),
            ),
          ),
          if (over)
            TextButton(
              style: _compact,
              onPressed: () => setState(() => _restJustEnded = false),
              child: const Text('OK'),
            ),
          if (_restRunning) ...[
            TextButton(
              style: _compact,
              onPressed: () => _adjustRest(-15),
              child: const Text('-15s'),
            ),
            TextButton(
              style: _compact,
              onPressed: () => _adjustRest(15),
              child: const Text('+15s'),
            ),
            TextButton(
              style: _compact,
              onPressed: () => setState(_finishActiveRestInterval),
              child: const Text('End rest'),
            ),
          ],
        ],
      ),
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
        // One line: which part and how far on the left, Skip on the right.
        Row(
          children: [
            Icon(
              isWarmup ? LucideIcons.flame : LucideIcons.wind,
              size: 20,
              color: isWarmup ? fit.calories : fit.water,
            ),
            const SizedBox(width: Gap.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isWarmup ? 'Dynamic warm-up' : 'Static cool-down',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                  Text(
                    '${_prepIndex + 1} of ${items.length}',
                    style: text.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Gap.xs),
            // A clear button, so it is easy to see that warming up is
            // optional.
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: fit.accentText.withValues(alpha: 0.14),
                foregroundColor: fit.accentText,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
              ),
              onPressed: isWarmup ? _skipWarmup : _finishWorkout,
              icon: const Icon(LucideIcons.skipForward, size: 16),
              label: Text(isWarmup ? 'Skip warm-up' : 'Skip cool-down'),
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        Text(item.name, style: text.headlineMedium),
        const SizedBox(height: Gap.xxs),
        Text(
          item.defaultReps,
          style: text.titleMedium?.copyWith(color: fit.accentText),
        ),
        const SizedBox(height: Gap.md),
        MotionDemo(paths: item.imageAssetPaths),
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
