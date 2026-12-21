/// Pure rules for the water reminder schedule, so the settings screen, the
/// notification service and the tests all agree.
class WaterReminders {
  const WaterReminders._();

  /// Gaps offered in Settings, in minutes.
  static const List<int> intervalOptions = [30, 45, 60, 90, 120, 180];

  /// Earliest start and latest end, in hours of the day.
  static const int firstHour = 4;
  static const int lastHour = 23;

  /// The window must be at least this long so the evening summary (two hours
  /// before the end) never lands before the day starts.
  static const int minWindowHours = 2;

  /// The OS-level slots we keep scheduled at once.
  static const int maxSlots = 40;

  static int nearestInterval(int minutes) {
    var best = intervalOptions.first;
    for (final o in intervalOptions) {
      if ((o - minutes).abs() < (best - minutes).abs()) best = o;
    }
    return best;
  }

  /// Returns (start, end) after one of them was moved, pushing the other one
  /// away when the window would get shorter than [minWindowHours].
  static (int start, int end) normalizeWindow({
    required int start,
    required int end,
    required bool startChanged,
  }) {
    var s = start.clamp(firstHour, lastHour - minWindowHours);
    var e = end.clamp(firstHour + minWindowHours, lastHour);
    if (e - s < minWindowHours) {
      if (startChanged) {
        e = (s + minWindowHours).clamp(firstHour + minWindowHours, lastHour);
      } else {
        s = (e - minWindowHours).clamp(firstHour, lastHour - minWindowHours);
      }
    }
    return (s, e);
  }

  /// "9:00 AM" style label for a whole hour.
  static String formatHour(int hour) {
    final h = hour % 24;
    final suffix = h < 12 ? 'AM' : 'PM';
    final twelve = h % 12 == 0 ? 12 : h % 12;
    return '$twelve:00 $suffix';
  }

  /// "Every 2 h" / "Every 45 min".
  static String formatInterval(int minutes) {
    if (minutes >= 60 && minutes % 60 == 0) return 'Every ${minutes ~/ 60} h';
    if (minutes > 60) {
      final h = minutes ~/ 60;
      return 'Every $h h ${minutes % 60} min';
    }
    return 'Every $minutes min';
  }

  /// Reminders in one day: start, start+gap, ... strictly before the end.
  static int perDay({
    required int intervalMinutes,
    required int startHour,
    required int endHour,
  }) {
    if (intervalMinutes <= 0 || endHour <= startHour) return 0;
    final window = (endHour - startHour) * 60;
    return (window - 1) ~/ intervalMinutes + 1;
  }

  /// Reminder times from [now] on: the rest of today, then tomorrow, anchored
  /// at [startHour] and spaced [intervalMinutes] apart, strictly before
  /// [endHour]. At most [maxSlots].
  static List<DateTime> slots({
    required DateTime now,
    required int intervalMinutes,
    required int startHour,
    required int endHour,
    bool includeToday = true,
  }) {
    if (intervalMinutes <= 0 || endHour <= startHour) return const [];
    final out = <DateTime>[];
    for (var day = includeToday ? 0 : 1; day < 3; day++) {
      final begin = DateTime(now.year, now.month, now.day + day, startHour);
      final end = DateTime(now.year, now.month, now.day + day, endHour);
      for (
        var t = begin;
        t.isBefore(end);
        t = t.add(Duration(minutes: intervalMinutes))
      ) {
        if (!t.isAfter(now)) continue;
        out.add(t);
        if (out.length >= maxSlots) return out;
      }
    }
    return out;
  }
}
