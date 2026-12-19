import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';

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

  static const List<HealthDataType> _readTypes = [
    HealthDataType.STEPS,
    HealthDataType.ACTIVE_ENERGY_BURNED,
    HealthDataType.WEIGHT,
    HealthDataType.WORKOUT,
  ];

  static const List<HealthDataAccess> _readOnlyPermissions = [
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
    HealthDataAccess.READ,
  ];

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
        healthGranted = await _health.hasPermissions(
              _readTypes,
              permissions: _readOnlyPermissions,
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

  /// Requests READ-ONLY authorization for steps, active energy, weight, and workouts.
  Future<bool> requestHealthAuthorization() async {
    if (!isMobilePlatform) return false;
    try {
      await _ensureHealthConfigured();
      return await _health.requestAuthorization(
        _readTypes,
        permissions: _readOnlyPermissions,
      );
    } catch (_) {
      return false;
    }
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
