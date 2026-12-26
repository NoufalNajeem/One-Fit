import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Fit One's little robot: antenna, head with eyes, a body with a chest
/// light, two arms with hands and two legs. Drawn in code so it scales
/// cleanly and follows the theme colours.
///
/// [wave] lifts the right arm (0 = down, 1 = fully raised) for a greeting.
class RobotIcon extends StatelessWidget {
  const RobotIcon({
    super.key,
    this.size = 24,
    this.color,
    this.eyeColor,
    this.wave = 0,
    this.lift,
    this.semanticLabel,
  });

  /// When set, the robot holds a barbell; 0 = at the hips, 1 = locked out
  /// above the head.
  final double? lift;

  final double size;

  /// Body colour; defaults to the accent text colour.
  final Color? color;

  /// Eyes and chest light; defaults to the surface colour.
  final Color? eyeColor;
  final double wave;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final body = color ?? scheme.primary;
    final eyes = eyeColor ?? scheme.surface;
    final painted = CustomPaint(
      size: Size.square(size),
      painter: _RobotPainter(body: body, eyes: eyes, wave: wave, lift: lift),
    );
    return semanticLabel == null
        ? ExcludeSemantics(child: painted)
        : Semantics(label: semanticLabel, image: true, child: painted);
  }
}

class _RobotPainter extends CustomPainter {
  _RobotPainter({
    required this.body,
    required this.eyes,
    required this.wave,
    this.lift,
  });

  final Color body;
  final Color eyes;
  final double wave;
  final double? lift;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final fill = Paint()..color = body;
    final stroke = Paint()
      ..color = body
      ..strokeWidth = 1.6 * s
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final eye = Paint()..color = eyes;

    // Split jerk: as the bar goes up the robot dips and steps one foot
    // forward (towards you), then stands tall with the bar locked out.
    final step = lift == null
        ? 0.0
        : Curves.easeInOut.transform(lift!.clamp(0.0, 1.0));
    final dip = math.sin(step * math.pi) * 0.9 * s;
    canvas.save();
    canvas.translate(0, dip);

    // Antenna.
    canvas.drawLine(Offset(12 * s, 1.8 * s), Offset(12 * s, 4 * s), stroke);
    // The antenna ball hides behind the bar when it is overhead.
    if ((lift ?? 0) < 0.6) {
      canvas.drawCircle(Offset(12 * s, 1.6 * s), 1.1 * s, fill);
    }

