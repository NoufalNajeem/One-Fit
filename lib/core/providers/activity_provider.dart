import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../models/fitness_models.dart';
import '../services/notification_service.dart';
import '../services/sensor_health_service.dart';
import '../storage/fit_storage.dart';
import '../utils/health_calculators.dart';
import '../utils/step_sources.dart';
import 'fit_providers.dart';
import 'vitals_provider.dart';

class ActivityState {
  const ActivityState({
    required this.dateKey,
    required this.todaySteps,
    required this.activeMinutes,
    this.activeMinutesEstimated = true,
    required this.lastMovementAt,
    required this.idleAlertActive,
    required this.pedometerAvailable,
    required this.isPaused,
    required this.healthSyncedAt,
    required this.statusNote,
    this.phoneSteps = 0,
    this.healthSteps,
    this.healthSource,
    this.manualSteps = 0,
    this.stepSource = 'Phone',
    this.phoneAtHealthSync,
  });

  /// Phone count when Health was last read (see [StepSources]).
  final int? phoneAtHealthSync;

  final String dateKey;

  /// What the app shows: the higher of the phone count (plus manual steps)
  /// and the Health count, never both added. See [StepSources].
  final int todaySteps;

  /// This phone's step sensor, today.
  final int phoneSteps;

  /// Health Connect / Apple Health, best single app; null until synced.
  final int? healthSteps;
  final String? healthSource;
  final int manualSteps;

  /// Where [todaySteps] comes from ("Phone", "Noise"...).
  final String stepSource;
  final int activeMinutes;
  final bool activeMinutesEstimated;
  final DateTime lastMovementAt;
  final bool idleAlertActive;
  final bool pedometerAvailable;
  final bool isPaused;
  final DateTime? healthSyncedAt;
  final String statusNote;

  int idleMinutes(DateTime now) =>
      math.max(0, now.difference(lastMovementAt).inMinutes);

  ActivityState copyWith({
    String? dateKey,
    int? todaySteps,
    int? activeMinutes,
    bool? activeMinutesEstimated,
    DateTime? lastMovementAt,
    bool? idleAlertActive,
    bool? pedometerAvailable,
    bool? isPaused,
    DateTime? healthSyncedAt,
    bool clearHealthSyncedAt = false,
    String? statusNote,
    int? phoneSteps,
    int? healthSteps,
    String? healthSource,
    bool clearHealth = false,
    int? manualSteps,
    String? stepSource,
    int? phoneAtHealthSync,
  }) {
    return ActivityState(
      phoneAtHealthSync: clearHealth
          ? null
          : (phoneAtHealthSync ?? this.phoneAtHealthSync),
      phoneSteps: phoneSteps ?? this.phoneSteps,
      healthSteps: clearHealth ? null : (healthSteps ?? this.healthSteps),
      healthSource: clearHealth ? null : (healthSource ?? this.healthSource),
      manualSteps: manualSteps ?? this.manualSteps,
      stepSource: stepSource ?? this.stepSource,
      dateKey: dateKey ?? this.dateKey,
      todaySteps: todaySteps ?? this.todaySteps,
      activeMinutes: activeMinutes ?? this.activeMinutes,
      activeMinutesEstimated:
          activeMinutesEstimated ?? this.activeMinutesEstimated,
      lastMovementAt: lastMovementAt ?? this.lastMovementAt,
      idleAlertActive: idleAlertActive ?? this.idleAlertActive,
      pedometerAvailable: pedometerAvailable ?? this.pedometerAvailable,
      isPaused: isPaused ?? this.isPaused,
      healthSyncedAt: clearHealthSyncedAt
          ? null
          : (healthSyncedAt ?? this.healthSyncedAt),
      statusNote: statusNote ?? this.statusNote,
    );
  }
}

/// Manages daily step tracking, foreground accelerometer idle detection,
/// waking-hours background move reminders, Health sync, and batched Hive persistence.
///
/// NOTE: Accelerometer idle monitoring runs only while the app is active in the
/// foreground; streams pause on [AppLifecycleState.paused] and schedule a
/// waking-hours move reminder notification instead, cancelling it on resume
/// when steps increased.
class ActivityNotifier extends Notifier<ActivityState> {
  StreamSubscription<int>? _stepSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  static const Duration _movementUpdateGap = Duration(seconds: 10);
  Timer? _idleTimer;
  AppLifecycleListener? _lifecycle;

