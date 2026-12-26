import 'package:fit_one/core/theme/app_colors.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'support/contrast.dart';

/// Round 46: white text on the orange buttons, in light and dark.
void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('white on orange in both themes', () {
    expect(AppColors.onOrange, const Color(0xFFFFFFFF));
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      expect(theme.colorScheme.primary, AppColors.orange);
      expect(theme.colorScheme.onPrimary, AppColors.onOrange);
      expect(theme.colorScheme.onSecondary, AppColors.onOrange);
      expect(theme.floatingActionButtonTheme.backgroundColor, AppColors.orange);
      expect(
        theme.floatingActionButtonTheme.foregroundColor,
        AppColors.onOrange,
      );
    }
  });

  for (final dark in [false, true]) {
    testWidgets('filled buttons are white on orange; tonal stay readable '
        '(${dark ? 'dark' : 'light'})', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: Scaffold(
            body: Column(
              children: [
                FilledButton(onPressed: () {}, child: const Text('Primary')),
                FilledButton.tonal(
                  onPressed: () {},
                  child: const Text('Tonal'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump();
      Color colorOf(String label) => tester
          .widget<RichText>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!
          .color!;
      expect(colorOf('Primary'), AppColors.onOrange);
      expect(colorOf('Tonal'), isNot(AppColors.onOrange));
    });
  }

  test('the contrast exception lets through only white on the orange', () {
    const white =
        'light - Color(alpha: 1.0000, red: 1.0000, green: 1.0000, blue: 1.0000, colorSpace: ColorSpace.sRGB), ';
    const orange =
        'dark - Color(alpha: 1.0000, red: 1.0000, green: 0.4196, blue: 0.1725, colorSpace: ColorSpace.sRGB)';
    const grey =
        'dark - Color(alpha: 1.0000, red: 0.6000, green: 0.6000, blue: 0.6000, colorSpace: ColorSpace.sRGB)';
    String report(String ratio, String light, String dark) =>
        'Expected contrast ratio of at least 4.5 but found $ratio for a font '
        'size of 14.0.\nThe computed colors was:\n$light$dark';
    expect(
      TextContrastExceptOnOrange.whiteOnOrange(report('2.84', white, orange)),
      isTrue,
    );
    // Other low contrast still fails.
    expect(
      TextContrastExceptOnOrange.whiteOnOrange(report('2.84', white, grey)),
      isFalse,
    );
    expect(
      TextContrastExceptOnOrange.whiteOnOrange(report('2.10', white, orange)),
      isFalse,
    );
  });
}
