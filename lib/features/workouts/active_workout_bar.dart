import 'package:clock/clock.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/fit_providers.dart';
import '../../core/services/notification_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/progress_ring.dart';
import 'session_player_screen.dart';
import 'start_session_sheet.dart';

/// "12min 34s", "1h 05min 09s".
String workoutClock(int secs) {
  final h = secs ~/ 3600;
  final m = (secs % 3600) ~/ 60;
  final s = secs % 60;
  if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}min ${s}s';
  if (m > 0) return '${m}min ${s}s';
  return '${s}s';
}

/// "04:05", "53:01", "1:05:09": the same clock as the workout screen.
String workoutTimer(int secs) {
  final h = secs ~/ 3600;
  final m = (secs % 3600) ~/ 60;
  final s = (secs % 60).toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$s';
  return '${m.toString().padLeft(2, '0')}:$s';
}

/// The first exercise in [session] with a set still to do, by name.
String? nextExerciseName(WorkoutSession session, Map<String, Exercise> byId) {
  final order = session.exerciseOrder.isNotEmpty
      ? session.exerciseOrder
      : session.setLogs.map((s) => s.exerciseId).toSet().toList();
  for (final id in order) {
    if (session.setLogs.any((s) => s.exerciseId == id && !s.completed)) {
      return byId[id]?.name;
    }
  }
  return order.isEmpty ? null : byId[order.last]?.name;
}

Future<void> _resume(BuildContext context, WidgetRef ref) async {
  final session = ref.read(activeWorkoutSessionProvider);
  if (session == null || SessionPlayerScreen.openCount > 0) return;
  final exercises = await ref.read(bundledExercisesProvider.future);
  if (!context.mounted) return;
  await resumeSession(context, ref, session, exercises);
}

/// A bar above the tabs while a workout is open: a ring with the sets
/// done, the name with a live dot, the next exercise, the running clock
/// (same as the workout screen), Resume, and Discard in its menu.
class ActiveWorkoutBar extends ConsumerStatefulWidget {
  const ActiveWorkoutBar({super.key});

  @override
  ConsumerState<ActiveWorkoutBar> createState() => _ActiveWorkoutBarState();
}

class _ActiveWorkoutBarState extends ConsumerState<ActiveWorkoutBar> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ref.read(activeWorkoutSessionProvider) != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _discard(WorkoutSession session) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: const Text('Discard workout?'),
        content: Text(
          '${session.dayLabel ?? session.routineName} and every set logged '
          'in it will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlg, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await NotificationService.instance.cancelWorkoutInProgress();
    await ref.read(workoutSessionsProvider.notifier).discardSession(session.id);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(activeWorkoutSessionProvider);
    if (session == null) return const SizedBox.shrink();
    final text = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final exercises =
        ref.watch(bundledExercisesProvider).value ?? const <Exercise>[];
    final byId = {for (final e in exercises) e.id: e};
    final secs = session.liveElapsedSeconds(clock.now());
    final next = nextExerciseName(session, byId);
    final name = session.dayLabel ?? session.routineName;
    final paused = session.lastTickAt == null;
    final done = session.completedSets;
    final total = session.setLogs.length;
    final progress = total == 0 ? 0.0 : done / total;
    final allDone = total > 0 && done == total;

    return Material(
      color: colors.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Gap.lg)),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        label:
            '$name, ${workoutClock(secs)}${paused ? ', paused' : ''}, '
            '$done of $total sets done'
            '${next != null && !allDone ? ', next $next' : ''}. '
            'Go back to workout',
        child: InkWell(
          onTap: () => _resume(context, ref),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.xs, Gap.sm),
            child: Row(
              children: [
                // Sets done, as a ring.
                ExcludeSemantics(
                  child: ProgressRing(
                    progress: progress,
                    color: allDone ? fit.steps : fit.calories,
                    trackColor: fit.ringTrack,
                    stroke: 4,
                    size: 46,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.all(Gap.xxs),
                        child: total == 0
                            ? Icon(
                                LucideIcons.dumbbell,
                                size: 18,
                                color: fit.accentText,
                              )
                            : Text(
                                '$done/$total',
                                style: text.labelMedium?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: paused
                                    ? colors.onSurfaceVariant
                                    : fit.steps,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: Gap.xs),
                            Flexible(
                              child: Text(
                                name,
                                style: text.titleSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          allDone
                              ? 'All sets done. Tap to finish'
                              : next != null
                              ? 'Next: $next'
                              : (paused ? 'Paused' : 'In progress'),
                          style: text.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: Gap.xs),
                ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        workoutTimer(secs),
                        style: text.titleMedium?.copyWith(
                          color: fit.accentText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        paused ? 'Paused' : 'Live',
                        style: text.labelSmall?.copyWith(
                          color: paused ? colors.onSurfaceVariant : fit.steps,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Gap.xs),
                IconButton.filled(
                  tooltip: 'Resume workout',
                  onPressed: () => _resume(context, ref),
                  icon: const Icon(LucideIcons.play, size: 20),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Discard workout',
                  icon: Icon(
                    LucideIcons.ellipsisVertical,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                  onSelected: (_) => _discard(session),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'discard',
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.trash2,
                            size: 18,
                            color: colors.error,
                          ),
                          const SizedBox(width: Gap.sm),
                          Text(
                            'Discard workout',
                            style: TextStyle(color: colors.error),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows the workout notification when the app goes to the background with
/// a workout open, removes it on return, and opens the workout when the
/// notification is tapped.
class WorkoutLifecycleWatcher extends ConsumerStatefulWidget {
  const WorkoutLifecycleWatcher({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WorkoutLifecycleWatcher> createState() =>
      _WorkoutLifecycleWatcherState();
}

class _WorkoutLifecycleWatcherState
    extends ConsumerState<WorkoutLifecycleWatcher>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.workoutTapped.addListener(_onTapped);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onTapped());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.workoutTapped.removeListener(_onTapped);
    super.dispose();
  }

  void _onTapped() {
    if (!mounted || !NotificationService.workoutTapped.value) return;
    NotificationService.workoutTapped.value = false;
    _resume(context, ref);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = ref.read(activeWorkoutSessionProvider);
    if (session == null) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // The open player sends a fresher one itself.
      if (SessionPlayerScreen.openCount > 0) return;
      final exercises =
          ref.read(bundledExercisesProvider).value ?? const <Exercise>[];
      NotificationService.instance.showWorkoutInProgress(
        name: session.dayLabel ?? session.routineName,
        elapsedSeconds: session.liveElapsedSeconds(clock.now()),
        exercise: nextExerciseName(session, {
          for (final e in exercises) e.id: e,
        }),
      );
    } else if (state == AppLifecycleState.resumed) {
      NotificationService.instance.cancelWorkoutInProgress();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
