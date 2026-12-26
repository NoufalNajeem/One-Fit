import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// One position of the figure, side view facing right, in a unit square
/// (0,0 top left). The mat is at y 0.86. Optional points draw the far arm
/// or leg (walking); [mid] bends the spine (cat-cow).
class PoseFrame {
  const PoseFrame({
    required this.head,
    required this.neck,
    required this.hip,
    required this.elbow,
    required this.hand,
    required this.knee,
    required this.ankle,
    this.mid,
    this.elbow2,
    this.hand2,
    this.knee2,
    this.ankle2,
  });

  final Offset head;
  final Offset neck;
  final Offset hip;
  final Offset elbow;
  final Offset hand;
  final Offset knee;
  final Offset ankle;
  final Offset? mid;
  final Offset? elbow2;
  final Offset? hand2;
  final Offset? knee2;
  final Offset? ankle2;

  static Offset _l(Offset a, Offset b, double t) => Offset.lerp(a, b, t)!;
  static Offset? _lo(Offset? a, Offset? b, double t) =>
      a == null || b == null ? (t < 0.5 ? a : b) : Offset.lerp(a, b, t);

  static PoseFrame lerp(PoseFrame a, PoseFrame b, double t) => PoseFrame(
    head: _l(a.head, b.head, t),
    neck: _l(a.neck, b.neck, t),
    hip: _l(a.hip, b.hip, t),
    elbow: _l(a.elbow, b.elbow, t),
    hand: _l(a.hand, b.hand, t),
    knee: _l(a.knee, b.knee, t),
    ankle: _l(a.ankle, b.ankle, t),
    mid: _lo(a.mid, b.mid, t),
    elbow2: _lo(a.elbow2, b.elbow2, t),
    hand2: _lo(a.hand2, b.hand2, t),
    knee2: _lo(a.knee2, b.knee2, t),
    ankle2: _lo(a.ankle2, b.ankle2, t),
  );
}

/// The start (exhaled) and end (inhaled or held) positions of each move.
abstract final class PoseLibrary {
  static const _childA = PoseFrame(
    head: Offset(0.47, 0.30),
    neck: Offset(0.47, 0.40),
    mid: Offset(0.46, 0.52),
    hip: Offset(0.45, 0.63),
    elbow: Offset(0.50, 0.52),
    hand: Offset(0.56, 0.62),
    knee: Offset(0.66, 0.82),
    ankle: Offset(0.38, 0.84),
  );
  static const _childB = PoseFrame(
    head: Offset(0.80, 0.76),
    neck: Offset(0.70, 0.70),
    mid: Offset(0.57, 0.62),
    hip: Offset(0.42, 0.66),
    elbow: Offset(0.85, 0.79),
    hand: Offset(0.95, 0.83),
    knee: Offset(0.66, 0.82),
    ankle: Offset(0.38, 0.84),
  );

  static const _cow = PoseFrame(
    head: Offset(0.81, 0.42),
    neck: Offset(0.71, 0.52),
    mid: Offset(0.53, 0.62),
    hip: Offset(0.35, 0.52),
    elbow: Offset(0.71, 0.68),
    hand: Offset(0.72, 0.84),
    knee: Offset(0.35, 0.84),
    ankle: Offset(0.15, 0.85),
  );
  static const _cat = PoseFrame(
    head: Offset(0.78, 0.63),
    neck: Offset(0.71, 0.52),
    mid: Offset(0.53, 0.38),
    hip: Offset(0.35, 0.52),
    elbow: Offset(0.71, 0.68),
    hand: Offset(0.72, 0.84),
    knee: Offset(0.35, 0.84),
    ankle: Offset(0.15, 0.85),
  );