    // Head with two eyes and a small smile.
    final head = RRect.fromRectAndRadius(
      Rect.fromLTWH(6.5 * s, 4 * s, 11 * s, 7.4 * s),
      Radius.circular(2.4 * s),
    );
    canvas.drawRRect(head, fill);
    canvas.drawCircle(Offset(9.6 * s, 7.4 * s), 1.15 * s, eye);
    canvas.drawCircle(Offset(14.4 * s, 7.4 * s), 1.15 * s, eye);
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(12 * s, 8.9 * s),
        width: 3.2 * s,
        height: 1.6 * s,
      ),
      0.2,
      math.pi - 0.4,
      false,
      Paint()
        ..color = eyes
        ..strokeWidth = 0.8 * s
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    // Body with a chest light.
    final torso = RRect.fromRectAndRadius(
      Rect.fromLTWH(8 * s, 12.2 * s, 8 * s, 6.4 * s),
      Radius.circular(1.8 * s),
    );
    canvas.drawRRect(torso, fill);
    canvas.drawCircle(Offset(12 * s, 15.2 * s), 1 * s, eye);

    final left = Offset(8 * s, 13.4 * s);
    final right = Offset(16 * s, 13.4 * s);
    final l = lift;
    if (l == null) {
      // Arms: angles from the shoulder, clockwise from pointing right.
      Offset handAt(Offset shoulder, double deg, double len) =>
          shoulder +
          Offset(math.cos(deg * math.pi / 180), math.sin(deg * math.pi / 180)) *
              len;
      final rightDeg = 50 - 110 * wave.clamp(0.0, 1.0);
      canvas.drawLine(left, handAt(left, 130, 4.3 * s), stroke);
      canvas.drawLine(right, handAt(right, rightDeg, 4.3 * s), stroke);
      canvas.drawCircle(handAt(left, 130, 4.8 * s), 1.05 * s, fill);
      canvas.drawCircle(handAt(right, rightDeg, 4.8 * s), 1.05 * s, fill);
    } else {
      // Overhead barbell press, powerlifter style: a wide grip, the bar
      // goes from the hips to locked out above the head.
      final t = Curves.easeInOut.transform(l.clamp(0.0, 1.0));
      Offset lerp(Offset a, Offset b) => Offset.lerp(a, b, t)!;
      final leftHand = lerp(
        Offset(5.4 * s, 17.4 * s),
        Offset(3.4 * s, 2.6 * s),
      );
      final rightHand = lerp(
        Offset(18.6 * s, 17.4 * s),
        Offset(20.6 * s, 2.6 * s),
      );
      // Elbows bend out to the sides on the way up.
      final bend = math.sin(t * math.pi) * 2.2 * s;
      final leftElbow =
          Offset.lerp(left, leftHand, 0.5)! + Offset(-bend - 1.0 * s, 0);
      final rightElbow =
          Offset.lerp(right, rightHand, 0.5)! + Offset(bend + 1.0 * s, 0);
      final arm = Path()
        ..moveTo(left.dx, left.dy)
        ..lineTo(leftElbow.dx, leftElbow.dy)
        ..lineTo(leftHand.dx, leftHand.dy)
        ..moveTo(right.dx, right.dy)
        ..lineTo(rightElbow.dx, rightElbow.dy)
        ..lineTo(rightHand.dx, rightHand.dy);
      canvas.drawPath(arm, stroke..strokeJoin = StrokeJoin.round);
      canvas.drawCircle(leftHand, 1.05 * s, fill);
      canvas.drawCircle(rightHand, 1.05 * s, fill);
      // The bar, with two plates a side.
      final y = leftHand.dy;
      canvas.drawLine(
        Offset(0.9 * s, y),
        Offset(23.1 * s, y),
        Paint()
          ..color = body
          ..strokeWidth = 0.9 * s
          ..strokeCap = StrokeCap.round,
      );
      for (final (x, h) in [(1.5, 5.2), (2.6, 3.8), (22.5, 5.2), (21.4, 3.8)]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x * s, y),
              width: 0.9 * s,
              height: h * s,
            ),
            Radius.circular(0.4 * s),
          ),
          fill,
        );
      }
    }

    canvas.restore();

    // Legs with little feet. The front (left) leg comes towards you: it
    // reaches lower with a bigger foot; the back leg shortens with a
    // smaller foot, heel up.
    final hip = 18.4 * s + dip;
    void leg(double x, double footY, double footW, double footH, double shift) {
      final legX = x + shift;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(legX, hip, legX + 2 * s, footY + 0.4 * s),
          Radius.circular(0.8 * s),
        ),
        fill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(legX + 1 * s, footY + footH / 2),
            width: footW,
            height: footH,
          ),
          Radius.circular(footH / 2),
        ),
        fill,
      );
    }

    leg(
      9.2 * s,
      21.4 * s + 0.6 * s * step,
      (3.2 + 0.8 * step) * s,
      (1.4 + 0.3 * step) * s,
      -1.0 * s * step,
    );
    leg(
      12.8 * s,
      21.4 * s - 1.3 * s * step,
      (3.2 - 0.9 * step) * s,
      (1.4 - 0.3 * step) * s,
      0.6 * s * step,
    );
  }

  @override
  bool shouldRepaint(_RobotPainter old) =>
      old.body != body ||
      old.eyes != eyes ||
      old.wave != wave ||
      old.lift != lift;
}

/// The robot doing a split jerk every few seconds: it dips, steps one foot
/// forward and drives the barbell overhead, holds, then lowers and rests. Still (no barbell) when animations are
/// turned off on the phone.
class AnimatedRobotIcon extends StatefulWidget {
  const AnimatedRobotIcon({super.key, this.size = 24, this.color});

  final double size;
  final Color? color;

  @override
  State<AnimatedRobotIcon> createState() => _AnimatedRobotIconState();
}

class _AnimatedRobotIconState extends State<AnimatedRobotIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// One press every 5 s: up (0.8 s), hold overhead (1.2 s), down (0.8 s),
  /// then rest with the bar at the hips.
  static double liftAt(double t) {
    const up = 0.16, hold = 0.40, down = 0.56;
    if (t < up) return t / up;
    if (t < hold) return 1;
    if (t < down) return 1 - (t - hold) / (down - hold);
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return RobotIcon(size: widget.size, color: widget.color);
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => RobotIcon(
        size: widget.size,
        color: widget.color,
        lift: liftAt(_c.value),
      ),
    );
  }
}
