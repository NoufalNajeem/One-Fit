import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/models/cycle_models.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/cycle_calculator.dart';

/// The colour of each phase, from the theme.
Color phaseColor(BuildContext context, CyclePhase phase) => switch (phase) {
  CyclePhase.menstrual => context.colors.error,
  CyclePhase.follicular => context.fit.steps,
  CyclePhase.ovulatory => context.fit.fat,
  CyclePhase.luteal => context.fit.water,
};

/// The cycle as a ring: one arc per phase, a marker on today, and the day
/// and phase in the middle. The arcs sweep in once; still with reduced
/// motion.
class CycleRing extends StatelessWidget {
  const CycleRing({super.key, required this.status, this.size = 240});

  final CycleStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final phaseC = phaseColor(context, status.phase);
    return Semantics(
      label:
          'Cycle day ${status.day}, ${status.phase.label} phase${status.late ? ', ${status.daysLate} days late' : ''}',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduce ? 1 : 0, end: 1),
        duration: reduce ? Duration.zero : Motion.progress,
        curve: Curves.easeOutCubic,
        builder: (context, sweep, child) => CustomPaint(
          size: Size.square(size),
          painter: _RingPainter(
            status: status,
            sweep: sweep,
            colors: {
              for (final p in CyclePhase.values) p: phaseColor(context, p),
            },
            track: context.fit.ringTrack,
            marker: colors.onSurface,
            surface: colors.surface,
          ),
          child: child,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Cycle day',
                  style: t.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                Text(
                  '${status.day}',
                  style: t.displayMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: phaseC.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status.late ? 'Late' : status.phase.label,
                    style: t.labelLarge?.copyWith(color: colors.onSurface),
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

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.status,
    required this.sweep,
    required this.colors,
    required this.track,
    required this.marker,
    required this.surface,
  });

  final CycleStatus status;
  final double sweep;
  final Map<CyclePhase, Color> colors;
  final Color track;
  final Color marker;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.075;
    final rect = (Offset.zero & size).deflate(stroke / 2 + 6);
    final len = status.cycleLength;
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawArc(rect, 0, 2 * math.pi, false, base..color = track);
    const start = -math.pi / 2;
    final perDay = 2 * math.pi / len;
    const gap = 0.025;
    // Phase arcs, day by day, grouped.
    var day = 1;
    while (day <= len) {
      final phase = CycleCalculator.phaseFor(day, len, status.periodLength);
      var end = day;
      while (end + 1 <= len &&
          CycleCalculator.phaseFor(end + 1, len, status.periodLength) ==
              phase) {
        end++;
      }
      final from = start + (day - 1) * perDay;
      final width = (end - day + 1) * perDay - gap;
      final visible = math.min(
        width,
        math.max(0.0, sweep * 2 * math.pi - (from - start)),
      );
      if (visible > 0) {
        canvas.drawArc(
          rect,
          from,
          visible,
          false,
          base..color = colors[phase]!.withValues(alpha: 0.85),
        );
      }
      day = end + 1;
    }
    if (sweep < 1) return;
    // Today marker (at the end when late).
    final d = math.min(status.day, len);
    final angle = start + (d - 0.5) * perDay;
    final c =
        rect.center +
        Offset(math.cos(angle), math.sin(angle)) * (rect.width / 2);
    canvas.drawCircle(c, stroke * 0.62, Paint()..color = surface);
    canvas.drawCircle(c, stroke * 0.45, Paint()..color = marker);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.sweep != sweep ||
      old.status != status ||
      old.track != track ||
      old.marker != marker;
}