  /// Re-reads Health every 5 minutes while the app is open, so new watch
  /// readings appear without tapping Sync. Stopped when the app is in the
  /// background (Android does not let apps read Health Connect there).
  Timer? _healthTimer;
  static const Duration healthRefreshEvery = Duration(minutes: 5);

  void _startHealthTimer() {
    _healthTimer?.cancel();
    _healthTimer = Timer.periodic(healthRefreshEvery, (_) {
      if (!state.isPaused) autoSyncWithHealthIfAuthorized();
    });
  }

  @visibleForTesting
  bool get healthTimerRunning => _healthTimer?.isActive ?? false;
  int? _pedometerBaseline;
  int? _lastRawDeviceSteps;
  int _pausedSteps = 0;
  DateTime _lastPersistedAt = DateTime.fromMillisecondsSinceEpoch(0);
  final IdleMotionAnalyzer _analyzer = IdleMotionAnalyzer();

  static const Duration _persistBatchInterval = Duration(minutes: 5);

  @visibleForTesting
  bool get isMonitoringActive =>
      _stepSub != null || _accelSub != null || _idleTimer != null;

  @override
  ActivityState build() {
    ref.onDispose(_cleanupAll);
    final dateKey = ref.read(currentDateKeyProvider);
    final persisted = FitStorage.loadStepSnapshot(dateKey);
    _pedometerBaseline = FitStorage.loadPedometerBaseline(dateKey);

    _lifecycle?.dispose();
    try {
      _lifecycle = AppLifecycleListener(
        onPause: _onAppPaused,
        onResume: _onAppResumed,
      );
    } catch (_) {
      _lifecycle = null;
    }

    // Keep streams and lifecycle listener alive across midnight rollover instead
    // of watching currentDateKeyProvider in build() and tearing everything down.
    ref.listen<String>(currentDateKeyProvider, (prev, next) {
      if (prev != null && prev != next) {
        _handleDayRollover(prev, next);
      }
    });

    if (ref.read(userProfileProvider).onboardingComplete) {
      Future.microtask(autoSyncWithHealthIfAuthorized);
      _startHealthTimer();
    }

    final legacyHealth = persisted?.syncedFromHealth == true;
    return ActivityState(
      dateKey: dateKey,
      todaySteps: persisted?.steps ?? 0,
      // Older saves had one mixed number: treat it as Health if it was
      // synced, else as phone steps.
      phoneSteps:
          persisted?.phoneSteps ?? (legacyHealth ? 0 : (persisted?.steps ?? 0)),
      healthSteps:
          persisted?.healthSteps ?? (legacyHealth ? persisted?.steps : null),
      healthSource:
          persisted?.healthSource ??
          (persisted?.stepSource == 'Phone' ? null : persisted?.stepSource),
      manualSteps: persisted?.manualSteps ?? 0,
      phoneAtHealthSync: persisted?.phoneAtHealthSync,
      stepSource: persisted?.stepSource ?? (legacyHealth ? 'Health' : 'Phone'),
      activeMinutes: persisted?.activeMinutes ?? 0,
      activeMinutesEstimated: persisted?.activeMinutesEstimated ?? true,
      lastMovementAt: DateTime.now(),
      idleAlertActive: false,
      pedometerAvailable: false,
      isPaused: false,
      healthSyncedAt: persisted?.syncedFromHealth == true
          ? persisted?.updatedAt
          : null,
      statusNote: 'Manual step tracking ready',
    );
  }

  void startMonitoring({
    @visibleForTesting Stream<int>? stepStreamOverride,
    @visibleForTesting Stream<AccelerometerEvent>? accelStreamOverride,
  }) {
    if (_stepSub != null || _accelSub != null) return;
    final sensorService = SensorHealthService.instance;
    if (!sensorService.isMobilePlatform &&
        stepStreamOverride == null &&
        accelStreamOverride == null) {
      state = state.copyWith(
        pedometerAvailable: false,
        statusNote: 'Manual mode on desktop or simulator',
      );
      return;
    }

    try {
      final stepStream =
          stepStreamOverride ?? sensorService.startStepCountStream();
      if (stepStream != null) {
        _stepSub = stepStream.listen(
          (rawDeviceSteps) => _handlePedometerReading(rawDeviceSteps),
          onError: (_) {
            state = state.copyWith(
              pedometerAvailable: false,
              statusNote: 'Step sensor unavailable — manual entry active',
            );
          },
        );
      }

      final accelStream =
          accelStreamOverride ?? sensorService.startAccelerometerStream();
      if (accelStream != null) {
        _accelSub = accelStream.listen((event) {
          if (_analyzer.isSignificantMovement(event.x, event.y, event.z)) {
            // The sensor fires many times a second while walking. Idle is
            // judged in whole minutes, so one update every few seconds is
            // plenty and keeps Today from rebuilding on every sample.
            final now = DateTime.now();
            if (state.idleAlertActive ||
                now.difference(state.lastMovementAt) >= _movementUpdateGap) {
              state = state.copyWith(
                lastMovementAt: now,
                idleAlertActive: false,
              );
            }
          }
        }, onError: (_) {});
      }

      _idleTimer ??= Timer.periodic(
        const Duration(minutes: 1),
        (_) => _evaluateIdleState(),
      );
    } catch (_) {}
  }

