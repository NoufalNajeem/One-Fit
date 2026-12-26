import 'cycle_provider.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:material_ui/material_ui.dart';

import '../models/fitness_models.dart';
import '../services/notification_service.dart';
import '../services/online_food_service.dart';
import '../services/secret_store.dart';
import 'diet_providers.dart';
import 'vitals_provider.dart';
import '../services/progress_photo_service.dart';
import '../storage/fit_storage.dart';
import '../utils/haptics.dart';
import '../utils/health_calculators.dart';
import '../utils/workout_analytics.dart';
import '../utils/theme_schedule.dart';

// -----------------------------------------------------------------------------
// Theme & Navigation
// -----------------------------------------------------------------------------

class ThemeModeNotifier extends Notifier<ThemeMode> {
  Timer? _flipTimer;
  AppLifecycleListener? _lifecycle;

  @override
  ThemeMode build() {
    ref.onDispose(() {
      _flipTimer?.cancel();
      _lifecycle?.dispose();
    });
    final schedule = ref.watch(themeScheduleProvider);
    if (schedule.enabled) {
      final now = DateTime.now();
      _flipTimer = Timer(
        schedule.nextChange(now).difference(now) + const Duration(seconds: 1),
        ref.invalidateSelf,
      );
      try {
        _lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
      } catch (_) {
        // No Flutter binding (pure unit tests): the timer still works.
      }
      return schedule.isDarkAt(now) ? ThemeMode.dark : ThemeMode.light;
    }
    return FitStorage.loadDarkMode() ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> toggle() async {
    final nextDark = state != ThemeMode.dark;
    state = nextDark ? ThemeMode.dark : ThemeMode.light;
    await FitStorage.saveDarkMode(nextDark);
  }

  Future<void> setDarkMode(bool isDark) async {
    state = isDark ? ThemeMode.dark : ThemeMode.light;
    await FitStorage.saveDarkMode(isDark);
  }
}

/// Dark/light by time of day (Settings > Display). On for new installs.
class ThemeScheduleNotifier extends Notifier<ThemeSchedule> {
  @override
  ThemeSchedule build() => FitStorage.loadThemeSchedule();

  Future<void> set(ThemeSchedule next) async {
    state = next;
    try {
      await FitStorage.saveThemeSchedule(next);
    } catch (_) {}
  }
}

final themeScheduleProvider =
    NotifierProvider<ThemeScheduleNotifier, ThemeSchedule>(
      ThemeScheduleNotifier.new,
    );

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Settings toggle for vibration feedback on important buttons.
class HapticsEnabledNotifier extends Notifier<bool> {
  @override
  bool build() => Haptics.enabled;

  Future<void> set(bool enabled) async {
    Haptics.enabled = enabled;
    state = enabled;
    if (enabled) Haptics.selection();
    try {
      await FitStorage.saveHapticsEnabled(enabled);
    } catch (_) {}
  }
}

final hapticsEnabledProvider = NotifierProvider<HapticsEnabledNotifier, bool>(
  HapticsEnabledNotifier.new,
);

class NavTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) => state = index;
}

final navTabProvider = NotifierProvider<NavTabNotifier, int>(
  NavTabNotifier.new,
);

/// A sub-tab to open on one of the tab pages (from Kai): [tab] is the
/// bottom-bar tab id, [sub] the tab inside it (Nutrition: Daily log, Food
/// search, Your diet, Calculator; Workouts: Plan, Exercises, History;
/// Profile: Progress, Recomp, Settings, Guide).
class PageRequest {
  const PageRequest(this.tab, this.sub);

  final int tab;
  final int sub;
}

class PageRequestNotifier extends Notifier<PageRequest?> {
  @override
  PageRequest? build() => null;

  void request(int tab, int sub) => state = PageRequest(tab, sub);
  void done() => state = null;
}

final pageRequestProvider = NotifierProvider<PageRequestNotifier, PageRequest?>(
  PageRequestNotifier.new,
);

/// "Open food search with the keyboard up" requests (from Quick add). The
/// Nutrition screen handles a request once and marks it done.
class FoodSearchRequestNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;
  void done() => state = false;
}

/// "Open the Start workout choices" requests (from Quick add).
final startWorkoutRequestProvider =
    NotifierProvider<FoodSearchRequestNotifier, bool>(
      FoodSearchRequestNotifier.new,
    );

final foodSearchRequestProvider =
    NotifierProvider<FoodSearchRequestNotifier, bool>(
      FoodSearchRequestNotifier.new,
    );

// -----------------------------------------------------------------------------
// Current Local Date Provider (rolls over at midnight and on app resume)
// -----------------------------------------------------------------------------

class CurrentDateKeyNotifier extends Notifier<String> {
  Timer? _midnightTimer;
  AppLifecycleListener? _lifecycle;

