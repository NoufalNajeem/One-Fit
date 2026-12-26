import 'package:fit_one/core/widgets/name_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Types [value] into the [NameField] called [label] and closes the keyboard.
Future<void> setName(WidgetTester tester, String label, String value) async {
  final field = find.descendant(
    of: find.byWidgetPredicate((w) => w is NameField && w.label == label),
    matching: find.byType(TextField),
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}
