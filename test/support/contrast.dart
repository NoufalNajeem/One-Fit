import 'package:flutter_test/flutter_test.dart';

/// Text contrast (WCAG AA, 4.5:1) everywhere, except white text on the
/// brand orange (#FF6B2C), which the owner chose for the buttons knowing it
/// is 2.84:1 (Round 46). Only that exact pairing is let through: any other
/// low-contrast text still fails, and so would white on orange below 2.8.
class TextContrastExceptOnOrange extends AccessibilityGuideline {
  const TextContrastExceptOnOrange();

  static const _link = 'visual-audio-contrast-contrast.html';

  @override
  String get description =>
      'Text contrast should follow WCAG guidelines (white on the brand orange allowed)';

  @override
  Future<Evaluation> evaluate(WidgetTester tester) async {
    final r = await textContrastGuideline.evaluate(tester);
    if (r.passed) return r;
    final rest = r.reason!
        .split(_link)
        .where((b) => b.trim().isNotEmpty && !whiteOnOrange(b))
        .toList();
    return rest.isEmpty
        ? const Evaluation.pass()
        : Evaluation.fail(rest.join('$_link\n'));
  }

  /// One failure report that is white text on the orange.
  static bool whiteOnOrange(String report) {
    final flat = report.replaceAll(RegExp(r'\s+'), ' ');
    final ratio =
        double.tryParse(
          RegExp(r'found (\d+\.\d+)').firstMatch(flat)?.group(1) ?? '',
        ) ??
        0;
    return ratio >= 2.8 &&
        ratio < 3.0 &&
        flat.contains(
          'light - Color(alpha: 1.0000, red: 1.0000, green: 1.0000, blue: 1.0000',
        ) &&
        flat.contains('red: 1.0000, green: 0.4196, blue: 0.1725');
  }
}