  Future<void> _handleDayRollover(
    String prevDateKey,
    String nextDateKey,
  ) async {
    // Flush yesterday's in-memory steps before resetting for the new day.
    if (state.dateKey == prevDateKey && state.todaySteps > 0) {
      await _persistSnapshotFor(
        dateKey: prevDateKey,
        steps: state.todaySteps,
        activeMinutes: state.activeMinutes,
        activeMinutesEstimated: state.activeMinutesEstimated,
        syncedFromHealth: state.healthSyncedAt != null,
        phoneSteps: state.phoneSteps,
        healthSteps: state.healthSteps,
        manualSteps: state.manualSteps,
        stepSource: state.stepSource,
      );
    }

    final persistedNext = FitStorage.loadStepSnapshot(nextDateKey);
    if (_lastRawDeviceSteps != null) {
      _pedometerBaseline =
          _lastRawDeviceSteps! - (persistedNext?.phoneSteps ?? 0);
      await FitStorage.savePedometerBaseline(nextDateKey, _pedometerBaseline!);
    } else {
      _pedometerBaseline = FitStorage.loadPedometerBaseline(nextDateKey);
    }

    state = state.copyWith(
      dateKey: nextDateKey,
      todaySteps: persistedNext?.steps ?? 0,
      phoneSteps: persistedNext?.phoneSteps ?? 0,
      healthSteps: persistedNext?.healthSteps,
      clearHealth: persistedNext?.healthSteps == null,
      manualSteps: persistedNext?.manualSteps ?? 0,
      phoneAtHealthSync: persistedNext?.phoneAtHealthSync,
      stepSource: persistedNext?.stepSource ?? 'Phone',
      activeMinutes: persistedNext?.activeMinutes ?? 0,
      activeMinutesEstimated: persistedNext?.activeMinutesEstimated ?? true,
      idleAlertActive: false,
      clearHealthSyncedAt: persistedNext?.syncedFromHealth != true,
      healthSyncedAt: persistedNext?.syncedFromHealth == true
          ? persistedNext?.updatedAt
          : null,
    );
  }

  void _handlePedometerReading(int rawDeviceSteps) {
    _lastRawDeviceSteps = rawDeviceSteps;
    final activeDateKey = ref.read(currentDateKeyProvider);
    if (activeDateKey != state.dateKey) {
      // Flush yesterday cleanly if pedometer event arrives at midnight first.
      unawaited(_handleDayRollover(state.dateKey, activeDateKey));
    }

    if (_pedometerBaseline == null || rawDeviceSteps < _pedometerBaseline!) {
      // First reading today or device rebooted (cumulative counter reset).
      // Only the phone's own count continues; watch steps are never added.
      _pedometerBaseline = rawDeviceSteps - state.phoneSteps;
      FitStorage.savePedometerBaseline(activeDateKey, _pedometerBaseline!);
    }

    final phone = math.max(0, rawDeviceSteps - (_pedometerBaseline ?? 0));
    state = _withSteps(
      state.copyWith(
        dateKey: activeDateKey,
        phoneSteps: phone,
        pedometerAvailable: true,
      ),
    );

    final now = DateTime.now();
    if (now.difference(_lastPersistedAt) >= _persistBatchInterval) {
      _persistSnapshot(syncedFromHealth: false);
    }
  }

