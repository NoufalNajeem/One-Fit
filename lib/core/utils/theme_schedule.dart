/// Switches between dark and light by the clock: dark from [darkFromHour] until
/// [lightFromHour] (so 19 and 6 means dark from 7 PM to 6 AM, crossing midnight).
class ThemeSchedule {
  const ThemeSchedule({
    this.enabled = false,
    this.darkFromHour = 19,
    this.lightFromHour = 6,
  });

  final bool enabled;
  final int darkFromHour;
  final int lightFromHour;

  ThemeSchedule copyWith({
    bool? enabled,
    int? darkFromHour,
    int? lightFromHour,
  }) => ThemeSchedule(
    enabled: enabled ?? this.enabled,
    darkFromHour: darkFromHour ?? this.darkFromHour,
    lightFromHour: lightFromHour ?? this.lightFromHour,
  );

  /// True when [time] falls in the dark window. If both hours are the same
  /// there is no dark window, so it is always light.
  bool isDarkAt(DateTime time) {
    final h = time.hour;
    if (darkFromHour == lightFromHour) return false;
    return darkFromHour < lightFromHour
        ? h >= darkFromHour && h < lightFromHour
        : h >= darkFromHour || h < lightFromHour;
  }

  /// The next moment the theme should flip, after [now].
  DateTime nextChange(DateTime now) {
    DateTime at(int dayOffset, int hour) =>
        DateTime(now.year, now.month, now.day + dayOffset, hour);
    final candidates = [
      for (final d in [0, 1]) ...[at(d, darkFromHour), at(d, lightFromHour)],
    ].where((t) => t.isAfter(now)).toList()..sort();
    return candidates.first;
  }

  @override
  bool operator ==(Object other) =>
      other is ThemeSchedule &&
      other.enabled == enabled &&
      other.darkFromHour == darkFromHour &&
      other.lightFromHour == lightFromHour;

  @override
  int get hashCode => Object.hash(enabled, darkFromHour, lightFromHour);
}