  @override
  String build() {
    ref.onDispose(() {
      _midnightTimer?.cancel();
      _lifecycle?.dispose();
    });
    _scheduleMidnightTick();
    try {
      _lifecycle = AppLifecycleListener(onResume: refreshDate);
    } catch (_) {
      // No Flutter binding (pure unit tests): the midnight timer still works.
    }
    return FitStorage.dateKey(DateTime.now());
  }

  void refreshDate() {
    final current = FitStorage.dateKey(DateTime.now());
    if (current != state) {
      state = current;
    }
    _scheduleMidnightTick();
  }

  /// Exposed for unit testing day rollover deterministically.
  void setDateKeyForTest(String dateKey) {
    state = dateKey;
  }

  void _scheduleMidnightTick() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay = nextMidnight.difference(now) + const Duration(seconds: 1);
    _midnightTimer = Timer(delay, refreshDate);
  }
}

final currentDateKeyProvider = NotifierProvider<CurrentDateKeyNotifier, String>(
  CurrentDateKeyNotifier.new,
);

// -----------------------------------------------------------------------------
// User Profile & Computed Nutrition / Hydration Plan
// -----------------------------------------------------------------------------

class UserProfileNotifier extends Notifier<UserProfile> {
  @override
  UserProfile build() => FitStorage.loadProfile();

  Future<void> updateProfile(UserProfile updated) async {
    state = updated;
    await FitStorage.saveProfile(updated);
  }

  /// Picks a new profile picture and keeps only the latest one on disk.
  Future<AddPhotoResult> changeAvatar(PhotoOrigin origin) async {
    try {
      final picked = await ref.read(photoSourceProvider).pick(origin);
      if (picked == null) return AddPhotoResult.cancelled;
      final store = ref.read(avatarStoreProvider);
      final name = await store.save(
        picked,
        'avatar_${DateTime.now().millisecondsSinceEpoch}',
      );
      final old = state.avatarFileName;
      final next = state.copyWith(avatarFileName: name);
      state = next;
      await FitStorage.saveProfile(next);
      if (old != null && old != name) await store.delete(old);
      return AddPhotoResult.added;
    } catch (_) {
      return AddPhotoResult.failed;
    }
  }

  Future<void> removeAvatar() async {
    final old = state.avatarFileName;
    final next = state.copyWith(clearAvatar: true);
    state = next;
    await FitStorage.saveProfile(next);
    if (old != null) {
      try {
        await ref.read(avatarStoreProvider).delete(old);
      } catch (_) {}
    }
  }

  Future<void> completeOnboarding(UserProfile completed) async {
    final saved = completed.copyWith(onboardingComplete: true);
    state = saved;
    await FitStorage.saveProfile(saved);
    final todayKey = ref.read(currentDateKeyProvider);
    await ref
        .read(weightEntriesProvider.notifier)
        .logWeight(weightKg: saved.weightKg, dateKey: todayKey);
  }

  Future<void> deleteAllData() async {
    // Folders can be unavailable (permissions, desktop, tests); never let that
    // stop the rest of the data from being deleted.
    for (final store in [
      ref.read(photoStoreProvider),
      ref.read(avatarStoreProvider),
    ]) {
      try {
        await store.deleteAll();
      } catch (_) {}
    }
    await FitStorage.deleteAllData();
    state = UserProfile.initial();
    await _reloadData();
  }

  /// Re-reads everything from Hive after cloud sync wrote into it (sign-in
  /// on a new phone) or emptied it (sign-out).
  Future<void> reloadFromStorage() async {
    state = FitStorage.loadProfile();
    await _reloadData();
  }

  Future<void> _reloadData() async {
    ref.invalidate(themeModeProvider);
    ref.invalidate(dietPlansProvider);
    ref.invalidate(healthVitalsProvider);
    ref.invalidate(bodyMeasurementsProvider);
    ref.invalidate(progressPhotosProvider);
    ref.invalidate(dietPlanProvider);
    ref.invalidate(foodLogProvider);
    ref.invalidate(customFoodsProvider);
    ref.invalidate(customExercisesProvider);
    ref.invalidate(waterLogProvider);
    ref.invalidate(weightEntriesProvider);
    ref.invalidate(stepHistoryProvider);
    ref.invalidate(routinesProvider);
    ref.invalidate(workoutSessionsProvider);
    ref.invalidate(cycleProvider);
    // Cancels cycle reminders now that the data is gone.
    await ref.read(cycleProvider.notifier).reschedule();
  }
}

final userProfileProvider = NotifierProvider<UserProfileNotifier, UserProfile>(
  UserProfileNotifier.new,
);

final nutritionPlanProvider = Provider<NutritionPlan>((ref) {
  final profile = ref.watch(userProfileProvider);
  final stepSnapshot = ref.watch(todayStepSnapshotProvider);
  return HealthCalculators.buildNutritionPlan(
    profile,
    exerciseMinutesToday: stepSnapshot.activeMinutes,
  );
});

