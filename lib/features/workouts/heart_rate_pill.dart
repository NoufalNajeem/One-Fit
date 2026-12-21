import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/ble_parsers.dart';

/// Live heart rate from a Bluetooth monitor: a heart that beats at the
/// measured pace, the bpm, and the training zone.
class HeartRatePill extends StatefulWidget {
  const HeartRatePill({super.key, required this.bpm, required this.age});

  final int bpm;
  final int age;

  @override
  State<HeartRatePill> createState() => _HeartRatePillState();
}

class _HeartRatePillState extends State<HeartRatePill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: _period,
  );

  Duration get _period =>
      Duration(milliseconds: (60000 / widget.bpm.clamp(30, 220)).round());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(HeartRatePill old) {
    super.didUpdateWidget(old);
    if (old.bpm != widget.bpm) {
      _beat.duration = _period;
      _sync();
    }
  }

  /// Beats only when motion is allowed; a still heart otherwise.
  void _sync() {
    final still = motionDuration(context, Motion.short) == Duration.zero;
    if (still) {
      _beat.stop();
      _beat.value = 0;
    } else if (!_beat.isAnimating) {
      _beat.repeat();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  Color _zoneColor(BuildContext context, HeartRateZone z) {
    final fit = context.fit;
    return switch (z) {
      HeartRateZone.rest || HeartRateZone.warmUp => fit.steps,
      HeartRateZone.fatBurn => fit.water,
      HeartRateZone.cardio => fit.fat,
      HeartRateZone.hard => fit.calories,
      HeartRateZone.peak => context.colors.error,
    };
  }

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final zone = HeartRateZone.of(widget.bpm, age: widget.age);
    final zoneColor = _zoneColor(context, zone);
    final zoneText = zone == HeartRateZone.rest
        ? 'Resting'
        : 'Zone ${zone.number} · ${zone.label}';
    return Semantics(
      label: 'Heart rate ${widget.bpm} beats per minute, $zoneText',
      liveRegion: false,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _beat,
              builder: (_, child) {
                // A quick "lub" in the first fifth of each beat.
                final t = _beat.value;
                final pulse = t < 0.2
                    ? Curves.easeOut.transform(1 - (t - 0.1).abs() * 10)
                    : 0.0;
                return Transform.scale(scale: 1 + 0.18 * pulse, child: child);
              },
              child: Icon(LucideIcons.heart, size: 18, color: colors.error),
            ),
            const SizedBox(width: Gap.xxs),
            Text(
              '${widget.bpm}',
              style: text.titleMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(' bpm', style: text.labelSmall),
            const SizedBox(width: Gap.xs),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Gap.xs,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: zoneColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(Gap.sm),
              ),
              child: Text(
                zone == HeartRateZone.rest
                    ? 'Rest'
                    : 'Z${zone.number} ${zone.label}',
                style: text.labelSmall?.copyWith(color: zoneColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
