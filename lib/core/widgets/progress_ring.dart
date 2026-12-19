import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';

/// Animated circular progress ring respecting reduced motion and wrapped in
/// [RepaintBoundary] so frame updates never repaint surrounding widgets.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.progress,
    required this.color,
    required this.trackColor,
    this.stroke = 14,
    this.size = 220,
    this.child,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double stroke;
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final duration = motionDuration(context, Motion.progress);
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: progress.clamp(0.0, 2.0)),
        duration: duration,
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => CustomPaint(
          size: Size.square(size),
          painter: _RingPainter(
            value: value,
            color: color,
            track: trackColor,
            stroke: stroke,
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(child: child),
          ),
        ),
        child: child,
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.color,
    required this.track,
    required this.stroke,
  });

  final double value;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, 0, 2 * math.pi, false, base..color = track);
    if (value <= 0) return;

    final sweep = 2 * math.pi * value.clamp(0.0, 1.0);
    final shader = SweepGradient(
      startAngle: 0,
      endAngle: 2 * math.pi,
      colors: [color.withValues(alpha: 0.75), color],
      transform: const GradientRotation(-math.pi / 2),
    ).createShader(rect);

    canvas.drawArc(rect, -math.pi / 2, sweep, false, base..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

/// Concentric 3-ring hero visualization: Steps (outer), Calories (middle), Water (inner).
class ConcentricRingsHero extends StatelessWidget {
  const ConcentricRingsHero({
    super.key,
    required this.stepsProgress,
    required this.caloriesProgress,
    required this.waterProgress,
    required this.stepsColor,
    required this.caloriesColor,
    required this.waterColor,
    required this.trackColor,
    required this.semanticsLabel,
    required this.semanticsValue,
    required this.center,
  });

  final double stepsProgress;
  final double caloriesProgress;
  final double waterProgress;
  final Color stepsColor;
  final Color caloriesColor;
  final Color waterColor;
  final Color trackColor;
  final String semanticsLabel;
  final String semanticsValue;
  final Widget center;

  @override
  Widget build(BuildContext context) {
    const outerSize = 236.0;
    const outerStroke = 14.0;
    const middleStroke = 12.0;
    const innerStroke = 12.0;
    const ringGap = 6.0;

    final middleSize = outerSize - 2 * (outerStroke + ringGap);
    final innerSize = middleSize - 2 * (middleStroke + ringGap);

    return Semantics(
      label: semanticsLabel,
      value: semanticsValue,
      child: ExcludeSemantics(
        child: SizedBox(
          width: outerSize,
          height: outerSize,
          child: Stack(
            alignment: Alignment.center,
            children: [
              ProgressRing(
                progress: stepsProgress,
                color: stepsColor,
                trackColor: trackColor,
                stroke: outerStroke,
                size: outerSize,
              ),
              ProgressRing(
                progress: caloriesProgress,
                color: caloriesColor,
                trackColor: trackColor,
                stroke: middleStroke,
                size: middleSize,
              ),
              ProgressRing(
                progress: waterProgress,
                color: waterColor,
                trackColor: trackColor,
                stroke: innerStroke,
                size: innerSize,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
