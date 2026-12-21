import 'package:material_ui/material_ui.dart';

import '../theme/app_motion.dart';
import '../utils/haptics.dart';

/// Press feedback wrapper with 0.97 scale-down and optional haptic click.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.child,
    this.haptic = true,
  });

  final VoidCallback? onTap;
  final Widget child;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null
          ? null
          : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) Haptics.selection();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? 0.97 : 1.0,
        duration: motionDuration(context, Motion.tap),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
