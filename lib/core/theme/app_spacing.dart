import 'package:material_ui/material_ui.dart';

/// 4pt spacing grid constants for Fit One.
abstract final class Gap {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 40;
  static const double huge = 56;
}

/// Standard padding presets aligned to the 4pt grid.
abstract final class Insets {
  static const EdgeInsets screen = EdgeInsets.symmetric(horizontal: Gap.lg);
  static const EdgeInsets card = EdgeInsets.all(Gap.md);
  static const EdgeInsets heroCard = EdgeInsets.all(Gap.lg);
}

/// Radius hierarchy: hero cards (28), standard cards (20), inputs (14), sheets (28).
abstract final class Radii {
  static const double hero = 28;
  static const double card = 20;
  static const double input = 14;
  static const double sheet = 28;

  static const BorderRadius heroBorder = BorderRadius.all(
    Radius.circular(hero),
  );
  static const BorderRadius cardBorder = BorderRadius.all(
    Radius.circular(card),
  );
  static const BorderRadius inputBorder = BorderRadius.all(
    Radius.circular(input),
  );
  static const BorderRadius sheetTopBorder = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
}

/// Adaptive window breakpoints (based on available LayoutBuilder width).
abstract final class AppBreakpoints {
  static const double wideLayoutMinWidth = 600;
  static const double maxContentWidth = 960;
}