  static const _butterflyA = PoseFrame(
    head: Offset(0.14, 0.78),
    neck: Offset(0.24, 0.80),
    mid: Offset(0.38, 0.81),
    hip: Offset(0.52, 0.81),
    elbow: Offset(0.33, 0.74),
    hand: Offset(0.42, 0.76),
    knee: Offset(0.66, 0.62),
    ankle: Offset(0.62, 0.82),
  );
  static const _butterflyB = PoseFrame(
    head: Offset(0.14, 0.78),
    neck: Offset(0.24, 0.80),
    mid: Offset(0.38, 0.80),
    hip: Offset(0.52, 0.81),
    elbow: Offset(0.33, 0.73),
    hand: Offset(0.42, 0.74),
    knee: Offset(0.72, 0.72),
    ankle: Offset(0.62, 0.82),
  );

  static const _kneesA = PoseFrame(
    head: Offset(0.16, 0.78),
    neck: Offset(0.26, 0.80),
    mid: Offset(0.40, 0.81),
    hip: Offset(0.54, 0.80),
    elbow: Offset(0.40, 0.66),
    hand: Offset(0.48, 0.58),
    knee: Offset(0.50, 0.56),
    ankle: Offset(0.63, 0.60),
  );
  static const _kneesB = PoseFrame(
    head: Offset(0.17, 0.77),
    neck: Offset(0.27, 0.79),
    mid: Offset(0.40, 0.79),
    hip: Offset(0.53, 0.77),
    elbow: Offset(0.36, 0.64),
    hand: Offset(0.43, 0.55),
    knee: Offset(0.44, 0.53),
    ankle: Offset(0.57, 0.55),
  );

  static const _tiltA = PoseFrame(
    head: Offset(0.14, 0.78),
    neck: Offset(0.24, 0.80),
    mid: Offset(0.40, 0.76),
    hip: Offset(0.54, 0.81),
    elbow: Offset(0.36, 0.84),
    hand: Offset(0.48, 0.84),
    knee: Offset(0.68, 0.62),
    ankle: Offset(0.76, 0.84),
  );
  static const _tiltB = PoseFrame(
    head: Offset(0.14, 0.78),
    neck: Offset(0.24, 0.80),
    mid: Offset(0.40, 0.82),
    hip: Offset(0.54, 0.79),
    elbow: Offset(0.36, 0.84),
    hand: Offset(0.48, 0.84),
    knee: Offset(0.68, 0.61),
    ankle: Offset(0.76, 0.84),
  );

  static const _foldA = PoseFrame(
    head: Offset(0.43, 0.38),
    neck: Offset(0.42, 0.48),
    mid: Offset(0.41, 0.64),
    hip: Offset(0.40, 0.80),
    elbow: Offset(0.45, 0.36),
    hand: Offset(0.47, 0.22),
    knee: Offset(0.62, 0.79),
    ankle: Offset(0.84, 0.81),
  );
  static const _foldB = PoseFrame(
    head: Offset(0.72, 0.68),
    neck: Offset(0.63, 0.65),
    mid: Offset(0.50, 0.66),
    hip: Offset(0.40, 0.80),
    elbow: Offset(0.72, 0.74),
    hand: Offset(0.82, 0.78),
    knee: Offset(0.62, 0.79),
    ankle: Offset(0.84, 0.81),
  );

  static const _walkA = PoseFrame(
    head: Offset(0.50, 0.17),
    neck: Offset(0.50, 0.27),
    mid: Offset(0.50, 0.40),
    hip: Offset(0.50, 0.52),
    elbow: Offset(0.46, 0.38),
    hand: Offset(0.43, 0.48),
    elbow2: Offset(0.54, 0.38),
    hand2: Offset(0.58, 0.47),
    knee: Offset(0.56, 0.68),
    ankle: Offset(0.60, 0.85),
    knee2: Offset(0.46, 0.68),
    ankle2: Offset(0.40, 0.85),
  );
  static const _walkB = PoseFrame(
    head: Offset(0.50, 0.17),
    neck: Offset(0.50, 0.27),
    mid: Offset(0.50, 0.40),
    hip: Offset(0.50, 0.52),
    elbow: Offset(0.54, 0.38),
    hand: Offset(0.58, 0.47),
    elbow2: Offset(0.46, 0.38),
    hand2: Offset(0.43, 0.48),
    knee: Offset(0.46, 0.68),
    ankle: Offset(0.40, 0.85),
    knee2: Offset(0.56, 0.68),
    ankle2: Offset(0.60, 0.85),
  );

