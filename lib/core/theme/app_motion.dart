import 'package:material_ui/material_ui.dart';

/// Canonical motion durations and Material 3 easing tokens for Fit One.
abstract final class Motion {
  // Durations
  static const Duration tap = Duration(milliseconds: 120);
  static const Duration short = Duration(milliseconds: 200);
  static const Duration medium = Duration(milliseconds: 350);
  static const Duration long = Duration(milliseconds: 600);
  static const Duration progress = Duration(milliseconds: 1200);
  static const Duration stagger = Duration(milliseconds: 50);

  // Material 3 easing
  static const Curve emphasized = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Curve emphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15);
  static const Curve standard = Cubic(0.2, 0.0, 0.0, 1.0);
}

/// Returns [Duration.zero] when the user has enabled reduced motion.
Duration motionDuration(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
