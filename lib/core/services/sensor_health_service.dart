import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../models/fitness_models.dart';
import '../utils/health_vitals_math.dart';
import '../utils/step_sources.dart';

/// One line of the "What Health shares" check.
class HealthTypeReport {
  const HealthTypeReport({
    required this.label,
    required this.records,
    this.latestValue,
    this.latestAt,
    this.sources = const [],
    this.problem,
  });

  final String label;
  final int records;
  final String? latestValue;
  final DateTime? latestAt;
  final List<String> sources;

  /// "No permission" / "Not available" when the read failed.
  final String? problem;
}

class PermissionSnapshot {
  const PermissionSnapshot({
    required this.activityGranted,
    required this.notificationsGranted,
    required this.healthGranted,
  });

  final bool activityGranted;
  final bool notificationsGranted;
  final bool healthGranted;
}

/// Platform-guarded sensor and health integration for Fit One.
///
/// NOTE ON OS BACKGROUND LIMITS:
/// - Accelerometer idle detection (`sensors_plus`) operates ONLY while the app
///   is active in the foreground; Android and iOS suspend sensor streams shortly
///   after backgrounding to preserve battery.
/// - On pause, Fit One schedules a waking-hours "time to move" local notification
///   at `now + idleAlertMinutes`, and cancels it on resume if steps increased.
/// - Pedometer (`pedometer`) relies on the OS hardware step counter, while Health
///   Connect (Android) and Apple HealthKit (iOS) store historical step & workout data.
class SensorHealthService {
  SensorHealthService._();

  static final SensorHealthService instance = SensorHealthService._();

  final Health _health = Health();
  bool _healthConfigured = false;

  bool get isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static const List<HealthDataType> _coreTypes = [
    HealthDataType.STEPS,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.WEIGHT,
    HealthDataType.WORKOUT,
  ];

  /// Distance has a different type on each platform, and sleep sessions
  /// exist only on Android (iOS stores asleep samples).
  static HealthDataType get _distanceType => Platform.isIOS
      ? HealthDataType.DISTANCE_WALKING_RUNNING
      : HealthDataType.DISTANCE_DELTA;

  static List<HealthDataType> get _vitalTypes => [
    HealthDataType.HEART_RATE,
    HealthDataType.RESTING_HEART_RATE,
    HealthDataType.SLEEP_ASLEEP,
    if (!Platform.isIOS) HealthDataType.SLEEP_SESSION,
    _distanceType,
  ];

  /// Everything Fit One asks for, all read-only.
  static List<HealthDataType> get _readTypes => [..._coreTypes, ..._vitalTypes];

  static List<HealthDataAccess> _readAccess(int n) =>
      List.filled(n, HealthDataAccess.READ);

  Future<void> _ensureHealthConfigured() async {
    if (!_healthConfigured) {
      await _health.configure();
      _healthConfigured = true;
    }
  }

  Future<PermissionSnapshot> checkPermissions() async {
    if (!isMobilePlatform) {
      return const PermissionSnapshot(
        activityGranted: false,
        notificationsGranted: false,
        healthGranted: false,
      );
    }
    try {
      final activity = Platform.isAndroid
          ? await Permission.activityRecognition.isGranted
          : await Permission.sensors.isGranted;
      final notifications = await Permission.notification.isGranted;
      var healthGranted = false;
      try {
        await _ensureHealthConfigured();
        healthGranted =
            await _health.hasPermissions(
              _coreTypes,
              permissions: _readAccess(_coreTypes.length),
            ) ??
            false;
      } catch (_) {}
      return PermissionSnapshot(
        activityGranted: activity,
        notificationsGranted: notifications,
        healthGranted: healthGranted,
      );
    } catch (_) {
      return const PermissionSnapshot(
        activityGranted: false,
        notificationsGranted: false,
        healthGranted: false,
      );
    }
  }