  static const frames = <String, (PoseFrame, PoseFrame)>{
    'childs_pose': (_childA, _childB),
    'cat_cow': (_cow, _cat),
    'reclined_butterfly': (_butterflyA, _butterflyB),
    'knees_to_chest': (_kneesA, _kneesB),
    'pelvic_tilt': (_tiltA, _tiltB),
    'seated_forward_fold': (_foldA, _foldB),
    'easy_stroll': (_walkA, _walkB),
  };

  /// The figure at [t] (0 start, 1 end) for [poseId].
  static PoseFrame at(String poseId, double t) {
    final pair = frames[poseId] ?? frames['childs_pose']!;
    return PoseFrame.lerp(pair.$1, pair.$2, t.clamp(0.0, 1.0));
  }
}

/// Draws the figure for [poseId] at [t] on a mat.
class PoseFigure extends StatelessWidget {
  const PoseFigure({
    super.key,
    required this.poseId,
    this.t = 1,
    this.size = 200,
  });

  final String poseId;
  final double t;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: 'Animated demonstration',
      child: CustomPaint(
        size: Size.square(size),
        painter: _PosePainter(
          frame: PoseLibrary.at(poseId, t),
          body: context.fit.accentText,
          mat: colors.outlineVariant,
        ),
      ),
    );
  }
}

class _PosePainter extends CustomPainter {
  _PosePainter({required this.frame, required this.body, required this.mat});

  final PoseFrame frame;
  final Color body;
  final Color mat;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    Offset p(Offset o) => Offset(o.dx * w, o.dy * size.height);
    final stroke = w * 0.045;
    final limb = Paint()
      ..color = body
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final far = Paint()
      ..color = body.withValues(alpha: 0.4)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    // Mat.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          w * 0.06,
          size.height * 0.86,
          w * 0.88,
          size.height * 0.03,
        ),
        Radius.circular(w * 0.02),
      ),
      Paint()..color = mat,
    );
    void chain(List<Offset?> pts, Paint paint) {
      final ok = pts.whereType<Offset>().toList();
      if (ok.length < 2) return;
      final path = Path()..moveTo(p(ok.first).dx, p(ok.first).dy);
      for (final o in ok.skip(1)) {
        path.lineTo(p(o).dx, p(o).dy);
      }
      canvas.drawPath(path, paint);
    }

    // Far limbs first, behind the body.
    if (frame.knee2 != null) chain([frame.hip, frame.knee2, frame.ankle2], far);
    if (frame.elbow2 != null) {
      chain([frame.neck, frame.elbow2, frame.hand2], far);
    }
    // Spine, bent through [mid].
    final spine = Path()..moveTo(p(frame.neck).dx, p(frame.neck).dy);
    final mid = frame.mid;
    if (mid == null) {
      spine.lineTo(p(frame.hip).dx, p(frame.hip).dy);
    } else {
      // A curve that passes through mid: control = 2*mid - (neck+hip)/2.
      final c = p(mid) * 2 - (p(frame.neck) + p(frame.hip)) / 2;
      spine.quadraticBezierTo(c.dx, c.dy, p(frame.hip).dx, p(frame.hip).dy);
    }
    canvas.drawPath(spine, limb..strokeWidth = stroke * 1.35);
    limb.strokeWidth = stroke;
    chain([frame.hip, frame.knee, frame.ankle], limb);
    chain([frame.neck, frame.elbow, frame.hand], limb);
    // Head.
    canvas.drawCircle(p(frame.head), w * 0.055, Paint()..color = body);
    // Neck link.
    canvas.drawLine(
      p(frame.neck),
      p(
        Offset(
          lerpDouble(frame.neck.dx, frame.head.dx, 0.5)!,
          lerpDouble(frame.neck.dy, frame.head.dy, 0.5)!,
        ),
      ),
      limb,
    );
  }

  @override
  bool shouldRepaint(_PosePainter old) =>
      old.frame != frame || old.body != body || old.mat != mat;
}
