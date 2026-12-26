/// Small pure helpers that turn raw Health values into what the app shows,
/// rejecting impossible numbers instead of displaying them.
class HeartRateDay {
  const HeartRateDay({
    required this.latestBpm,
    required this.latestAt,
    required this.averageBpm,
    required this.minBpm,
    required this.maxBpm,
    required this.readings,
    required this.sources,
    this.series = const [],
  });

  /// Readings averaged per 5 minutes, oldest first, for the day's graph.
  final List<(DateTime, int)> series;

  final int latestBpm;
  final DateTime latestAt;
  final int averageBpm;
  final int minBpm;
  final int maxBpm;
  final int readings;
  final List<String> sources;
}

abstract final class HealthVitalsMath {
  /// A plausible human heart rate, rounded, or null.
  static int? bpmOrNull(double? v) {
    if (v == null || v.isNaN) return null;
    final bpm = v.round();
    return bpm >= 25 && bpm <= 250 ? bpm : null;
  }

  /// The newest of (time, bpm) samples that is a plausible heart rate.
  static int? latestBpm(List<(DateTime, double)> samples) {
    final valid = [
      for (final s in samples)
        if (bpmOrNull(s.$2) != null) s,
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return valid.isEmpty ? null : bpmOrNull(valid.first.$2);
  }

  /// Sleep minutes, or null when there was none or more than a day (bad data).
  static int? sleepMinutesOrNull(double? minutes) {
    if (minutes == null || minutes.isNaN) return null;
    final m = minutes.round();
    return m > 0 && m <= 24 * 60 ? m : null;
  }

  /// Metres to km, or null for nothing / impossible values (over 300 km).
  static double? kmOrNull(double? meters) {
    if (meters == null || meters.isNaN || meters <= 0) return null;
    final km = meters / 1000;
    return km > 300 ? null : double.parse(km.toStringAsFixed(2));
  }

  /// "Last night": 6 PM the day before [now] until noon today, or until now
  /// if it is still before noon.
  static (DateTime, DateTime) sleepWindow(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(const Duration(hours: 6));
    final noon = today.add(const Duration(hours: 12));
    return (start, now.isBefore(noon) ? now : noon);
  }

  /// Today's heart rate from raw (time, bpm, source app) readings: latest,
  /// average, range, how many, and which apps wrote them. Null for none.
  static HeartRateDay? summarizeHeartRate(
    List<(DateTime, double, String)> readings,
  ) {
    final valid = [
      for (final r in readings)
        if (bpmOrNull(r.$2) != null) r,
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (valid.isEmpty) return null;
    final bpms = [for (final r in valid) bpmOrNull(r.$2)!];
    final sources = <String>{
      for (final r in valid)
        if (r.$3.trim().isNotEmpty) appName(r.$3),
    };
    return HeartRateDay(
      latestBpm: bpms.last,
      latestAt: valid.last.$1,
      averageBpm: (bpms.reduce((a, b) => a + b) / bpms.length).round(),
      minBpm: bpms.reduce((a, b) => a < b ? a : b),
      maxBpm: bpms.reduce((a, b) => a > b ? a : b),
      readings: bpms.length,
      sources: sources.toList(),
      series: downsample([for (final r in valid) (r.$1, r.$2)]),
    );
  }

  /// Averages (time, bpm) readings per [bucketMinutes] so a day of watch
  /// data (often thousands of points) becomes at most 288 graph points.
  static List<(DateTime, int)> downsample(
    List<(DateTime, double)> readings, {
    int bucketMinutes = 5,
  }) {
    final buckets = <DateTime, List<double>>{};
    for (final (t, v) in readings) {
      if (bpmOrNull(v) == null) continue;
      final m = (t.minute ~/ bucketMinutes) * bucketMinutes;
      final key = DateTime(t.year, t.month, t.day, t.hour, m);
      buckets.putIfAbsent(key, () => []).add(v);
    }
    final keys = buckets.keys.toList()..sort();
    return [
      for (final k in keys)
        (k, (buckets[k]!.reduce((a, b) => a + b) / buckets[k]!.length).round()),
    ];
  }

  /// A readable app name from a Health source ("com.noisefit" -> "Noise").
  static String appName(String source) {
    final s = source.toLowerCase();
    const known = {
      'noise': 'Noise',
      'samsung': 'Samsung Health',
      'shealth': 'Samsung Health',
      'fitbit': 'Fitbit',
      'google.android.apps.fitness': 'Google Fit',
      'garmin': 'Garmin',
      'xiaomi': 'Mi Fitness',
      'mi.health': 'Mi Fitness',
      'huami': 'Zepp',
      'zepp': 'Zepp',
      'amazfit': 'Zepp',
      'boat': 'boAt',
      'fireboltt': 'Fire-Boltt',
      'firebolt': 'Fire-Boltt',
      'oneplus': 'OnePlus Health',
      'heytap': 'OHealth',
      'huawei': 'Huawei Health',
      'polar': 'Polar',
      'withings': 'Withings',
      'com.apple': 'Apple Health',
      'fitone': 'Fit One',
    };
    for (final e in known.entries) {
      if (s.contains(e.key)) return e.value;
    }
    final last = source.split('.').last.trim();
    // Some watches report a device id ("J4455ea6fd3e0381...") instead of an
    // app name; show a plain word instead of the code.
    if (last.isEmpty || looksLikeId(last)) return 'Watch';
    return last[0].toUpperCase() + last.substring(1);
  }

  /// True for a long code made of letters and digits with no spaces.
  static bool looksLikeId(String s) =>
      s.length >= 12 &&
      !s.contains(' ') &&
      RegExp(r'\d').hasMatch(s) &&
      RegExp(r'^[A-Za-z0-9_\-:]+$').hasMatch(s);

  /// "7 h 20 min" style.
  static String formatSleep(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return '$m min';
    return m == 0 ? '$h h' : '$h h $m min';
  }
}
