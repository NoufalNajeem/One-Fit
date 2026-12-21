import 'package:flutter/services.dart';

/// Vibration feedback for important buttons. One place so it can be switched
/// off in Settings, and so a missing vibrator (emulator, desktop, tests) never
/// throws.
class Haptics {
  const Haptics._();

  /// Mirrors the Settings toggle; loaded from storage at start-up.
  static bool enabled = true;

  /// Small tap: logging water or food, ticking a set, saving.
  static void light() => _run(HapticFeedback.lightImpact);

  /// Bigger moment: starting or finishing a workout, goal reached.
  static void medium() => _run(HapticFeedback.mediumImpact);

  /// Strong warning: destructive actions.
  static void heavy() => _run(HapticFeedback.heavyImpact);

  /// Tick for toggles and selections.
  static void selection() => _run(HapticFeedback.selectionClick);

  static void _run(Future<void> Function() fn) {
    if (!enabled) return;
    try {
      fn().catchError((Object _) {});
    } catch (_) {}
  }
}
