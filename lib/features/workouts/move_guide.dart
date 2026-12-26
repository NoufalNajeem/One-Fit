import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/fitness_models.dart';
import '../../core/storage/fit_storage.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/widgets/exercise_thumb.dart';
import '../../core/widgets/progress_ring.dart';

/// Shows how a move is done: when there are two photos (start and end
/// position) they play one after the other like a slow clip, with a
/// play/pause button. Both photos stay loaded and the second one fades in
/// and out over the first, so there is no blank frame or flicker between
/// them. The picture fills the card's width at its own shape (portrait
/// photos sit on a soft blurred copy of themselves). With reduced motion it
/// holds still and the button steps between the two.
class MotionDemo extends StatefulWidget {
  const MotionDemo({super.key, required this.paths, this.maxHeight = 360});

  final List<String> paths;

  /// Tallest the picture gets (tablets); phones show it at full width.
  final double maxHeight;

  /// How long each position is held.
  static const frameTime = Duration(milliseconds: 2000);

  /// The fade from one position to the next.
  static const fadeTime = Motion.long;

  /// A clip plays its two positions this many times, then pauses by
  /// itself (saves battery; tap play to watch again).
  static const plays = 3;

  /// Decoded width: sharp on phones, small in memory.
  static const decodeWidth = 640;

  /// Shown or hidden for every demo at once, and remembered: someone who
  /// knows the moves closes it once.
  static final shown = ValueNotifier<bool>(_load());

  static bool _load() {
    try {
      return FitStorage.loadMoveDemosOn();
    } catch (_) {
      return true;
    }
  }

  static Future<void> setShown(bool on) async {
    shown.value = on;
    try {
      await FitStorage.saveMoveDemosOn(on);
    } catch (_) {}
  }

  /// Width / height of each photo once known, shared by every demo.
  static final Map<String, double> _aspects = {};

  /// The shape of the box for a photo of [aspect]: landscape photos keep
  /// their own shape, portrait ones get a square box. Pure, so tested.
  static double boxAspect(double? aspect) {
    if (aspect == null || aspect <= 0) return 1.5;
    return aspect < 1 ? 1.0 : aspect.clamp(1.0, 2.0);
  }

  static ImageProvider provider(String path) => ResizeImage(
    AssetImage(path),
    width: decodeWidth,
    policy: ResizeImagePolicy.fit,
  );

  @override
  State<MotionDemo> createState() => _MotionDemoState();
}

class _MotionDemoState extends State<MotionDemo> {
  Timer? _timer;
  int _frame = 0;
  int _steps = 0;
  bool _playing = true;
  final _streams = <(ImageStream, ImageStreamListener)>[];

  bool get _clip => widget.paths.length > 1;

  @override
  void initState() {
    super.initState();
    MotionDemo.shown.addListener(_onShown);
  }

  void _onShown() {
    if (!mounted) return;
    setState(() {});
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
    _sync();
  }

  @override
  void didUpdateWidget(MotionDemo old) {
    super.didUpdateWidget(old);
    if (!_samePaths(old.paths, widget.paths)) {
      _frame = 0;
      _steps = 0;
      _playing = true;
      _load();
    }
    _sync();
  }