  Future<bool> hasHealthPermission() async {
    if (!isMobilePlatform) return false;
    try {
      await _ensureHealthConfigured();
      return await _health.hasPermissions(
            [HealthDataType.STEPS],
            permissions: const [HealthDataAccess.READ],
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestActivityPermission() async {
    if (!isMobilePlatform) return false;
    try {
      final permission = Platform.isAndroid
          ? Permission.activityRecognition
          : Permission.sensors;
      final status = await permission.request();
      return status.isGranted || status.isLimited;
    } catch (_) {
      return false;
    }
  }

  /// Requests READ-ONLY authorization for steps, active energy, weight,
  /// workouts, heart rate, resting heart rate, sleep and distance.
  Future<bool> requestHealthAuthorization() async {
    if (!isMobilePlatform) return false;
    try {
      await _ensureHealthConfigured();
      final types = _readTypes;
      return await _health.requestAuthorization(
        types,
        permissions: _readAccess(types.length),
      );
    } catch (_) {
      return false;
    }
  }

  /// One aggregate (sum or average, per the type) over [start]..[end], or
  /// null when Health has nothing or refuses.
  Future<double?> _aggregate(
    HealthDataType type,
    DateTime start,
    DateTime end,
  ) async {
    final seconds = end.difference(start).inSeconds;
    if (seconds <= 0) return null;
    try {
      final points = await _health.getHealthIntervalDataFromTypes(
        types: [type],
        startDate: start,
        endDate: end,
        interval: seconds,
      );
      var total = 0.0;
      var found = false;
      for (final p in points) {
        final v = p.value;
        if (v is NumericHealthValue) {
          total += v.numericValue.toDouble();
          found = true;
        }
      }
      return found ? total : null;
    } catch (_) {
      return null;
    }
  }

  /// Today's heart rate readings from every app that wrote them to Health:
  /// latest, average, range, count and source apps.
  Future<HeartRateDay?> fetchTodayHeartRate() async {
    if (!isMobilePlatform) return null;
    try {
      await _ensureHealthConfigured();
      final now = DateTime.now();
      final points = await _health.getHealthDataFromTypes(
        types: const [HealthDataType.HEART_RATE],
        startTime: DateTime(now.year, now.month, now.day),
        endTime: now,
      );
      return HealthVitalsMath.summarizeHeartRate([
        for (final p in points)
          if (p.value is NumericHealthValue)
            (
              p.dateTo,
              (p.value as NumericHealthValue).numericValue.toDouble(),
              p.sourceName,
            ),
      ]);
    } catch (_) {
      return null;
    }
  }

  /// For the "What Health shares" check in Settings: for each kind of data,
  /// how many records Health returned in the last [days] days, the newest
  /// value and time, and which apps wrote them. Reads only.
  Future<List<HealthTypeReport>> fetchHealthReport({int days = 2}) async {
    if (!isMobilePlatform) return const [];
    final now = DateTime.now();
    final start = now.subtract(Duration(days: days));
    final types = <(String, HealthDataType, String)>[
      ('Steps', HealthDataType.STEPS, 'steps'),
      ('Heart rate', HealthDataType.HEART_RATE, 'bpm'),
      ('Resting heart rate', HealthDataType.RESTING_HEART_RATE, 'bpm'),
      ('Sleep', HealthDataType.SLEEP_ASLEEP, 'min'),
      if (!Platform.isIOS)
        ('Sleep sessions', HealthDataType.SLEEP_SESSION, 'min'),
      ('Distance', _distanceType, 'm'),
      ('Weight', HealthDataType.WEIGHT, 'kg'),
      ('Workouts', HealthDataType.WORKOUT, ''),
    ];
    try {
      await _ensureHealthConfigured();
    } catch (_) {
      return const [];
    }
    final out = <HealthTypeReport>[];
    for (final (label, type, unit) in types) {
      try {
        final points = await _health.getHealthDataFromTypes(
          types: [type],
          startTime: start,
          endTime: now,
        );
        points.sort((a, b) => a.dateTo.compareTo(b.dateTo));
        final last = points.isEmpty ? null : points.last;
        String? value;
        if (last != null) {
          final v = last.value;
          if (v is NumericHealthValue) {
            final n = v.numericValue;
            value =
                type == HealthDataType.SLEEP_ASLEEP ||
                    type == HealthDataType.SLEEP_SESSION
                ? '${last.dateTo.difference(last.dateFrom).inMinutes} min'
                : '${n % 1 == 0 ? n.toInt() : n.toStringAsFixed(1)} $unit'
                      .trim();
          } else if (type == HealthDataType.WORKOUT) {
            value = '${last.dateTo.difference(last.dateFrom).inMinutes} min';
          }
        }
        out.add(
          HealthTypeReport(
            label: label,
            records: points.length,
            latestValue: value,
            latestAt: last?.dateTo,
            sources: {
              for (final p in points)
                if (p.sourceName.trim().isNotEmpty)
                  HealthVitalsMath.appName(p.sourceName),
            }.toList(),
          ),
        );
      } catch (e) {
        out.add(
          HealthTypeReport(
            label: label,
            records: 0,
            problem: e.toString().toLowerCase().contains('permission')
                ? 'No permission'
                : 'Not available',
          ),
        );
      }
    }
    return out;
  }

  /// The newest resting heart rate from the last 2 days.
  Future<int?> fetchRestingHeartRate() async {
    if (!isMobilePlatform) return null;
    try {
      await _ensureHealthConfigured();
      final now = DateTime.now();
      final points = await _health.getHealthDataFromTypes(
        types: const [HealthDataType.RESTING_HEART_RATE],
        startTime: now.subtract(const Duration(days: 2)),
        endTime: now,
      );
      return HealthVitalsMath.latestBpm([
        for (final p in points)
          if (p.value is NumericHealthValue)
            (p.dateTo, (p.value as NumericHealthValue).numericValue.toDouble()),
      ]);
    } catch (_) {
      return null;
    }
  }

  /// Last night's sleep in minutes: asleep time from 6 PM yesterday to noon
  /// today. On Android, falls back to the whole sleep session when the
  /// tracker writes sessions without stages.
  Future<int?> fetchLastNightSleepMinutes() async {
    if (!isMobilePlatform) return null;
    try {
      await _ensureHealthConfigured();
      final window = HealthVitalsMath.sleepWindow(DateTime.now());
      var minutes = await _aggregate(
        HealthDataType.SLEEP_ASLEEP,
        window.$1,
        window.$2,
      );
      if ((minutes == null || minutes <= 0) && !Platform.isIOS) {
        minutes = await _aggregate(
          HealthDataType.SLEEP_SESSION,
          window.$1,
          window.$2,
        );
      }
      return HealthVitalsMath.sleepMinutesOrNull(minutes);
    } catch (_) {
      return null;
    }
  }

  /// Today's distance in km (walking and running on iPhone, all distance in
  /// Health Connect).
  Future<double?> fetchTodayDistanceKm() async {
    if (!isMobilePlatform) return null;
    try {
      await _ensureHealthConfigured();
      final now = DateTime.now();
      final meters = await _aggregate(
        _distanceType,
        DateTime(now.year, now.month, now.day),
        now,
      );
      return HealthVitalsMath.kmOrNull(meters);
    } catch (_) {
      return null;
    }
  }

  /// Everything above for today, or null off-device / with no data at all.
  Future<HealthVitalsSnapshot?> fetchTodayVitals(String dateKey) async {
    if (!isMobilePlatform) return null;
    final results = await Future.wait<Object?>([
      fetchTodayHeartRate(),
      fetchRestingHeartRate(),
      fetchLastNightSleepMinutes(),
      fetchTodayDistanceKm(),
    ]);
    final hr = results[0] as HeartRateDay?;
    final snap = HealthVitalsSnapshot(
      dateKey: dateKey,
      updatedAt: DateTime.now(),
      avgHeartRateBpm: hr?.averageBpm,
      latestHeartRateBpm: hr?.latestBpm,
      latestHeartRateAt: hr?.latestAt,
      minHeartRateBpm: hr?.minBpm,
      maxHeartRateBpm: hr?.maxBpm,
      heartRateReadings: hr?.readings,
      sources: hr?.sources ?? const [],
      heartRateSeries: hr?.series ?? const [],
      restingHeartRateBpm: results[1] as int?,
      sleepMinutes: results[2] as int?,
      healthDistanceKm: results[3] as double?,
    );
    return snap.hasAnyData ? snap : null;
  }

  /// Today's steps from the single app that counted the most, with its
  /// name, so a watch app and a phone app that both recorded the same walk
  /// are not added together. Falls back to Health's own total.
  Future<(int, String)?> fetchTodayStepsBestSource() async {
    if (!isMobilePlatform) return null;
    try {
      await _ensureHealthConfigured();
      final now = DateTime.now();
      final points = await _health.getHealthDataFromTypes(
        types: const [HealthDataType.STEPS],
        startTime: DateTime(now.year, now.month, now.day),
        endTime: now,
      );
      final totals = <String, int>{};
      for (final p in points) {
        final v = p.value;
        if (v is! NumericHealthValue) continue;
        final name = HealthVitalsMath.appName(p.sourceName);
        totals[name] = (totals[name] ?? 0) + v.numericValue.round();
      }
      final best = StepSources.bestSource(totals);
      if (best != null) return best;
    } catch (_) {}
    final total = await fetchTodayStepsFromHealth();
    return total == null || total <= 0 ? null : (total, 'Health');
  }

  Future<int?> fetchTodayStepsFromHealth() async {
    if (!isMobilePlatform) return null;
    try {
      await _ensureHealthConfigured();
      final now = DateTime.now();
      final midnight = DateTime(now.year, now.month, now.day);
      return await _health.getTotalStepsInInterval(midnight, now);
    } catch (_) {
      return null;
    }
  }

  /// Reads today's workout duration in minutes from Health when granted;
  /// returns null if unavailable so the UI falls back to an explicitly labelled estimate.
  Future<int?> fetchTodayActiveMinutesFromHealth() async {
    if (!isMobilePlatform) return null;
    try {
      await _ensureHealthConfigured();
      final now = DateTime.now();
      final midnight = DateTime(now.year, now.month, now.day);
      final points = await _health.getHealthDataFromTypes(
        types: const [HealthDataType.WORKOUT],
        startTime: midnight,
        endTime: now,
      );
      if (points.isEmpty) return null;
      var totalMinutes = 0;
      for (final p in points) {
        totalMinutes += p.dateTo.difference(p.dateFrom).inMinutes;
      }
      return totalMinutes > 0 ? totalMinutes : null;
    } catch (_) {
      return null;
    }
  }

  Stream<int>? startStepCountStream() {
    if (!isMobilePlatform) return null;
    try {
      return Pedometer.stepCountStream.map((event) => event.steps);
    } catch (_) {
      return null;
    }
  }

  Stream<AccelerometerEvent>? startAccelerometerStream() {
    if (!isMobilePlatform) return null;
    try {
      return accelerometerEventStream(
        samplingPeriod: SensorInterval.normalInterval,
      );
    } catch (_) {
      return null;
    }
  }
}