// -----------------------------------------------------------------------------
// Food Logs & Custom Foods (scoped to today's dateKey, zero fallbacks)
// -----------------------------------------------------------------------------

class FoodLogNotifier extends Notifier<List<FoodLogEntry>> {
  @override
  List<FoodLogEntry> build() {
    final dateKey = ref.watch(currentDateKeyProvider);
    return FitStorage.loadFoodLogsForDateKey(dateKey);
  }

  Future<FoodLogEntry> logFood({
    required FoodItem food,
    required MealSlot mealSlot,
    double servings = 1.0,
    OilLevel? oilLevel,
    DateTime? timestamp,
  }) async {
    Haptics.light();
    // Without a time: now for the current meal, the meal's usual time for
    // one already past today (so the day reads in order).
    final clockNow = DateTime.now();
    final now = timestamp ?? MealSlot.logTime(mealSlot, clockNow, clockNow);
    final adjusted = HealthCalculators.applyOilLevel(
      food,
      oilLevel,
      servings: servings,
    );
    final appliedOil = food.supportsOilLevel
        ? (oilLevel ?? OilLevel.normal)
        : null;
    final labelSuffix = appliedOil != null ? ' (${appliedOil.label})' : '';
    final entry = FoodLogEntry(
      // From the clock, not the log time, so two foods logged to the same
      // past meal never share an id.
      id: 'food_${DateTime.now().microsecondsSinceEpoch}',
      foodId: food.id,
      foodName: food.name,
      servingLabel: '${food.servingLabel}$labelSuffix',
      mealSlot: mealSlot,
      servings: servings,
      calories: adjusted.calories,
      proteinG: adjusted.proteinG,
      carbsG: adjusted.carbsG,
      fatG: adjusted.fatG,
      loggedAt: now,
      oilLevel: appliedOil,
      proteinQuality: food.proteinQuality,
    );
    final todayKey = ref.read(currentDateKeyProvider);
    if (FitStorage.dateKey(now) == todayKey) {
      state = [entry, ...state];
    }
    await FitStorage.addFoodLog(entry);
    _bump();
    return entry;
  }

  /// Logs ready-made meal items (from the meal builder or a saved diet
  /// meal) to [mealSlot], one entry per food, in the order given.
  Future<List<FoodLogEntry>> logMealItems({
    required List<DietMealItem> items,
    required MealSlot mealSlot,
    DateTime? timestamp,
  }) async {
    if (items.isEmpty) return const [];
    Haptics.light();
    final clockNow = DateTime.now();
    final base = timestamp ?? MealSlot.logTime(mealSlot, clockNow, clockNow);
    final entries = <FoodLogEntry>[
      for (var i = 0; i < items.length; i++)
        FoodLogEntry(
          id: 'food_${base.microsecondsSinceEpoch + i}',
          foodId: items[i].foodId,
          foodName: items[i].foodName,
          servingLabel: items[i].servingLabel,
          mealSlot: mealSlot,
          servings: items[i].servings,
          calories: items[i].calories,
          proteinG: items[i].proteinG,
          carbsG: items[i].carbsG,
          fatG: items[i].fatG,
          loggedAt: base.add(Duration(microseconds: i)),
          oilLevel: items[i].oilLevel,
          proteinQuality: items[i].proteinQuality,
        ),
    ];
    final todayKey = ref.read(currentDateKeyProvider);
    if (FitStorage.dateKey(base) == todayKey) {
      state = [...entries.reversed, ...state];
    }
    for (final e in entries) {
      await FitStorage.addFoodLog(e);
    }
    _bump();
    return entries;
  }

  Future<void> restoreEntry(FoodLogEntry entry) async {
    final todayKey = ref.read(currentDateKeyProvider);
    if (FitStorage.dateKey(entry.loggedAt) == todayKey) {
      state = [entry, ...state]
        ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    }
    await FitStorage.addFoodLog(entry);
    _bump();
  }

  Future<void> removeFood(String id) async {
    state = state.where((e) => e.id != id).toList();
    await FitStorage.removeFoodLog(id);
    _bump();
  }

  /// Replaces a logged food (new amount, meal or day), keeping its id.
  Future<void> updateEntry(FoodLogEntry updated) async {
    final todayKey = ref.read(currentDateKeyProvider);
    final rest = state.where((e) => e.id != updated.id);
    state = [
      ...rest,
      if (FitStorage.dateKey(updated.loggedAt) == todayKey) updated,
    ]..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    await FitStorage.addFoodLog(updated);
    _bump();
  }

  /// Tells views of past days (which read storage) to reload.
  void _bump() => ref.read(foodLogRevisionProvider.notifier).bump();
}

final foodLogProvider = NotifierProvider<FoodLogNotifier, List<FoodLogEntry>>(
  FoodLogNotifier.new,
);

