import 'package:fit_one/core/widgets/birth_date_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Picks a date of birth on the "About you" setup step (typed in the date
/// picker's input mode). Bounded pumps, so it also works next to endless
/// animations.
Future<void> pickBirthDate(
  WidgetTester tester, {
  String typed = '03/12/1996',
}) async {
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  await tester.tap(find.byType(BirthDateField));
  await settle();
  await tester.tap(find.byIcon(Icons.edit_outlined));
  await settle();
  await tester.enterText(find.byType(TextField).last, typed);
  await tester.tap(find.text('OK'));
  await settle();
}
