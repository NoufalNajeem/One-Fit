import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../theme/app_spacing.dart';
import '../theme/app_tokens.dart';

/// CustomPainter living water wave clipped cleanly to a bottle silhouette.
/// Automatically stops repeating when reduced motion is enabled.
class WaterFill extends StatefulWidget {
  const WaterFill({
    super.key,
    required this.level,
    required this.color,
    this.width = 92,
    this.height = 148,
    this.semanticsValue,
  });

  final double level;
  final Color color;
  final double width;
  final double height;
  final String? semanticsValue;

  @override
  State<WaterFill> createState() => _WaterFillState();
}

class _WaterFillState extends State<WaterFill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _wave.stop();
    } else if (!_wave.isAnimating) {
      _wave.repeat();
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duration = motionDuration(context, Motion.long);

    return Semantics(
      label: 'Water bottle level',
      value: widget.semanticsValue ?? '${(widget.level * 100).round()} percent',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: Column(
              children: [
                Container(
                  width: widget.width * 0.42,
                  height: widget.height * 0.08,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(Gap.xxs),
                  ),
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHigh,
                      borderRadius: Radii.cardBorder,
                      border: Border.all(
                        color: widget.color.withValues(alpha: 0.45),
                        width: 2,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: widget.level.clamp(0.0, 1.0)),
                      duration: duration,
                      curve: Motion.emphasizedDecelerate,
                      builder: (_, animatedLevel, _) => AnimatedBuilder(
                        animation: _wave,
                        builder: (_, _) => CustomPaint(
                          size: Size.infinite,
                          painter: _WavePainter(
                            level: animatedLevel,
                            phase: _wave.value,
                            color: widget.color,
                          ),
                        ),
                      ),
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
}

class _WavePainter extends CustomPainter {
  _WavePainter({required this.level, required this.phase, required this.color});

  final double level;
  final double phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (level <= 0.005) return;
    final baseY = size.height * (1 - level);
    final amp = level <= 0.02 || level >= 0.98 ? 0.0 : 5.0;

    Path wave(double shift) {
      final path = Path()..moveTo(0, size.height);
      for (double x = 0; x <= size.width; x += 2) {
        final y =
            baseY +
            math.sin(
                  (x / size.width * 2 * math.pi) +
                      (phase + shift) * 2 * math.pi,
                ) *
                amp;
        path.lineTo(x, y);
      }
      return path
        ..lineTo(size.width, size.height)
        ..close();
    }

    canvas.drawPath(wave(0.5), Paint()..color = color.withValues(alpha: 0.35));
    canvas.drawPath(wave(0.0), Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) =>
      old.level != level || old.phase != phase || old.color != color;
}