/// Meals the person built and saved, to log again in one tap any day.
class DietPlansNotifier extends Notifier<List<SavedMealPlan>> {
  @override
  List<SavedMealPlan> build() => FitStorage.loadSavedMeals();

  /// Adds a new plan or replaces the one with the same id.
  Future<void> savePlan(SavedMealPlan plan) async {
    final exists = state.any((p) => p.id == plan.id);
    state = exists
        ? [for (final p in state) p.id == plan.id ? plan : p]
        : [plan, ...state];
    await FitStorage.saveSavedMeal(plan);
  }

  Future<void> deletePlan(String id) async {
    state = state.where((p) => p.id != id).toList();
    await FitStorage.deleteSavedMeal(id);
  }

  /// Logs every food of [plan] to today's [SavedMealPlan.mealSlot] (or
  /// [slot] if given) in one go.
  Future<List<FoodLogEntry>> logSavedMealPlan(
    SavedMealPlan plan, {
    MealSlot? slot,
  }) => ref
      .read(foodLogProvider.notifier)
      .logMealItems(items: plan.items, mealSlot: slot ?? plan.mealSlot);
}

final dietPlansProvider =
    NotifierProvider<DietPlansNotifier, List<SavedMealPlan>>(
      DietPlansNotifier.new,
    );

/// Exercises the person created. Merged into the exercise library.
class CustomExercisesNotifier extends Notifier<List<Exercise>> {
  @override
  List<Exercise> build() => FitStorage.loadCustomExercises();

  Future<void> add(Exercise exercise) async {
    state = [...state.where((e) => e.id != exercise.id), exercise];
    await FitStorage.saveCustomExercise(exercise);
  }

  Future<void> remove(String id) async {
    state = state.where((e) => e.id != id).toList();
    await FitStorage.deleteCustomExercise(id);
  }
}

final customExercisesProvider =
    NotifierProvider<CustomExercisesNotifier, List<Exercise>>(
      CustomExercisesNotifier.new,
    );

class CustomFoodsNotifier extends Notifier<List<FoodItem>> {
  @override
  List<FoodItem> build() => FitStorage.loadCustomFoods();

  Future<void> addCustomFood(FoodItem item) async {
    state = [item, ...state];
    await FitStorage.saveCustomFood(item);
  }

  /// Saves a food picked from an online lookup so it works offline next time.
  /// Returns the already-saved copy if the same product was added before.
  Future<FoodItem> saveOnlineFood(FoodItem item) async {
    final existing = state.where((f) => f.id == item.id).firstOrNull;
    if (existing != null) return existing;
    await addCustomFood(item);
    return item;
  }
}

/// USDA FoodData Central key typed in Settings, kept encrypted in
/// [SecretStore] (Android Keystore / iOS Keychain). Never shipped inside the
/// app, never shown in full, never exported. Empty means USDA is off.
///
/// A build-time key (`--dart-define=USDA_API_KEY=...`) still works for
/// private builds, but anyone with that APK could extract it, so shared
/// builds leave it out.
class UsdaApiKeyNotifier extends Notifier<String> {
  static const _secretName = 'usda_api_key';

  @override
  String build() {
    Future.microtask(_load);
    return UsdaFoodSource.configuredKey;
  }

  Future<void> _load() async {
    // Move a key saved in plain text by an earlier test build.
    final legacy = FitStorage.loadLegacyUsdaApiKey();
    if (legacy.isNotEmpty) {
      await SecretStore.instance.write(_secretName, legacy);
      await FitStorage.clearLegacyUsdaApiKey();
    }
    final saved = await SecretStore.instance.read(_secretName) ?? '';
    if (saved.isNotEmpty) state = saved;
  }

  /// Saves [key] encrypted; an empty key removes it.
  Future<void> set(String key) async {
    final k = key.trim();
    if (k.isEmpty) {
      await SecretStore.instance.delete(_secretName);
      state = UsdaFoodSource.configuredKey;
    } else {
      await SecretStore.instance.write(_secretName, k);
      state = k;
    }
  }
}

final usdaApiKeyProvider = NotifierProvider<UsdaApiKeyNotifier, String>(
  UsdaApiKeyNotifier.new,
);

/// Online food lookup: Open Food Facts (barcodes, packaged foods and dishes,
/// tried in several spellings) plus USDA (generic foods and mixed dishes)
/// when a key is set. Tests override this.
final onlineFoodSourceProvider = Provider<OnlineFoodSource>((ref) {
  final usdaKey = ref.watch(usdaApiKeyProvider);
  return VariantFoodSource(
    CompositeOnlineFoodSource([
      OpenFoodFactsTextSource(),
      OpenFoodFactsSource(),
      if (usdaKey.isNotEmpty) UsdaFoodSource(apiKey: usdaKey),
    ]),
  );
});

final customFoodsProvider =
    NotifierProvider<CustomFoodsNotifier, List<FoodItem>>(
      CustomFoodsNotifier.new,
    );