  static bool _samePaths(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Starts decoding every photo now (so switching never waits) and learns
  /// each photo's shape.
  void _load() {
    _stopListening();
    final config = createLocalImageConfiguration(context);
    for (final path in widget.paths) {
      final stream = MotionDemo.provider(path).resolve(config);
      late final ImageStreamListener listener;
      listener = ImageStreamListener((info, _) {
        final a = info.image.width / info.image.height;
        if (MotionDemo._aspects[path] != a) {
          MotionDemo._aspects[path] = a;
          if (mounted) setState(() {});
        }
      }, onError: (_, _) {});
      stream.addListener(listener);
      _streams.add((stream, listener));
    }
  }

  void _stopListening() {
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    _streams.clear();
  }

  void _sync() {
    final run =
        _clip &&
        _playing &&
        MotionDemo.shown.value &&
        !MediaQuery.disableAnimationsOf(context);
    if (run && _timer == null) {
      _timer = Timer.periodic(MotionDemo.frameTime, (_) {
        if (!mounted) return;
        setState(() {
          _frame = (_frame + 1) % widget.paths.length;
          _steps++;
          // Played enough: rest on the start position.
          if (_steps >= MotionDemo.plays * widget.paths.length) {
            _playing = false;
            _frame = 0;
          }
        });
        if (!_playing) _sync();
      });
    } else if (!run) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    MotionDemo.shown.removeListener(_onShown);
    _timer?.cancel();
    _stopListening();
    super.dispose();
  }

  void _toggle() {
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _frame = (_frame + 1) % widget.paths.length);
      return;
    }
    setState(() {
      _playing = !_playing;
      if (_playing) _steps = 0;
    });
    _sync();
  }

  Widget _photo(String path, {required bool portrait}) {
    final colors = context.colors;
    final image = Image(
      image: MotionDemo.provider(path),
      fit: portrait ? BoxFit.contain : BoxFit.cover,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => Center(
        child: Icon(
          LucideIcons.activity,
          size: 40,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    if (!portrait) return image;
    // A tall photo: centred on a blurred, full-width copy of itself.
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Image(
            image: MotionDemo.provider(path),
            fit: BoxFit.cover,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        image,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final t = context.text;
    if (widget.paths.isEmpty) return const SizedBox.shrink();
    if (!MotionDemo.shown.value) {
      // Closed: one slim line to bring demos back.
      return Material(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Gap.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(Gap.md),
          onTap: () => MotionDemo.setShown(true),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.xs, Gap.sm, Gap.xs),
            child: Row(
              children: [
                // A small picture of the move, so it is still recognisable.
                ClipRRect(
                  borderRadius: BorderRadius.circular(Gap.xs),
                  child: Image.asset(
                    widget.paths.first,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    cacheWidth: 132,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => SizedBox.square(
                      dimension: 44,
                      child: Icon(
                        LucideIcons.image,
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(
                    'Demo hidden',
                    style: t.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  'Show demo',
                  style: t.labelLarge?.copyWith(color: context.fit.accentText),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final still = MediaQuery.disableAnimationsOf(context);
    final aspect = MotionDemo._aspects[widget.paths.first];
    final portrait = aspect != null && aspect < 1;
    final box = MotionDemo.boxAspect(aspect);
    final shownFrame = _frame.clamp(0, widget.paths.length - 1);
    return Semantics(
      label: _clip ? 'Move demo, start and end position' : 'Move demo',
      child: LayoutBuilder(
        builder: (context, c) {
          final width = c.maxWidth.isFinite ? c.maxWidth : 360.0;
          final height = math.min(width / box, widget.maxHeight);
          return ClipRRect(
            borderRadius: Radii.cardBorder,
            child: Container(
              width: width,
              height: height,
              color: colors.surfaceContainerHigh,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Every frame stays in place; later ones fade over the
                  // first, so nothing reloads while it plays.
                  _photo(widget.paths.first, portrait: portrait),
                  for (var i = 1; i < widget.paths.length; i++)
                    AnimatedOpacity(
                      opacity: shownFrame >= i ? 1 : 0,
                      duration: still ? Duration.zero : MotionDemo.fadeTime,
                      curve: Curves.easeInOut,
                      child: _photo(widget.paths[i], portrait: portrait),
                    ),
                  if (_clip)
                    Positioned(
                      left: Gap.sm,
                      bottom: Gap.sm,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Gap.sm,
                          vertical: Gap.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: colors.inverseSurface.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(Gap.md),
                        ),
                        child: Text(
                          shownFrame == 0 ? 'Start position' : 'End position',
                          style: t.labelMedium?.copyWith(
                            color: colors.onInverseSurface,
                          ),
                        ),
                      ),
                    ),
                  // Close: hides demos (remembered); "Show demo" brings
                  // them back.
                  Positioned(
                    right: Gap.xs,
                    top: Gap.xs,
                    child: IconButton.filledTonal(
                      tooltip: 'Hide demo',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => MotionDemo.setShown(false),
                      icon: const Icon(LucideIcons.x, size: 18),
                    ),
                  ),
                  if (_clip)
                    Positioned(
                      right: Gap.xs,
                      bottom: Gap.xs,
                      child: IconButton.filledTonal(
                        tooltip: still
                            ? 'Next position'
                            : (_playing ? 'Pause demo' : 'Play demo'),
                        onPressed: _toggle,
                        icon: Icon(
                          still
                              ? LucideIcons.chevronsRight
                              : (_playing
                                    ? LucideIcons.pause
                                    : LucideIcons.play),
                          size: 18,
                        ),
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
}

/// How long to hold a stretch.
int holdSeconds(Exercise e) => e.restSeconds > 0 ? e.restSeconds : 30;

/// The stretches suggested after a workout: each with its photo and hold
/// time; tap one for the demo, a hold timer and the steps.
class StretchListPage extends StatelessWidget {
  const StretchListPage({super.key, required this.stretches});

  final List<Exercise> stretches;

  /// The route name, so a stretch can close the whole stretch flow.
  static const routeName = 'stretch-list';

  /// Opens the stretch list.
  static Future<void> open(BuildContext context, List<Exercise> stretches) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: routeName),
          builder: (_) => StretchListPage(stretches: stretches),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final total = stretches.fold<int>(0, (s, e) => s + holdSeconds(e));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stretch'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Skip stretching'),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.sm),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.skipForward, size: 18),
                  label: const Text('Skip'),
                ),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: stretches.isEmpty
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                MoveDetailPage(moves: stretches, index: 0),
                          ),
                        ),
                  icon: const Icon(LucideIcons.play, size: 18),
                  label: const Text('Start stretching'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.xl),
        children: [
          Text(
            '${stretches.length} stretches, about ${(total / 60).ceil()} min',
            style: t.titleMedium,
          ),
          const SizedBox(height: Gap.xxs),
          Text(
            'Hold each one gently, breathe slowly, no bouncing. Tap a stretch to see how.',
            style: t.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: Gap.md),
          for (var i = 0; i < stretches.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: Gap.xs),
              child: InkWell(
                borderRadius: Radii.cardBorder,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MoveDetailPage(moves: stretches, index: i),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(Gap.sm),
                  child: Row(
                    children: [
                      ExerciseThumb(exercise: stretches[i], size: 56),
                      const SizedBox(width: Gap.sm),
                      Expanded(
                        child: Text(stretches[i].name, style: t.titleSmall),
                      ),
                      Text(
                        '${holdSeconds(stretches[i])} s',
                        style: t.labelLarge?.copyWith(color: fit.accentText),
                      ),
                      const SizedBox(width: Gap.xs),
                      Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One stretch (or move): the demo, a hold timer and numbered steps, with
/// Next to go through the list.
class MoveDetailPage extends StatefulWidget {
  const MoveDetailPage({super.key, required this.moves, required this.index});

  final List<Exercise> moves;
  final int index;

  @override
  State<MoveDetailPage> createState() => _MoveDetailPageState();
}

class _MoveDetailPageState extends State<MoveDetailPage> {
  late int _index = widget.index;
  Timer? _timer;
  int _left = 0;
  bool _running = false;

  Exercise get _move => widget.moves[_index];

  @override
  void initState() {
    super.initState();
    _left = holdSeconds(_move);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    if (_left == 0) _left = holdSeconds(_move);
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        _left--;
        if (_left <= 0) {
          _left = 0;
          _running = false;
          t.cancel();
        }
      });
    });
  }

  void _closeAll() {
    final nav = Navigator.of(context);
    var hasList = false;
    nav.popUntil((route) {
      if (route.settings.name == StretchListPage.routeName) hasList = true;
      return route.settings.name == StretchListPage.routeName || route.isFirst;
    });
    if (hasList) nav.pop();
  }

  void _go(int i) {
    _timer?.cancel();
    setState(() {
      _index = i;
      _running = false;
      _left = holdSeconds(_move);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final fit = context.fit;
    final colors = context.colors;
    final total = holdSeconds(_move);
    final last = _index == widget.moves.length - 1;
    final steps = _move.instructions
        .where((s) => !s.startsWith('From wger'))
        .toList();
    return Scaffold(
      appBar: AppBar(
        // Close leaves stretching altogether (back returns to the list).
        leading: IconButton(
          tooltip: 'Close stretching',
          onPressed: _closeAll,
          icon: const Icon(LucideIcons.x),
        ),
        title: Text('${_index + 1} of ${widget.moves.length}'),
        actions: [
          TextButton(
            onPressed: _closeAll,
            child: const Text('Skip stretching'),
          ),
          const SizedBox(width: Gap.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.xl),
        children: [
          Text(_move.name, style: t.headlineSmall),
          const SizedBox(height: Gap.xxs),
          Text(
            'Hold $total s each side if one-sided',
            style: t.titleSmall?.copyWith(color: fit.accentText),
          ),
          const SizedBox(height: Gap.md),
          MotionDemo(paths: _move.imageAssetPaths),
          const SizedBox(height: Gap.md),
          Card(
            child: Padding(
              padding: Insets.card,
              child: Row(
                children: [
                  ProgressRing(
                    progress: total <= 0 ? 0 : _left / total,
                    color: fit.water,
                    trackColor: fit.ringTrack,
                    stroke: 8,
                    size: 72,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('$_left s', style: t.titleMedium),
                    ),
                  ),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Hold timer', style: t.titleMedium),
                        const SizedBox(height: Gap.xs),
                        FilledButton.tonalIcon(
                          onPressed: _toggle,
                          icon: Icon(
                            _running ? LucideIcons.pause : LucideIcons.play,
                            size: 16,
                          ),
                          label: Text(
                            _running
                                ? 'Pause'
                                : (_left == 0 ? 'Again' : 'Start hold'),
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
          Text('How to', style: t.titleMedium),
          const SizedBox(height: Gap.xs),
          for (final (i, s) in steps.indexed)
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
          if (steps.isEmpty)
            Text(
              'Ease into the position until you feel a gentle pull, not pain.',
              style: t.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.lg, Gap.sm),
          child: Row(
            children: [
              if (_index > 0) ...[
                IconButton.filledTonal(
                  tooltip: 'Previous stretch',
                  onPressed: () => _go(_index - 1),
                  icon: const Icon(LucideIcons.arrowLeft),
                ),
                const SizedBox(width: Gap.sm),
              ],
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: last ? _closeAll : () => _go(_index + 1),
                  icon: Icon(
                    last ? LucideIcons.check : LucideIcons.arrowRight,
                    size: 18,
                  ),
                  label: Text(last ? 'Done' : 'Next stretch'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
