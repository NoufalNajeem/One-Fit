import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_spacing.dart';
import '../utils/health_calculators.dart';

/// The dates a birthday may fall on: between [HealthCalculators.maxAge] and
/// [HealthCalculators.minAge] years before [today].
({DateTime first, DateTime last, DateTime suggested}) birthDateLimits(
  DateTime today,
) {
  final day = DateTime(today.year, today.month, today.day);
  DateTime yearsBack(int years) {
    final y = day.year - years;
    // 29 Feb falls back to 28 Feb in a common year.
    final lastDay = DateTime(y, day.month + 1, 0).day;
    return DateTime(y, day.month, day.day > lastDay ? lastDay : day.day);
  }

  return (
    first: yearsBack(HealthCalculators.maxAge),
    last: yearsBack(HealthCalculators.minAge),
    suggested: DateTime(day.year - 25, 1, 1),
  );
}

/// Tappable "Date of birth" input that opens a date picker, year first.
class BirthDateField extends StatelessWidget {
  const BirthDateField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.ageText,
  });

  final DateTime? value;
  final ValueChanged<DateTime> onChanged;

  /// Shown after the date, e.g. "30 yrs".
  final String Function(DateTime date) ageText;

  Future<void> _pick(BuildContext context) async {
    final limits = birthDateLimits(DateTime.now());
    var initial = value ?? limits.suggested;
    if (initial.isBefore(limits.first)) initial = limits.first;
    if (initial.isAfter(limits.last)) initial = limits.last;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: limits.first,
      lastDate: limits.last,
      initialDatePickerMode: value == null
          ? DatePickerMode.year
          : DatePickerMode.day,
      helpText: 'Date of birth',
      fieldLabelText: 'Date of birth',
    );
    if (picked != null) {
      onChanged(DateTime(picked.year, picked.month, picked.day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final date = value;
    final text = date == null
        ? null
        : '${DateFormat('d MMM yyyy').format(date)}  (${ageText(date)})';
    return Semantics(
      button: true,
      label: date == null ? 'Date of birth, not set' : 'Date of birth, $text',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: Radii.inputBorder,
        onTap: () => _pick(context),
        child: InputDecorator(
          isEmpty: date == null,
          decoration: const InputDecoration(
            labelText: 'Date of birth',
            hintText: 'Pick your date of birth',
            suffixIcon: Icon(LucideIcons.calendar),
          ),
          child: text == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: Gap.xxs),
                  child: Text(text),
                ),
        ),
      ),
    );
  }
}