class DailyNutritionTotals {
  const DailyNutritionTotals({
    required this.calories,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  final double calories;
  final double proteinG;
  final double carbsG;
  final double fatG;
}

/// Pure aggregation of today's logged food entries (zero invented fallbacks).
/// Goes up whenever a food log is added, changed or removed, so screens that
/// read past days from storage reload.
class FoodLogRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final foodLogRevisionProvider = NotifierProvider<FoodLogRevisionNotifier, int>(
  FoodLogRevisionNotifier.new,
);

/// The day shown in Nutrition > Daily log (date only). Null means today.
class FoodLogDayNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void show(DateTime? day) {
    if (day == null) {
      state = null;
      return;
    }
    final d = DateTime(day.year, day.month, day.day);
    final now = DateTime.now();
    state = d == DateTime(now.year, now.month, now.day) ? null : d;
  }
}

final foodLogDayProvider = NotifierProvider<FoodLogDayNotifier, DateTime?>(
  FoodLogDayNotifier.new,
);

/// Food logged on the day with [dateKey] (yyyy-MM-dd), newest first.
final dayFoodLogProvider = Provider.family<List<FoodLogEntry>, String>((
  ref,
  dateKey,
) {
  final today = ref.watch(currentDateKeyProvider);
  if (dateKey == today) return ref.watch(foodLogProvider);
  ref.watch(foodLogRevisionProvider);
  return FitStorage.loadFoodLogsForDateKey(dateKey);
});

/// Totals for a list of logged foods.
DailyNutritionTotals totalsOf(List<FoodLogEntry> logs) => DailyNutritionTotals(
  calories: logs.fold(0, (s, e) => s + e.calories),
  proteinG: logs.fold(0, (s, e) => s + e.proteinG),
  carbsG: logs.fold(0, (s, e) => s + e.carbsG),
  fatG: logs.fold(0, (s, e) => s + e.fatG),
);

final todayNutritionTotalsProvider = Provider<DailyNutritionTotals>((ref) {
  final logs = ref.watch(foodLogProvider);
  return DailyNutritionTotals(
    calories: logs.fold(0, (s, e) => s + e.calories),
    proteinG: logs.fold(0, (s, e) => s + e.proteinG),
    carbsG: logs.fold(0, (s, e) => s + e.carbsG),
    fatG: logs.fold(0, (s, e) => s + e.fatG),
  );
});

// -----------------------------------------------------------------------------
// Water Intake Logs (scoped to today's dateKey, zero fallbacks)
// -----------------------------------------------------------------------------

class WaterLogNotifier extends Notifier<List<WaterLogEntry>> {
  @override
  List<WaterLogEntry> build() {
    final dateKey = ref.watch(currentDateKeyProvider);
    return FitStorage.loadWaterLogsForDateKey(dateKey);
  }

  Future<void> _syncWaterReminders() async {
    final profile = ref.read(userProfileProvider);
    final plan = ref.read(nutritionPlanProvider);
    final consumedMl = state.fold<int>(0, (sum, entry) => sum + entry.amountMl);
    await NotificationService.instance.syncWaterReminders(
      intervalMinutes: profile.waterIntervalMinutes,
      consumedMl: consumedMl,
      goalMl: plan.waterGoalMl,
      wakingStartHour: profile.wakingStartHour,
      wakingEndHour: profile.wakingEndHour,
      enabled: profile.waterRemindersEnabled && profile.onboardingComplete,
    );
  }

  Future<WaterLogEntry> addWater(int amountMl, {DateTime? timestamp}) async {
    final now = timestamp ?? DateTime.now();
    final entry = WaterLogEntry(
      id: 'water_${now.microsecondsSinceEpoch}',
      amountMl: amountMl,
      loggedAt: now,
    );
    final todayKey = ref.read(currentDateKeyProvider);
    if (FitStorage.dateKey(now) == todayKey) {
      state = [entry, ...state];
    }
    await FitStorage.addWaterLog(entry);
    await _syncWaterReminders();
    return entry;
  }

  Future<void> restoreEntry(WaterLogEntry entry) async {
    final todayKey = ref.read(currentDateKeyProvider);
    if (FitStorage.dateKey(entry.loggedAt) == todayKey) {
      state = [entry, ...state]
        ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    }
    await FitStorage.addWaterLog(entry);
    await _syncWaterReminders();
  }

  Future<void> removeEntry(String id) async {
    state = state.where((e) => e.id != id).toList();
    await FitStorage.removeWaterLog(id);
    await _syncWaterReminders();
  }
}

final waterLogProvider =
    NotifierProvider<WaterLogNotifier, List<WaterLogEntry>>(
      WaterLogNotifier.new,
    );

final todayWaterMlProvider = Provider<int>((ref) {
  final logs = ref.watch(waterLogProvider);
  return logs.fold(0, (sum, entry) => sum + entry.amountMl);
});

// -----------------------------------------------------------------------------
// Weight History
// -----------------------------------------------------------------------------

class WeightEntriesNotifier extends Notifier<List<WeightEntry>> {
  @override
  List<WeightEntry> build() => FitStorage.loadWeightEntries();

