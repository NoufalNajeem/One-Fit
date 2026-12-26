import 'package:material_ui/material_ui.dart';

/// How long a message bar stays: 3 seconds, counted down on screen.
const undoSnackBarDuration = Duration(seconds: 3);

/// Every message bar in the app: the content with a small ring counting
/// down how long the bar (and its Undo) stays. Use instead of `SnackBar`.
SnackBar fitSnackBar({
  required Widget content,
  SnackBarAction? action,
  Duration? duration,
  bool? persist,
}) {
  final shown = duration ?? undoSnackBarDuration;
  return SnackBar(
    content: UndoCountdown(duration: shown, child: content),
    action: action,
    duration: shown,
    // A bar with an action still goes away on its own when the ring ends.
    persist: persist ?? false,
  );
}

/// A message with a ring and number counting down (3, 2, 1) so it is clear
/// how long it, and its Undo, are still there.
class UndoCountdown extends StatelessWidget {
  const UndoCountdown({
    super.key,
    this.text,
    this.child,
    this.duration = undoSnackBarDuration,
  }) : assert(text != null || child != null);

  final String? text;
  final Widget? child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final secs = duration.inMilliseconds / 1000;
    return Row(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: secs, end: 0),
          duration: duration,
          builder: (_, left, _) => Semantics(
            label: '${left.ceil()} seconds left',
            child: SizedBox(
              width: 26,
              height: 26,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: secs <= 0 ? 0 : left / secs,
                    strokeWidth: 2.5,
                    color: scheme.inversePrimary,
                    backgroundColor: scheme.onInverseSurface.withValues(
                      alpha: 0.2,
                    ),
                  ),
                  Text(
                    '${left.ceil().clamp(1, secs.ceil())}',
                    style: TextStyle(
                      color: scheme.onInverseSurface,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: child ?? Text(text!)),
      ],
    );
  }
}
