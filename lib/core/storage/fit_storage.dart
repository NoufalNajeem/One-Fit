import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';

import '../models/cycle_models.dart';
import '../models/diet_models.dart';
import '../models/fitness_models.dart';
import '../utils/haptics.dart';
import '../utils/theme_schedule.dart';

/// Offline-first Hive persistence for Fit One.
///
/// Never seeds invented user metrics (steps, water, calories, or weight).
/// Only provides optional starter workout templates clearly marked `isTemplate: true`.
/// New installs switch dark and light by time of day. Off in widget tests,
/// where the theme's flip timer would be left pending.
bool themeAutoByDefault =
    kIsWeb || !Platform.environment.containsKey('FLUTTER_TEST');

class FitStorage {
  FitStorage._();

  static const String profileBoxName = 'fitone_profile';
  static const String foodLogBoxName = 'fitone_food_logs';
  static const String customFoodsBoxName = 'fitone_custom_foods';
  static const String customExercisesBoxName = 'fitone_custom_exercises';
  static const String waterLogBoxName = 'fitone_water_logs';
  static const String weightLogBoxName = 'fitone_weight_logs';
  static const String bodyMeasurementsBoxName = 'fitone_body_measurements';
  static const String progressPhotosBoxName = 'fitone_progress_photos';
  static const String dietBoxName = 'fitone_diet';
  static const String stepSnapshotsBoxName = 'fitone_step_snapshots';
  static const String routinesBoxName = 'fitone_routines';
  static const String sessionsBoxName = 'fitone_workout_sessions';
  static const String settingsBoxName = 'fitone_settings';
  static const String healthVitalsBoxName = 'fitone_health_vitals';
  static const String savedMealsBoxName = 'fitone_saved_meals';
  static const String cycleBoxName = 'fitone_cycle';

  /// Cloud sync state (what was uploaded, sign-in choice). Not part of the
  /// user's data: delete-all leaves it; sign-out clears it.
  static const String syncBoxName = 'fitone_sync';

  static bool _initialized = false;
  static bool _inMemory = false;

  static Future<void> init({bool inMemoryForTests = false}) async {
    if (_initialized) return;
    _inMemory = inMemoryForTests;
    if (!inMemoryForTests) {
      await Hive.initFlutter();
    }

    await _openAllBoxes();
    _initialized = true;
    Haptics.enabled = loadHapticsEnabled();
    await _seedTemplateRoutinesIfEmpty();
  }