  Future<void> logWeight({required double weightKg, String? dateKey}) async {
    final now = DateTime.now();
    final String key = dateKey ?? ref.read(currentDateKeyProvider);
    final entry = WeightEntry(
      dateKey: key,
      weightKg: HealthCalculators.clampWeightKg(weightKg),
      recordedAt: now,
    );
    final next = [...state.where((e) => e.dateKey != key), entry]
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    state = next;
    await FitStorage.upsertWeightEntry(entry);

    if (key == ref.read(currentDateKeyProvider)) {
      final currentProfile = ref.read(userProfileProvider);
      if (currentProfile.weightKg != entry.weightKg) {
        await ref
            .read(userProfileProvider.notifier)
            .updateProfile(currentProfile.copyWith(weightKg: entry.weightKg));
      }
    }
  }
}

class BodyMeasurementsNotifier extends Notifier<List<BodyMeasurement>> {
  @override
  List<BodyMeasurement> build() => FitStorage.loadBodyMeasurements();

  /// Saves today's (or [dateKey]'s) measurements, merging with any entry
  /// already logged that day so a partial update never erases other values.
  Future<void> save({
    String? dateKey,
    double? waistCm,
    double? neckCm,
    double? hipCm,
    double? chestCm,
    double? armCm,
    double? thighCm,
    double? bodyFatPct,
  }) async {
    final String key = dateKey ?? ref.read(currentDateKeyProvider);
    final existing = state.where((e) => e.dateKey == key).firstOrNull;
    final base =
        existing ?? BodyMeasurement(dateKey: key, recordedAt: DateTime.now());
    final entry = base.copyWith(
      waistCm: waistCm,
      neckCm: neckCm,
      hipCm: hipCm,
      chestCm: chestCm,
      armCm: armCm,
      thighCm: thighCm,
      bodyFatPct: bodyFatPct,
    );
    state = [...state.where((e) => e.dateKey != key), entry]
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    await FitStorage.upsertBodyMeasurement(entry);
  }

  Future<void> remove(String dateKey) async {
    state = state.where((e) => e.dateKey != dateKey).toList();
    await FitStorage.deleteBodyMeasurement(dateKey);
  }
}

final bodyMeasurementsProvider =
    NotifierProvider<BodyMeasurementsNotifier, List<BodyMeasurement>>(
      BodyMeasurementsNotifier.new,
    );

// -----------------------------------------------------------------------------
// Progress photos (private, on-device)
// -----------------------------------------------------------------------------

final photoSourceProvider = Provider<PhotoSource>(
  (ref) => const ImagePickerPhotoSource(),
);

final photoStoreProvider = Provider<ProgressPhotoStore>(
  (ref) => ProgressPhotoStore(),
);

/// Private folder holding the single profile picture.
final avatarStoreProvider = Provider<ProgressPhotoStore>((ref) {
  return ProgressPhotoStore(
    baseDir: () async {
      final docs = await getApplicationDocumentsDirectory();
      return Directory('${docs.path}/profile_photo');
    },
  );
});

final avatarStoreReadyProvider = FutureProvider<ProgressPhotoStore>((
  ref,
) async {
  final store = ref.watch(avatarStoreProvider);
  await store.ensureReady();
  return store;
});

/// Completes once the photo folder exists, so widgets can read files sync.
final photoStoreReadyProvider = FutureProvider<ProgressPhotoStore>((ref) async {
  final store = ref.watch(photoStoreProvider);
  await store.ensureReady();
  return store;
});

enum AddPhotoResult { added, cancelled, failed }

class ProgressPhotosNotifier extends Notifier<List<ProgressPhoto>> {
  @override
  List<ProgressPhoto> build() => FitStorage.loadProgressPhotos();

  Future<AddPhotoResult> add({
    required PhotoAngle angle,
    required PhotoOrigin origin,
  }) async {
    try {
      final picked = await ref.read(photoSourceProvider).pick(origin);
      if (picked == null) return AddPhotoResult.cancelled;

      final now = DateTime.now();
      final id = 'photo_${now.microsecondsSinceEpoch}';
      final fileName = await ref.read(photoStoreProvider).save(picked, id);
      final String dateKey = ref.read(currentDateKeyProvider);
      final photo = ProgressPhoto(
        id: id,
        dateKey: dateKey,
        angle: angle,
        fileName: fileName,
        recordedAt: now,
      );
      state = [...state, photo]
        ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
      await FitStorage.upsertProgressPhoto(photo);
      return AddPhotoResult.added;
    } catch (_) {
      return AddPhotoResult.failed;
    }
  }

