import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/fitness_models.dart';
import '../storage/fit_storage.dart';
import '../utils/health_calculators.dart';
import 'fit_providers.dart';

final bundledFoodsProvider = FutureProvider<List<FoodItem>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/foods.json');
  final decoded = jsonDecode(raw) as List<dynamic>;
  return decoded
      .whereType<Map<dynamic, dynamic>>()
      .map(FoodItem.fromMap)
      .toList();
});

final allFoodsProvider = Provider<AsyncValue<List<FoodItem>>>((ref) {
  final custom = ref.watch(customFoodsProvider);
  final bundled = ref.watch(bundledFoodsProvider);
  final pref = ref.watch(
    userProfileProvider.select((p) => p.cuisinePreference),
  );
  return bundled.whenData((items) {
    final all = [...custom, ...items];
    if (pref == CuisinePreference.kerala) {
      // Prioritize Kerala items first while preserving custom foods at the top.
      final customPart = all.where((f) => f.isCustom).toList();
      final keralaPart = all
          .where(
            (f) =>
                !f.isCustom &&
                (f.cuisine == 'kerala' || f.category == 'Kerala'),
          )
          .toList();
      final restPart = all
          .where(
            (f) =>
                !f.isCustom && f.cuisine != 'kerala' && f.category != 'Kerala',
          )
          .toList();
      return [...customPart, ...keralaPart, ...restPart];
    }
    return all;
  });
});

final popularFoodsProvider = Provider<List<FoodItem>>((ref) {
  final allFoods = ref.watch(allFoodsProvider).value ?? const [];
  final pref = ref.watch(
    userProfileProvider.select((p) => p.cuisinePreference),
  );
  if (allFoods.isEmpty) return const [];
  if (pref == CuisinePreference.kerala) {
    final kerala = allFoods
        .where((f) => f.cuisine == 'kerala' || f.category == 'Kerala')
        .take(12)
        .toList();
    if (kerala.isNotEmpty) return kerala;
  }
  return allFoods.take(12).toList();
});

const List<FoodCombo> keralaFoodCombos = [
  FoodCombo(
    id: 'combo_puttu_kadala',
    name: 'Puttu + kadala curry',
    subtitle: 'Complementary cereal & chickpea breakfast',
    mealSlot: MealSlot.breakfast,
    itemIds: ['kerala_rice_puttu', 'kerala_kadala_curry'],
  ),
  FoodCombo(
    id: 'combo_appam_stew',
    name: 'Appam + veg stew',
    subtitle: '2 appams with coconut milk vegetable stew',
    mealSlot: MealSlot.breakfast,
    itemIds: ['kerala_appam', 'kerala_appam', 'kerala_veg_stew'],
  ),
  FoodCombo(
    id: 'combo_appam_egg_roast',
    name: 'Appam + egg roast',
    subtitle: '2 appams with complete protein egg roast',
    mealSlot: MealSlot.breakfast,
    itemIds: ['kerala_appam', 'kerala_appam', 'kerala_egg_roast'],
  ),
  FoodCombo(
    id: 'combo_rice_meen_thoran',
    name: 'Matta rice + meen curry + thoran',
    subtitle: 'Balanced Kerala lunch with complete fish protein',
    mealSlot: MealSlot.lunch,
    itemIds: [
      'kerala_matta_rice',
      'kerala_meen_curry',
      'kerala_cabbage_thoran',
    ],
  ),
  FoodCombo(
    id: 'combo_kappa_meen',
    name: 'Kappa + meen curry',
    subtitle: 'Boiled tapioca with spicy Kerala fish curry',
    mealSlot: MealSlot.dinner,
    itemIds: ['kerala_kappa_boiled', 'kerala_meen_curry'],
  ),
  FoodCombo(
    id: 'combo_parotta_beef',
    name: 'Parotta + beef ularthiyathu',
    subtitle: '1 parotta with roasted Kerala beef',
    mealSlot: MealSlot.dinner,
    itemIds: ['kerala_malabar_parotta', 'kerala_beef_ularthiyathu'],
  ),
  FoodCombo(
    id: 'combo_sadya',
    name: 'Kerala sadya plate',
    subtitle: 'Traditional feast plate with rice, parippu, avial & payasam',
    mealSlot: MealSlot.lunch,
    itemIds: ['kerala_sadya_plate'],
  ),
];

final completeProteinSummaryProvider = Provider<CompleteProteinSummary>((ref) {
  final logs = ref.watch(foodLogProvider);
  final allFoods = ref.watch(allFoodsProvider).value ?? const [];
  final byId = {for (final f in allFoods) f.id: f};
  return HealthCalculators.evaluateCompleteProteinMeals(logs, byId);
});

final bundledTipsProvider = FutureProvider<List<DailyTip>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/tips.json');
  final decoded = jsonDecode(raw) as List<dynamic>;
  return decoded
      .whereType<Map<dynamic, dynamic>>()
      .map(DailyTip.fromMap)
      .toList();
});

final dailyTipProvider = Provider<DailyTip?>((ref) {
  final tips = ref.watch(bundledTipsProvider).value ?? const [];
  final profile = ref.watch(userProfileProvider);
  final todayKey = ref.watch(currentDateKeyProvider);
  final parsedDate = DateTime.tryParse(todayKey) ?? DateTime.now();
  return HealthCalculators.selectDailyTip(
    tips: tips,
    profile: profile,
    today: parsedDate,
  );
});

final recentFoodsProvider = Provider<List<FoodItem>>((ref) {
  final allFoods = ref.watch(allFoodsProvider).value ?? const [];
  if (allFoods.isEmpty) return const [];
  final byId = {for (final f in allFoods) f.id: f};
  final logs = FitStorage.loadAllFoodLogs();
  final seen = <String>{};
  final result = <FoodItem>[];
  for (final log in logs) {
    if (seen.add(log.foodId)) {
      final item = byId[log.foodId];
      if (item != null) result.add(item);
      if (result.length >= 6) break;
    }
  }
  return result;
});

final frequentFoodsProvider = Provider<List<FoodItem>>((ref) {
  final allFoods = ref.watch(allFoodsProvider).value ?? const [];
  if (allFoods.isEmpty) return const [];
  final byId = {for (final f in allFoods) f.id: f};
  final counts = <String, int>{};
  for (final log in FitStorage.loadAllFoodLogs()) {
    counts[log.foodId] = (counts[log.foodId] ?? 0) + 1;
  }
  final sortedIds = counts.keys.toList()
    ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  return sortedIds.map((id) => byId[id]).whereType<FoodItem>().take(6).toList();
});

/// The exercises that ship with the app (read once).
final shippedExercisesProvider = FutureProvider<List<Exercise>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/exercises.json');
  final decoded = jsonDecode(raw) as List<dynamic>;
  return decoded
      .whereType<Map<dynamic, dynamic>>()
      .map(Exercise.fromMap)
      .toList();
});

/// Every exercise the person can use: the shipped library plus the ones they
/// created (listed first, so a new exercise is easy to find).
final bundledExercisesProvider = FutureProvider<List<Exercise>>((ref) async {
  final shipped = await ref.watch(shippedExercisesProvider.future);
  final custom = ref.watch(customExercisesProvider);
  return [...custom, ...shipped];
});
