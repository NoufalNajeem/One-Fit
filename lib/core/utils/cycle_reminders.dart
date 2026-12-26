import '../models/cycle_models.dart';
import 'cycle_calculator.dart';

/// One cycle reminder to schedule.
class CycleReminder {
  const CycleReminder({
    required this.id,
    required this.when,
    required this.title,
    required this.body,
  });

  final int id;
  final DateTime when;
  final String title;
  final String body;
}

/// Which cycle reminders to schedule, and their text. Pure, so tested.
abstract final class CycleReminders {
  static const beforeId = 711;
  static const expectedId = 712;

  /// Waking hour for cycle reminders.
  static const hour = 9;

  /// The heads-up's title when not discreet.
  static String beforeTitle(int days) => days == 1
      ? 'Period expected tomorrow'
      : 'Period expected in about $days days';

  static List<CycleReminder> plan({
    required CycleSettings settings,
    required CycleStatus? status,
    required DateTime now,
  }) {
    if (!settings.enabled || status == null) return const [];
    final out = <CycleReminder>[];
    DateTime at(DateTime day) => DateTime(day.year, day.month, day.day, hour);
    // Discreet: nothing on the lock screen says "period".
    final discreetTitle = settings.discreetTitle;
    const discreetBody = 'Open Fit One for today\'s check-in.';
    final before = at(status.alertDate);
    if (settings.notifyBefore && before.isAfter(now)) {
      out.add(
        CycleReminder(
          id: beforeId,
          when: before,
          title: settings.discreet
              ? discreetTitle
              : beforeTitle(settings.daysBefore),
          body: settings.discreet ? discreetBody : 'Plan lighter sessions if you need them. Comfort foods and gentle moves are in the Relief hub.',
        ),
      );
    }
    final expected = at(status.nextStart);
    if (settings.notifyExpected && expected.isAfter(now)) {
      out.add(
        CycleReminder(
          id: expectedId,
          when: expected,
          title: settings.discreet ? discreetTitle : 'Period expected today',
          body: settings.discreet
              ? discreetBody
              : 'Has it started? Log it in one tap, or tap Not yet.',
        ),
      );
    }
    return out;
  }
}
