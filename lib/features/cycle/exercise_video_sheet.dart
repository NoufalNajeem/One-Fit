import 'package:flutter/scheduler.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/cycle_models.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import 'pose_figure.dart';

/// Opens the guided player at [index] of [exercises].
Future<void> showExerciseVideo(
  BuildContext context,
  List<ReliefExercise> exercises,
  int index,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => ExerciseVideoPage(exercises: exercises, index: index),
  ),
);

/// Where the breath is at [elapsedMs] for a move, and the pose position
/// (0 out, 1 in). Pure, so tested.
({bool inhale, int secondsLeft, double pose}) breathAt(
  ReliefExercise e,
  double elapsedMs,
) {
  final inMs = e.inhaleSeconds * 1000.0;
  final outMs = e.exhaleSeconds * 1000.0;
  final pos = elapsedMs % (inMs + outMs);
  double ease(double x) => Curves.easeInOut.transform(x.clamp(0.0, 1.0));
  if (pos < inMs) {
    return (
      inhale: true,
      secondsLeft: ((inMs - pos) / 1000).ceil(),
      pose: ease(pos / inMs),
    );
  }
  final o = pos - inMs;
  return (
    inhale: false,
    secondsLeft: ((outMs - o) / 1000).ceil(),
    pose: 1 - ease(o / outMs),
  );
}

/// A guided move: the animated figure, a breathing pill, countdown,
/// scrubber, play/pause, restart, previous and next, and the steps.
class ExerciseVideoPage extends StatefulWidget {
  const ExerciseVideoPage({
    super.key,
    required this.exercises,
    required this.index,
  });

  final List<ReliefExercise> exercises;
  final int index;

  @override
  State<ExerciseVideoPage> createState() => _ExerciseVideoPageState();
}

class _ExerciseVideoPageState extends State<ExerciseVideoPage>
    with SingleTickerProviderStateMixin {
  late int _index = widget.index;
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _elapsedMs = 0;
  bool _playing = true;

  ReliefExercise get _e => widget.exercises[_index];
  double get _totalMs => _e.seconds * 1000.0;
  bool get _done => _elapsedMs >= _totalMs;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1000;
    _last = now;
    if (!_playing || !mounted) return;
    setState(() {
      _elapsedMs = (_elapsedMs + dt).clamp(0, _totalMs);
      if (_done) _playing = false;
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _toggle() => setState(() {
    if (_done) _elapsedMs = 0;
    _playing = !_playing;
  });

  void _restart() => setState(() {
    _elapsedMs = 0;
    _playing = true;
  });

  void _go(int i) => setState(() {
    _index = i;
    _elapsedMs = 0;
    _playing = true;
  });

  String _clock(double ms) {
    final s = (ms / 1000).ceil();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final fit = context.fit;
    final still = MediaQuery.disableAnimationsOf(context);
    final breath = breathAt(_e, _elapsedMs);
    final remaining = _totalMs - _elapsedMs;
    final last = _index == widget.exercises.length - 1;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(LucideIcons.x),
        ),
        title: Text('${_index + 1} of ${widget.exercises.length}'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.xl),
        children: [
          Text(_e.name, style: t.headlineSmall),
          const SizedBox(height: Gap.xxs),
          Text(
            '${_e.target}  ·  ${_clock(_totalMs)}',
            style: t.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: Gap.md),
          // The "video": the animated figure with the breathing pill on top.
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: Radii.cardBorder,
            ),
            padding: const EdgeInsets.all(Gap.sm),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: still
                        ? Duration.zero
                        : const Duration(milliseconds: 300),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Gap.sm,
                      vertical: Gap.xxs,
                    ),
                    decoration: BoxDecoration(
                      color: (breath.inhale ? fit.water : fit.accentText)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(Gap.md),
                    ),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _playing
                            ? '${breath.inhale ? 'Inhale' : 'Exhale'} ${breath.secondsLeft}s'
                            : (_done ? 'Done' : 'Paused'),
                        style: t.labelLarge,
                      ),
                    ),
                  ),
                ),
                AspectRatio(
                  aspectRatio: 1.4,
                  child: LayoutBuilder(
                    builder: (_, c) => Center(
                      child: PoseFigure(
                        poseId: _e.poseId,
                        // Reduced motion: hold the target pose.
                        t: still ? 1 : breath.pose,
                        size: c.maxHeight,
                      ),
                    ),
                  ),
                ),
                Text(
                  _clock(remaining),
                  style: t.displaySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Slider(
                  value: (_elapsedMs / _totalMs).clamp(0.0, 1.0),
                  onChanged: (v) => setState(() => _elapsedMs = v * _totalMs),
                  semanticFormatterCallback: (v) =>
                      '${(v * 100).round()}% through',
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: 'Previous exercise',
                      onPressed: _index == 0 ? null : () => _go(_index - 1),
                      icon: const Icon(LucideIcons.skipBack),
                    ),
                    IconButton(
                      tooltip: 'Restart',
                      onPressed: _restart,
                      icon: const Icon(LucideIcons.rotateCcw),
                    ),
                    IconButton.filled(
                      tooltip: _playing ? 'Pause' : 'Play',
                      iconSize: 32,
                      style: IconButton.styleFrom(
                        minimumSize: const Size(64, 64),
                      ),
                      onPressed: _toggle,
                      icon: Icon(
                        _playing ? LucideIcons.pause : LucideIcons.play,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next exercise',
                      onPressed: last ? null : () => _go(_index + 1),
                      icon: const Icon(LucideIcons.skipForward),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Icon(LucideIcons.wind, size: 18, color: fit.water),
              const SizedBox(width: Gap.xs),
              Text(_e.breathing, style: t.titleSmall),
            ],
          ),
          const SizedBox(height: Gap.sm),
          for (final (i, s) in _e.steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    margin: const EdgeInsets.only(right: Gap.sm, top: 1),
                    decoration: BoxDecoration(
                      color: fit.accentText.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: t.labelMedium?.copyWith(color: fit.accentText),
                    ),
                  ),
                  Expanded(child: Text(s, style: t.bodyMedium)),
                ],
              ),
            ),
          const SizedBox(height: Gap.xs),
          Card(
            color: colors.surfaceContainerHigh,
            child: Padding(
              padding: Insets.card,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    LucideIcons.heartHandshake,
                    size: 18,
                    color: fit.accentText,
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(child: Text(_e.comfortNote, style: t.bodyMedium)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