  void _evaluateIdleState() {
    if (state.isPaused) return;
    final profile = ref.read(userProfileProvider);
    if (!profile.idleAlertsEnabled) return;

    final now = DateTime.now();
    final sedentary = _analyzer.isSedentary(
      lastActiveAt: state.lastMovementAt,
      now: now,
      thresholdMinutes: profile.idleAlertMinutes,
    );
    if (sedentary && !state.idleAlertActive) {
      state = state.copyWith(idleAlertActive: true);
      NotificationService.instance.showIdleAlert(state.idleMinutes(now));
    }
  }

  Future<void> _onAppPaused() async {
    _healthTimer?.cancel();
    _pausedSteps = state.todaySteps;
    state = state.copyWith(isPaused: true);
    await _persistSnapshot(syncedFromHealth: state.healthSyncedAt != null);
    await _pauseStreams();

    final profile = ref.read(userProfileProvider);
    await NotificationService.instance.scheduleIdleReminderForBackground(
      delayMinutes: profile.idleAlertMinutes,
      wakingStartHour: profile.wakingStartHour,
      wakingEndHour: profile.wakingEndHour,
      enabled: profile.idleAlertsEnabled && profile.onboardingComplete,
    );
  }

  Future<void> _onAppResumed() async {
    _startHealthTimer();
    ref.read(currentDateKeyProvider.notifier).refreshDate();
    final hadMovementWhilePaused = state.todaySteps > _pausedSteps;
    state = state.copyWith(
      isPaused: false,
      lastMovementAt: hadMovementWhilePaused ? DateTime.now() : null,
      idleAlertActive: hadMovementWhilePaused ? false : null,
    );
    await NotificationService.instance.cancelIdleReminder();
    startMonitoring();
    await autoSyncWithHealthIfAuthorized();
    if (state.todaySteps > _pausedSteps) {
      state = state.copyWith(
        lastMovementAt: DateTime.now(),
        idleAlertActive: false,
      );
      await NotificationService.instance.cancelIdleReminder();
    }
  }

  Future<void> _pauseStreams() async {
    await _stepSub?.cancel();
    await _accelSub?.cancel();
    _stepSub = null;
    _accelSub = null;
    _idleTimer?.cancel();
    _idleTimer = null;
  }

  Future<void> addManualSteps(int delta) async {
    final manual = math.max(-state.phoneSteps, state.manualSteps + delta);
    state = _withSteps(
      state.copyWith(
        manualSteps: manual,
        lastMovementAt: DateTime.now(),
        idleAlertActive: false,
      ),
    );
    await _persistSnapshot(syncedFromHealth: false);
  }

  /// Auto-syncs steps and active minutes on launch/resume when permission was
  /// already granted, without prompting the user.
  Future<bool> autoSyncWithHealthIfAuthorized() async {
    if (!ref.read(watchDataEnabledProvider)) return false;
    final permitted = await SensorHealthService.instance.hasHealthPermission();
    if (!permitted) return false;
    return _syncHealthValues();
  }

  Future<bool> syncWithHealth() async {
    if (!ref.read(watchDataEnabledProvider)) return false;
    final granted = await SensorHealthService.instance
        .requestHealthAuthorization();
    if (!granted) {
      state = state.copyWith(
        statusNote: 'Health permission not granted — manual mode active',
      );
      return false;
    }
    return _syncHealthValues();
  }

  Future<bool> _syncHealthValues() async {
    final best = await SensorHealthService.instance.fetchTodayStepsBestSource();
    final healthSteps = best?.$1;
    final healthActiveMins = await SensorHealthService.instance
        .fetchTodayActiveMinutesFromHealth();

    final (mergedSteps, source) = StepSources.combine(
      phone: state.phoneSteps,
      manual: state.manualSteps,
      phoneLive: _phoneLive(state),
      health: healthSteps ?? state.healthSteps,
      healthSource: best?.$2 ?? state.healthSource,
      // A fresh Health count starts the live phone top-up from now.
      phoneAtHealthSync: healthSteps != null
          ? state.phoneSteps
          : state.phoneAtHealthSync,
    );
    final hasMeasuredActiveMins =
        healthActiveMins != null && healthActiveMins > 0;
    final nextActiveMins = hasMeasuredActiveMins
        ? healthActiveMins
        : (state.activeMinutesEstimated
              ? (mergedSteps / 100).round()
              : state.activeMinutes);

    state = state.copyWith(
      todaySteps: mergedSteps,
      stepSource: source,
      healthSteps: healthSteps,
      healthSource: best?.$2,
      phoneAtHealthSync: healthSteps != null ? state.phoneSteps : null,
      activeMinutes: nextActiveMins,
      activeMinutesEstimated: hasMeasuredActiveMins
          ? false
          : state.activeMinutesEstimated,
      healthSyncedAt: DateTime.now(),
      statusNote: healthSteps != null
          ? 'Synced from Health'
          : 'Health connected: no steps there yet',
    );
    await _persistSnapshot(syncedFromHealth: true);
    // Sleep, heart rate and distance from a watch or band, when Health has
    // them. Failures leave the step sync untouched.
    try {
      await ref.read(healthVitalsProvider.notifier).syncFromHealth();
    } catch (_) {}
    return true;
  }