  static Future<void> _openAllBoxes() async {
    final memBytes = _inMemory ? Uint8List(0) : null;
    await Future.wait([
      Hive.openBox<dynamic>(profileBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(foodLogBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(customFoodsBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(customExercisesBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(waterLogBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(weightLogBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(bodyMeasurementsBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(progressPhotosBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(dietBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(stepSnapshotsBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(routinesBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(sessionsBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(settingsBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(healthVitalsBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(savedMealsBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(cycleBoxName, bytes: memBytes),
      Hive.openBox<dynamic>(syncBoxName, bytes: memBytes),
    ]);
  }

  /// Clears all boxes cleanly when running in-memory tests.
  static Future<void> resetForTests() async {
    await deleteAllData();
  }

  static String dateKey(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

  static Future<void> _seedTemplateRoutinesIfEmpty() async {
    final routinesBox = Hive.box<dynamic>(routinesBoxName);
    if (routinesBox.isNotEmpty) return;

    final templates = [
      WorkoutRoutine(
        id: 'template_upper_push',
        name: 'Upper body push template',
        exerciseIds: const [
          'barbell_bench_press_medium_grip',
          'dumbbell_shoulder_press',
          'incline_dumbbell_press',
          'triceps_pushdown',
        ],
        weekdays: const [DateTime.monday, DateTime.thursday],
        preferredHour: 18,
        preferredMinute: 0,
        createdAt: DateTime.now(),
        isTemplate: true,
      ),
      WorkoutRoutine(
        id: 'template_home_bodyweight',
        name: 'Home bodyweight circuit template',
        exerciseIds: const [
          'pushups',
          'bodyweight_squat',
          'plank',
          'mountain_climbers',
        ],
        weekdays: const [DateTime.tuesday, DateTime.friday],
        preferredHour: 7,
        preferredMinute: 30,
        createdAt: DateTime.now(),
        isTemplate: true,
      ),
    ];

    for (final template in templates) {
      await routinesBox.put(template.id, template.toMap());
    }
  }

  // Profile & Theme
  static UserProfile loadProfile() {
    final box = Hive.box<dynamic>(profileBoxName);
    final raw = box.get('current_user');
    if (raw is Map) return UserProfile.fromMap(raw);
    return UserProfile.initial();
  }

  static Future<void> saveProfile(UserProfile profile) async {
    await Hive.box<dynamic>(profileBoxName)
        .put('current_user', profile.toMap());
  }

  // --- Health vitals (sleep, heart rate, distance), one entry per day -------

  static HealthVitalsSnapshot? loadHealthVitals(String dateKey) {
    final raw = Hive.box<dynamic>(healthVitalsBoxName).get(dateKey);
    return raw is Map ? HealthVitalsSnapshot.fromMap(raw) : null;
  }

  /// Newest first.
  static List<HealthVitalsSnapshot> loadAllHealthVitals() {
    final list =
        Hive.box<dynamic>(healthVitalsBoxName).values
            .whereType<Map>()
            .map(HealthVitalsSnapshot.fromMap)
            .toList()
          ..sort((a, b) => b.dateKey.compareTo(a.dateKey));
    return list;
  }

  static Future<void> saveHealthVitals(HealthVitalsSnapshot v) async {
    await Hive.box<dynamic>(healthVitalsBoxName).put(v.dateKey, v.toMap());
  }

  // --- Saved diet meals ---------------------------------------------------

  static List<SavedMealPlan> loadSavedMeals() {
    final list =
        Hive.box<dynamic>(savedMealsBoxName).values
            .whereType<Map>()
            .map(SavedMealPlan.fromMap)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  static Future<void> saveSavedMeal(SavedMealPlan plan) async {
    await Hive.box<dynamic>(savedMealsBoxName).put(plan.id, plan.toMap());
  }

  static Future<void> deleteSavedMeal(String id) async {
    await Hive.box<dynamic>(savedMealsBoxName).delete(id);
  }

  // --- Bluetooth devices: last paired heart rate monitor and scale ----------

  /// `kind` is 'hr' or 'scale'. Returns (id, name) or null.
  static (String, String)? loadBleDevice(String kind) {
    final raw = Hive.box<dynamic>(settingsBoxName).get('ble_$kind');
    if (raw is! Map) return null;
    final id = raw['id'] as String?;
    if (id == null || id.isEmpty) return null;
    return (id, (raw['name'] as String?) ?? 'Device');
  }

  static Future<void> saveBleDevice(String kind, String id, String name) async {
    await Hive.box<dynamic>(settingsBoxName)
        .put('ble_$kind', {'id': id, 'name': name});
  }

  static Future<void> forgetBleDevice(String kind) async {
    await Hive.box<dynamic>(settingsBoxName).delete('ble_$kind');
  }

  // --- Switches for watch data (Health vitals) and Bluetooth devices ------

  /// Whether move demos (warm-up, stretch and exercise pictures) show.
  static bool loadMoveDemosOn() =>
      (Hive.box<dynamic>(settingsBoxName).get('move_demos_on') as bool?) ??
      true;

  static Future<void> saveMoveDemosOn(bool on) =>
      Hive.box<dynamic>(settingsBoxName).put('move_demos_on', on);

  /// True once the old Smart chat model file (removed feature) was cleaned.
  static bool loadLegacyModelCleaned() =>
      (Hive.box<dynamic>(settingsBoxName).get('legacy_model_cleaned')
          as bool?) ??
      false;

  static Future<void> saveLegacyModelCleaned() =>
      Hive.box<dynamic>(settingsBoxName).put('legacy_model_cleaned', true);

  static bool loadWatchDataEnabled() =>
      (Hive.box<dynamic>(settingsBoxName).get('watch_data_enabled') as bool?) ??
      true;

  static Future<void> saveWatchDataEnabled(bool on) =>
      Hive.box<dynamic>(settingsBoxName).put('watch_data_enabled', on);

  static bool loadBluetoothEnabled() =>
      (Hive.box<dynamic>(settingsBoxName).get('bluetooth_enabled') as bool?) ??
      true;

  static Future<void> saveBluetoothEnabled(bool on) =>
      Hive.box<dynamic>(settingsBoxName).put('bluetooth_enabled', on);

  /// The one-time "let reminders reach you" sheet was shown (v2 = after the
  /// switch to normal notifications, so updated installs see it once too).
  static bool loadPermissionsPrompted() =>
      (Hive.box<dynamic>(settingsBoxName).get('permissions_prompted_v2')
          as bool?) ??
      false;

  static Future<void> savePermissionsPrompted() =>
      Hive.box<dynamic>(settingsBoxName).put('permissions_prompted_v2', true);

  /// Cycle tracking was switched on once for women who set up the app
  /// before it came on by default (so they get the Cycle tab too).
  static bool loadCycleAutoOnDone() =>
      (Hive.box<dynamic>(settingsBoxName).get('cycle_auto_on_v1') as bool?) ??
      false;

  static Future<void> saveCycleAutoOnDone() =>
      Hive.box<dynamic>(settingsBoxName).put('cycle_auto_on_v1', true);

  /// The first-run app tour was finished or skipped.
  static bool loadTourDone() =>
      (Hive.box<dynamic>(settingsBoxName).get('tour_done') as bool?) ?? false;

  static Future<void> saveTourDone() =>
      Hive.box<dynamic>(settingsBoxName).put('tour_done', true);

  // --- USDA key: lives in SecretStore, never here -------------------------

  /// A key a test build of v1.0.14 may have saved in plain text. Read once
  /// to move it to the encrypted store, then [clearLegacyUsdaApiKey].
  static String loadLegacyUsdaApiKey() =>
      (Hive.box<dynamic>(settingsBoxName).get('usda_api_key') as String?) ?? '';

  static Future<void> clearLegacyUsdaApiKey() async {
    await Hive.box<dynamic>(settingsBoxName).delete('usda_api_key');
  }

  static bool loadDarkMode() {
    return (Hive.box<dynamic>(settingsBoxName).get('dark_mode') as bool?) ??
        true;
  }

  static Future<void> saveDarkMode(bool isDark) async {
    await Hive.box<dynamic>(settingsBoxName).put('dark_mode', isDark);
  }

  // Celebration tracking: persisted as dateKey per goalId
  static String? loadCelebratedDate(String goalId) {
    final raw = Hive.box<dynamic>(settingsBoxName).get('celebrated_$goalId');
    return raw is String ? raw : null;
  }

  static Future<void> markCelebrated(String goalId, String dateKeyStr) async {
    await Hive.box<dynamic>(settingsBoxName)
        .put('celebrated_$goalId', dateKeyStr);
  }

  // Pedometer baseline per dateKey (used to map cumulative device steps to daily steps)
  static int? loadPedometerBaseline(String dateKeyStr) {
    final raw = Hive.box<dynamic>(settingsBoxName)
        .get('phone_base_v2_$dateKeyStr');
    return raw is num ? raw.toInt() : null;
  }

  static Future<void> savePedometerBaseline(
    String dateKeyStr,
    int baseline,
  ) async {
    await Hive.box<dynamic>(settingsBoxName)
        .put('phone_base_v2_$dateKeyStr', baseline);
  }

  // Daily tip dismissal tracking
  static String? loadDismissedTipDateKey() {
    final raw = Hive.box<dynamic>(settingsBoxName).get('dismissed_tip_date');
    return raw is String ? raw : null;
  }

  static Future<void> dismissTipForDate(String dateKeyStr) async {
    await Hive.box<dynamic>(settingsBoxName)
        .put('dismissed_tip_date', dateKeyStr);
  }

  // Consecutive warm-up skips tracking
  static int loadConsecutiveWarmupSkips() {
    final raw = Hive.box<dynamic>(settingsBoxName).get('warmup_skip_streak');
    return raw is num ? raw.toInt() : 0;
  }

  static Future<int> recordWarmupSkipped() async {
    final next = loadConsecutiveWarmupSkips() + 1;
    await Hive.box<dynamic>(settingsBoxName).put('warmup_skip_streak', next);
    return next;
  }

  static Future<void> resetWarmupSkips() async {
    await Hive.box<dynamic>(settingsBoxName).put('warmup_skip_streak', 0);
  }

  static ThemeSchedule loadThemeSchedule() {
    try {
      final box = Hive.box<dynamic>(settingsBoxName);
      final auto = box.get('theme_auto');
      final dark = box.get('theme_dark_from');
      final light = box.get('theme_light_from');
      return ThemeSchedule(
        enabled: auto is bool ? auto : themeAutoByDefault,
        darkFromHour: dark is int ? dark : 19,
        lightFromHour: light is int ? light : 6,
      );
    } catch (_) {
      return const ThemeSchedule();
    }
  }

  static Future<void> saveThemeSchedule(ThemeSchedule s) async {
    final box = Hive.box<dynamic>(settingsBoxName);
    await box.put('theme_auto', s.enabled);
    await box.put('theme_dark_from', s.darkFromHour);
    await box.put('theme_light_from', s.lightFromHour);
  }

  static bool loadHapticsEnabled() {
    try {
      final raw = Hive.box<dynamic>(settingsBoxName).get('haptics_enabled');
      return raw is bool ? raw : true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> saveHapticsEnabled(bool enabled) async {
    await Hive.box<dynamic>(settingsBoxName).put('haptics_enabled', enabled);
  }

  // Food Logs & Custom Foods
  static List<FoodLogEntry> loadFoodLogsForDateKey(String targetDateKey) {
    final box = Hive.box<dynamic>(foodLogBoxName);
    return box.values
        .whereType<Map>()
        .map(FoodLogEntry.fromMap)
        .where((e) => dateKey(e.loggedAt) == targetDateKey)
        .toList()
      ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
  }

  static List<FoodLogEntry> loadAllFoodLogs() {
    final box = Hive.box<dynamic>(foodLogBoxName);
    return box.values.whereType<Map>().map(FoodLogEntry.fromMap).toList()
      ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
  }

  static Future<void> addFoodLog(FoodLogEntry entry) async {
    await Hive.box<dynamic>(foodLogBoxName).put(entry.id, entry.toMap());
  }

  static Future<void> removeFoodLog(String id) async {
    await Hive.box<dynamic>(foodLogBoxName).delete(id);
  }

  static List<FoodItem> loadCustomFoods() {
    final box = Hive.box<dynamic>(customFoodsBoxName);
    return box.values.whereType<Map>().map(FoodItem.fromMap).toList();
  }

  static Future<void> saveCustomFood(FoodItem item) async {
    await Hive.box<dynamic>(customFoodsBoxName).put(item.id, item.toMap());
  }

  static List<Exercise> loadCustomExercises() {
    final box = Hive.box<dynamic>(customExercisesBoxName);
    return box.values.whereType<Map>().map(Exercise.fromMap).toList();
  }

  static Future<void> saveCustomExercise(Exercise exercise) async {
    await Hive.box<dynamic>(customExercisesBoxName)
        .put(exercise.id, exercise.toMap());
  }

  static Future<void> deleteCustomExercise(String id) async {
    await Hive.box<dynamic>(customExercisesBoxName).delete(id);
  }

  // Water Logs
  static List<WaterLogEntry> loadWaterLogsForDateKey(String targetDateKey) {
    final box = Hive.box<dynamic>(waterLogBoxName);
    return box.values
        .whereType<Map>()
        .map(WaterLogEntry.fromMap)
        .where((e) => dateKey(e.loggedAt) == targetDateKey)
        .toList()
      ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
  }

  static List<WaterLogEntry> loadAllWaterLogs() {
    return Hive.box<dynamic>(waterLogBoxName).values
        .whereType<Map>()
        .map(WaterLogEntry.fromMap)
        .toList();
  }

  static Future<void> addWaterLog(WaterLogEntry entry) async {
    await Hive.box<dynamic>(waterLogBoxName).put(entry.id, entry.toMap());
  }

  static Future<void> removeWaterLog(String id) async {
    await Hive.box<dynamic>(waterLogBoxName).delete(id);
  }

  // Weight Entries (one per dateKey; editing replaces the day's entry)
  static List<WeightEntry> loadWeightEntries() {
    final box = Hive.box<dynamic>(weightLogBoxName);
    return box.values.whereType<Map>().map(WeightEntry.fromMap).toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
  }

  static Future<void> upsertWeightEntry(WeightEntry entry) async {
    await Hive.box<dynamic>(weightLogBoxName).put(entry.dateKey, entry.toMap());
  }

  // Body measurements (waist, neck, ... one entry per day)
  static List<BodyMeasurement> loadBodyMeasurements() {
    final box = Hive.box<dynamic>(bodyMeasurementsBoxName);
    return box.values.whereType<Map>().map(BodyMeasurement.fromMap).toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
  }

  static Future<void> upsertBodyMeasurement(BodyMeasurement entry) async {
    await Hive.box<dynamic>(bodyMeasurementsBoxName)
        .put(entry.dateKey, entry.toMap());
  }

  static Future<void> deleteBodyMeasurement(String dateKeyStr) async {
    await Hive.box<dynamic>(bodyMeasurementsBoxName).delete(dateKeyStr);
  }

  // Progress photos (metadata only; files are stored by ProgressPhotoStore)
  static List<ProgressPhoto> loadProgressPhotos() {
    final box = Hive.box<dynamic>(progressPhotosBoxName);
    return box.values.whereType<Map>().map(ProgressPhoto.fromMap).toList()
      ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
  }

  static Future<void> upsertProgressPhoto(ProgressPhoto photo) async {
    await Hive.box<dynamic>(progressPhotosBoxName).put(photo.id, photo.toMap());
  }

  static Future<void> deleteProgressPhoto(String id) async {
    await Hive.box<dynamic>(progressPhotosBoxName).delete(id);
  }

  // Diet plan (one plan at a time)
  static DietPlan? loadDietPlan() {
    final raw = Hive.box<dynamic>(dietBoxName).get('current');
    if (raw is! Map) return null;
    try {
      return DietPlan.fromMap(raw);
    } catch (_) {
      return null; // an unreadable plan is treated as no plan
    }
  }

  static Future<void> saveDietPlan(DietPlan plan) async {
    await Hive.box<dynamic>(dietBoxName).put('current', plan.toMap());
  }

  static Future<void> clearDietPlan() async {
    await Hive.box<dynamic>(dietBoxName).delete('current');
  }

  // Step Snapshots
  static StepSnapshot? loadStepSnapshot(String dateKeyStr) {
    final raw = Hive.box<dynamic>(stepSnapshotsBoxName).get(dateKeyStr);
    return raw is Map ? StepSnapshot.fromMap(raw) : null;
  }

  static List<StepSnapshot> loadAllStepSnapshots() {
    return Hive.box<dynamic>(stepSnapshotsBoxName).values
        .whereType<Map>()
        .map(StepSnapshot.fromMap)
        .toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
  }

  static Future<void> saveStepSnapshot(StepSnapshot snapshot) async {
    await Hive.box<dynamic>(stepSnapshotsBoxName)
        .put(snapshot.dateKey, snapshot.toMap());
  }

  // Workout Routines & Sessions
  static List<WorkoutRoutine> loadRoutines() {
    return Hive.box<dynamic>(routinesBoxName).values
        .whereType<Map>()
        .map(WorkoutRoutine.fromMap)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  static Future<void> saveRoutine(WorkoutRoutine routine) async {
    await Hive.box<dynamic>(routinesBoxName).put(routine.id, routine.toMap());
  }

  static Future<void> deleteRoutine(String id) async {
    await Hive.box<dynamic>(routinesBoxName).delete(id);
  }

  static List<WorkoutSession> loadSessions() {
    return Hive.box<dynamic>(sessionsBoxName).values
        .whereType<Map>()
        .map(WorkoutSession.fromMap)
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  }

  static Future<void> saveSession(WorkoutSession session) async {
    await Hive.box<dynamic>(sessionsBoxName).put(session.id, session.toMap());
  }

  static Future<void> deleteSession(String id) async {
    await Hive.box<dynamic>(sessionsBoxName).delete(id);
  }

  // --- Cycle tracking (offline only; in export and delete-all) -----------

  static CycleSettings loadCycleSettings() {
    final raw = Hive.box<dynamic>(cycleBoxName).get('settings');
    return raw is Map ? CycleSettings.fromMap(raw) : const CycleSettings();
  }

  static Future<void> saveCycleSettings(CycleSettings s) =>
      Hive.box<dynamic>(cycleBoxName).put('settings', s.toMap());

  static List<CyclePeriodRange> loadCyclePeriods() {
    final raw = Hive.box<dynamic>(cycleBoxName).get('periods');
    if (raw is! List) return [];
    return [
      for (final m in raw)
        if (m is Map) CyclePeriodRange.fromMap(m),
    ]..sort((a, b) => a.start.compareTo(b.start));
  }

  static Future<void> saveCyclePeriods(List<CyclePeriodRange> periods) =>
      Hive.box<dynamic>(cycleBoxName)
          .put('periods', [for (final p in periods) p.toMap()]);

  static Map<String, CycleDailyLog> loadCycleLogs() {
    final raw = Hive.box<dynamic>(cycleBoxName).get('logs');
    if (raw is! Map) return {};
    return {
      for (final e in raw.entries)
        if (e.value is Map)
          e.key as String: CycleDailyLog.fromMap(e.value as Map),
    };
  }

  static Future<void> saveCycleLogs(Map<String, CycleDailyLog> logs) =>
      Hive.box<dynamic>(cycleBoxName)
          .put('logs', {for (final e in logs.entries) e.key: e.value.toMap()});

  static String exportAllToJson() {
    final payload = {
      'exportedAt': DateTime.now().toIso8601String(),
      'profile': loadProfile().toMap(),
      'foodLogs': loadAllFoodLogs().map((e) => e.toMap()).toList(),
      'customFoods': loadCustomFoods().map((e) => e.toMap()).toList(),
      'customExercises': loadCustomExercises().map((e) => e.toMap()).toList(),
      'waterLogs': loadAllWaterLogs().map((e) => e.toMap()).toList(),
      'weightEntries': loadWeightEntries().map((e) => e.toMap()).toList(),
      'bodyMeasurements': loadBodyMeasurements().map((e) => e.toMap()).toList(),
      'progressPhotos': loadProgressPhotos().map((e) => e.toMap()).toList(),
      'dietPlan': loadDietPlan()?.toMap(),
      'stepSnapshots': loadAllStepSnapshots().map((e) => e.toMap()).toList(),
      'routines': loadRoutines().map((e) => e.toMap()).toList(),
      'workoutSessions': loadSessions().map((e) => e.toMap()).toList(),
      'healthVitals': loadAllHealthVitals().map((e) => e.toMap()).toList(),
      'savedMeals': loadSavedMeals().map((e) => e.toMap()).toList(),
      'cycle': {
        'settings': loadCycleSettings().toMap(),
        'periods': loadCyclePeriods().map((e) => e.toMap()).toList(),
        'logs': loadCycleLogs().values.map((e) => e.toMap()).toList(),
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Future<void> deleteAllData() async {
    await Future.wait([
      Hive.box<dynamic>(profileBoxName).clear(),
      Hive.box<dynamic>(foodLogBoxName).clear(),
      Hive.box<dynamic>(customFoodsBoxName).clear(),
      Hive.box<dynamic>(customExercisesBoxName).clear(),
      Hive.box<dynamic>(waterLogBoxName).clear(),
      Hive.box<dynamic>(weightLogBoxName).clear(),
      Hive.box<dynamic>(bodyMeasurementsBoxName).clear(),
      Hive.box<dynamic>(progressPhotosBoxName).clear(),
      Hive.box<dynamic>(dietBoxName).clear(),
      Hive.box<dynamic>(stepSnapshotsBoxName).clear(),
      Hive.box<dynamic>(routinesBoxName).clear(),
      Hive.box<dynamic>(sessionsBoxName).clear(),
      Hive.box<dynamic>(settingsBoxName).clear(),
      Hive.box<dynamic>(healthVitalsBoxName).clear(),
      Hive.box<dynamic>(savedMealsBoxName).clear(),
      Hive.box<dynamic>(cycleBoxName).clear(),
    ]);
    await _seedTemplateRoutinesIfEmpty();
  }
}