  Future<void> remove(ProgressPhoto photo) async {
    state = state.where((p) => p.id != photo.id).toList();
    await FitStorage.deleteProgressPhoto(photo.id);
    try {
      await ref.read(photoStoreProvider).delete(photo.fileName);
    } catch (_) {}
  }
}

final progressPhotosProvider =
    NotifierProvider<ProgressPhotosNotifier, List<ProgressPhoto>>(
      ProgressPhotosNotifier.new,
    );

final weightEntriesProvider =
    NotifierProvider<WeightEntriesNotifier, List<WeightEntry>>(
      WeightEntriesNotifier.new,
    );

// -----------------------------------------------------------------------------
// Step Snapshots & Daily Rollover (zero invented 6,240 default)
// -----------------------------------------------------------------------------

class StepHistoryNotifier extends Notifier<List<StepSnapshot>> {
  @override
  List<StepSnapshot> build() => FitStorage.loadAllStepSnapshots();

  Future<void> upsertSnapshot(StepSnapshot snapshot) async {
    final next = [
      ...state.where((s) => s.dateKey != snapshot.dateKey),
      snapshot,
    ]..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    state = next;
    await FitStorage.saveStepSnapshot(snapshot);
  }
}

final stepHistoryProvider =
    NotifierProvider<StepHistoryNotifier, List<StepSnapshot>>(
      StepHistoryNotifier.new,
    );

final todayStepSnapshotProvider = Provider<StepSnapshot>((ref) {
  final todayKey = ref.watch(currentDateKeyProvider);
  final history = ref.watch(stepHistoryProvider);
  for (final snap in history) {
    if (snap.dateKey == todayKey) return snap;
  }
  return StepSnapshot(
    dateKey: todayKey,
    steps: 0,
    activeMinutes: 0,
    updatedAt: DateTime.now(),
  );
});

// -----------------------------------------------------------------------------
// Workout Routines & Sessions
// -----------------------------------------------------------------------------

class RoutinesNotifier extends Notifier<List<WorkoutRoutine>> {
  @override
  List<WorkoutRoutine> build() => FitStorage.loadRoutines();

  Future<void> saveRoutine(WorkoutRoutine routine) async {
    final exists = state.any((r) => r.id == routine.id);
    state = exists
        ? state.map((r) => r.id == routine.id ? routine : r).toList()
        : [...state, routine];
    await FitStorage.saveRoutine(routine);
  }

  Future<void> deleteRoutine(String id) async {
    state = state.where((r) => r.id != id).toList();
    await FitStorage.deleteRoutine(id);
  }

  Future<void> incrementCompleted(String id) async {
    for (final r in state) {
      if (r.id == id) {
        final updated = r.copyWith(completedCount: r.completedCount + 1);
        await saveRoutine(updated);
        return;
      }
    }
  }

  Future<void> saveDayPlan({
    required int weekday,
    required String dayLabel,
    required bool isRestDay,
    required List<PlannedExercise> plannedExercises,
  }) async {
    final id = WorkoutAnalytics.dayPlanId(weekday);
    WorkoutRoutine? existing;
    for (final r in state) {
      if (r.id == id) {
        existing = r;
        break;
      }
    }
    final routine = WorkoutRoutine(
      id: id,
      name:
          '${WorkoutAnalytics.weekdayNames[weekday - 1]}: ${isRestDay ? 'Rest day' : dayLabel}',
      dayLabel: isRestDay ? 'Rest day' : dayLabel,
      isRestDay: isRestDay,
      plannedExercises: isRestDay ? const [] : plannedExercises,
      exerciseIds: isRestDay
          ? const []
          : plannedExercises.map((e) => e.exerciseId).toList(),
      weekdays: [weekday],
      preferredHour: existing?.preferredHour ?? 18,
      preferredMinute: existing?.preferredMinute ?? 0,
      createdAt: existing?.createdAt ?? DateTime.now(),
      isTemplate: false,
      completedCount: existing?.completedCount ?? 0,
    );
    await saveRoutine(routine);
  }

