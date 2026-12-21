import 'package:fit_one/core/widgets/name_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Types [value] into the [NameField] called [label]: taps it, types in the
/// pop-up and presses Done.
Future<void> setName(WidgetTester tester, String label, String value) async {
  final field = find.byWidgetPredicate(
    (w) => w is NameField && w.label == label,
  );
  await tester.ensureVisible(field);
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    ),
    value,
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Done'));
  await tester.pumpAndSettle();
}