  void triggerIdleAlertForDebug() {
    final profile = ref.read(userProfileProvider);
    state = state.copyWith(
      lastMovementAt: DateTime.now().subtract(
        Duration(minutes: profile.idleAlertMinutes),
      ),
      idleAlertActive: true,
    );
    if (profile.idleAlertsEnabled) {
      NotificationService.instance.showIdleAlert(profile.idleAlertMinutes);
    }
  }

  void dismissIdleAlert() {
    state = state.copyWith(
      lastMovementAt: DateTime.now(),
      idleAlertActive: false,
    );
  }

  Future<void> _persistSnapshot({required bool syncedFromHealth}) {
    return _persistSnapshotFor(
      dateKey: state.dateKey,
      steps: state.todaySteps,
      activeMinutes: state.activeMinutes,
      activeMinutesEstimated: state.activeMinutesEstimated,
      syncedFromHealth: syncedFromHealth,
      phoneSteps: state.phoneSteps,
      healthSteps: state.healthSteps,
      manualSteps: state.manualSteps,
      stepSource: state.stepSource,
      healthSource: state.healthSource,
      phoneAtHealthSync: state.phoneAtHealthSync,
    );
  }

  /// [s] with the shown steps recomputed from the phone, manual and Health
  /// counts (the higher wins; they are never added) and active minutes
  /// re-estimated when they are not measured.
  ActivityState _withSteps(ActivityState s) {
    final (steps, source) = StepSources.combine(
      phone: s.phoneSteps,
      manual: s.manualSteps,
      phoneLive: _phoneLive(s),
      health: s.healthSteps,
      healthSource: s.healthSource,
      phoneAtHealthSync: s.phoneAtHealthSync,
    );
    return s.copyWith(
      todaySteps: steps,
      stepSource: source,
      activeMinutes: s.activeMinutesEstimated
          ? (steps / 100).round()
          : s.activeMinutes,
      statusNote: source == 'Phone'
          ? (s.pedometerAvailable
                ? 'Live from this phone'
                : 'Counting with this phone')
          : source.endsWith('+ phone')
          ? 'Watch steps plus live phone steps since the last check'
          : 'From $source',
    );
  }

  /// The phone's own count is the main one when its step sensor works (live
  /// readings arrived) or it has counted anything today.
  static bool _phoneLive(ActivityState s) =>
      s.pedometerAvailable || s.phoneSteps > 0;

  Future<void> _persistSnapshotFor({
    required String dateKey,
    required int steps,
    required int activeMinutes,
    required bool activeMinutesEstimated,
    required bool syncedFromHealth,
    int? phoneSteps,
    int? healthSteps,
    int manualSteps = 0,
    String? stepSource,
    String? healthSource,
    int? phoneAtHealthSync,
  }) async {
    _lastPersistedAt = DateTime.now();
    final snapshot = StepSnapshot(
      dateKey: dateKey,
      steps: steps,
      activeMinutes: activeMinutes,
      activeMinutesEstimated: activeMinutesEstimated,
      updatedAt: _lastPersistedAt,
      syncedFromHealth: syncedFromHealth,
      phoneSteps: phoneSteps,
      healthSteps: healthSteps,
      manualSteps: manualSteps,
      stepSource: stepSource,
      healthSource: healthSource,
      phoneAtHealthSync: phoneAtHealthSync,
    );
    await ref.read(stepHistoryProvider.notifier).upsertSnapshot(snapshot);
  }

  void _cleanupAll() {
    _healthTimer?.cancel();
    _healthTimer = null;
    _pauseStreams();
    _lifecycle?.dispose();
    _lifecycle = null;
  }
}

final activityProvider = NotifierProvider<ActivityNotifier, ActivityState>(
  ActivityNotifier.new,
);