  Future<void> applySplitTemplate(SplitProgramTemplate template) async {
    for (final day in template.days) {
      await saveDayPlan(
        weekday: day.weekday,
        dayLabel: day.dayLabel,
        isRestDay: day.isRestDay,
        plannedExercises: day.plannedExercises,
      );
    }
  }
}

final routinesProvider =
    NotifierProvider<RoutinesNotifier, List<WorkoutRoutine>>(
      RoutinesNotifier.new,
    );

/// Resolves the 7 weekly day slots (Mon=1 .. Sun=7). Days without a saved
/// `week_day_<n>` plan fall back to any matching custom routine for that weekday
/// or an unconfigured Rest placeholder (never inventing exercises).
final weeklyDayPlansProvider = Provider<List<WorkoutRoutine>>((ref) {
  final routines = ref.watch(routinesProvider);
  final byId = {for (final r in routines) r.id: r};
  final custom = routines.where((r) => !r.isTemplate).toList();

  return List<WorkoutRoutine>.generate(7, (idx) {
    final weekday = idx + 1;
    final id = WorkoutAnalytics.dayPlanId(weekday);
    final saved = byId[id];
    if (saved != null) return saved;

    for (final r in custom) {
      if (r.weekdays.contains(weekday)) {
        return r;
      }
    }

    return WorkoutRoutine(
      id: id,
      name: '${WorkoutAnalytics.weekdayNames[idx]}: Rest day',
      dayLabel: 'Rest day',
      isRestDay: true,
      exerciseIds: const [],
      weekdays: [weekday],
      preferredHour: 18,
      preferredMinute: 0,
      createdAt: DateTime(2026),
    );
  });
});

final todayDayPlanProvider = Provider<WorkoutRoutine?>((ref) {
  final routines = ref.watch(routinesProvider);
  final custom = routines.where((r) => !r.isTemplate).toList();
  if (custom.isEmpty) return null;

  final todayKey = ref.watch(currentDateKeyProvider);
  final now = DateTime.tryParse(todayKey) ?? DateTime.now();
  final weekly = ref.watch(weeklyDayPlansProvider);
  return weekly[now.weekday - 1];
});

class WorkoutSessionsNotifier extends Notifier<List<WorkoutSession>> {
  @override
  List<WorkoutSession> build() => FitStorage.loadSessions();

  Future<void> saveSession(WorkoutSession session) async {
    final exists = state.any((s) => s.id == session.id);
    state = exists
        ? state.map((s) => s.id == session.id ? session : s).toList()
        : [session, ...state];
    await FitStorage.saveSession(session);
  }

  Future<void> discardSession(String id) async {
    state = state.where((s) => s.id != id).toList();
    await FitStorage.deleteSession(id);
  }
}

final workoutSessionsProvider =
    NotifierProvider<WorkoutSessionsNotifier, List<WorkoutSession>>(
      WorkoutSessionsNotifier.new,
    );

final activeWorkoutSessionProvider = Provider<WorkoutSession?>((ref) {
  final sessions = ref.watch(workoutSessionsProvider);
  for (final s in sessions) {
    if (s.isInProgress) return s;
  }
  return null;
});

/// Keeps water reminders and optional evening daily summary notifications
/// synchronized on app launch, app resume, day rollover, and profile/goal updates.
final notificationCoordinatorProvider = Provider<void>((ref) {
  void syncAll() {
    final profile = ref.read(userProfileProvider);
    final plan = ref.read(nutritionPlanProvider);
    final waterMl = ref.read(todayWaterMlProvider);

    unawaited(
      NotificationService.instance.syncWaterReminders(
        intervalMinutes: profile.waterIntervalMinutes,
        consumedMl: waterMl,
        goalMl: plan.waterGoalMl,
        wakingStartHour: profile.wakingStartHour,
        wakingEndHour: profile.wakingEndHour,
        enabled: profile.waterRemindersEnabled && profile.onboardingComplete,
      ),
    );

    final dayPlans = ref.read(weeklyDayPlansProvider);

    // 11 PM good night for everyone; no setting.
    unawaited(
      NotificationService.instance.syncBedtimeReminder(
        enabled: profile.onboardingComplete,
      ),
    );
    unawaited(
      NotificationService.instance.syncWeeklyCheckInReminder(
        enabled:
            profile.measurementReminderEnabled && profile.onboardingComplete,
      ),
    );
    unawaited(
      NotificationService.instance.scheduleDailySummary(
        nextWorkoutTitle: WorkoutAnalytics.nextWorkoutSummaryLabel(
          plans: dayPlans,
          now: DateTime.now(),
          summaryHour: 22,
        ),
        enabled: profile.dailySummaryEnabled && profile.onboardingComplete,
      ),
    );
  }

  // Many changes can arrive together (a water log changes the total and the
  // profile listeners); reschedule once after they settle.
  Timer? debounce;
  void syncSoon() {
    debounce?.cancel();
    debounce = Timer(const Duration(seconds: 2), syncAll);
  }

  ref.onDispose(() => debounce?.cancel());

  AppLifecycleListener? lifecycle;
  try {
    lifecycle = AppLifecycleListener(onResume: syncAll);
    ref.onDispose(lifecycle.dispose);
  } catch (_) {}

  ref.listen<String>(currentDateKeyProvider, (_, _) => syncSoon());
  ref.listen<UserProfile>(userProfileProvider, (_, _) => syncSoon());
  ref.listen<NutritionPlan>(nutritionPlanProvider, (_, _) => syncSoon());
  ref.listen<int>(todayWaterMlProvider, (_, _) => syncSoon());

  Future.microtask(syncAll);
});
