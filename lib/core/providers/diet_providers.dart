import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/diet_models.dart';
import '../models/fitness_models.dart';
import '../storage/fit_storage.dart';
import '../utils/diet_planner.dart';
import 'catalog_providers.dart';
import 'fit_providers.dart';

/// Foods that can be used in a diet: the planning metadata joined to the food
/// data. Foods missing from either side are skipped.
final dietCatalogProvider = FutureProvider<List<DietFood>>((ref) async {
  final foods = await ref.watch(bundledFoodsProvider.future);
  final raw = await rootBundle.loadString('assets/data/diet_catalog.json');
  final byId = {for (final f in foods) f.id: f};
  return [
    for (final m in (jsonDecode(raw) as List).whereType<Map>())
      if (byId[m['id']] != null)
        DietFood(food: byId[m['id']]!, entry: DietCatalogEntry.fromMap(m)),
  ];
});

final dietFoodsByIdProvider = Provider<Map<String, DietFood>>((ref) {
  final list = ref.watch(dietCatalogProvider).value ?? const <DietFood>[];
  return {for (final f in list) f.id: f};
});

/// Today's calorie and nutrient targets, the same ones used everywhere else.
final dietTargetsProvider = Provider<DietTargets>((ref) {
  return DietTargets.fromPlan(ref.watch(nutritionPlanProvider));
});

class DietPlanNotifier extends Notifier<DietPlan?> {
  @override
  DietPlan? build() => FitStorage.loadDietPlan();

  bool get _preferKerala =>
      ref.read(userProfileProvider).cuisinePreference ==
      CuisinePreference.kerala;

  Future<void> _save(DietPlan plan) async {
    state = plan;
    await FitStorage.saveDietPlan(plan);
  }

  /// Builds a fresh plan from [prefs] against today's targets.
  Future<DietPlan> create(DietPreferences prefs, {int variant = 0}) async {
    final catalog = await ref.read(dietCatalogProvider.future);
    final plan = DietPlanner.build(
      targets: ref.read(dietTargetsProvider),
      prefs: prefs,
      catalog: catalog,
      variant: variant,
      preferKerala: _preferKerala,
    );
    await _save(plan);
    return plan;
  }

  /// Same choices, different foods.
  Future<void> rebuild() async {
    final current = state;
    if (current == null) return;
    await create(current.preferences, variant: current.variant + 1);
  }

  /// Rescales portions to today's targets (for example after a new weigh-in).
  Future<void> rebalance() async {
    final current = state;
    if (current == null) return;
    final byId = ref.read(dietFoodsByIdProvider);
    await _save(DietPlanner.tune(current, ref.read(dietTargetsProvider), byId));
  }

  Future<void> setServings(
    DietSlot slot,
    String foodId,
    double servings,
  ) async {
    final current = state;
    if (current == null) return;
    await _save(DietPlanner.withServings(current, slot, foodId, servings));
  }

  Future<void> remove(DietSlot slot, String foodId) async {
    final current = state;
    if (current == null) return;
    await _save(DietPlanner.withoutItem(current, slot, foodId));
  }

  Future<void> add(DietSlot slot, String foodId, double servings) async {
    final current = state;
    if (current == null) return;
    await _save(
      DietPlanner.withItem(
        current,
        slot,
        PlannedFood(foodId: foodId, servings: servings),
      ),
    );
  }

  Future<void> swap(DietSlot slot, String oldId, DietFood replacement) async {
    final current = state;
    if (current == null) return;
    await _save(
      DietPlanner.swap(
        current,
        slot,
        oldId,
        replacement,
        ref.read(dietFoodsByIdProvider),
      ),
    );
  }

  Future<void> shuffle(DietSlot slot) async {
    final current = state;
    if (current == null) return;
    final catalog = await ref.read(dietCatalogProvider.future);
    await _save(
      DietPlanner.shuffleMeal(
        plan: current,
        slot: slot,
        targets: ref.read(dietTargetsProvider),
        catalog: catalog,
        preferKerala: _preferKerala,
      ),
    );
  }

  Future<void> clear() async {
    state = null;
    await FitStorage.clearDietPlan();
  }

  /// Adds every food in the meal to today's Daily log. Returns how many.
  Future<int> logMeal(DietSlot slot) async {
    final current = state;
    if (current == null) return 0;
    final byId = ref.read(dietFoodsByIdProvider);
    var count = 0;
    for (final item in current.meals.firstWhere((m) => m.slot == slot).items) {
      final f = byId[item.foodId];
      if (f == null) continue;
      await ref
          .read(foodLogProvider.notifier)
          .logFood(
            food: f.food,
            mealSlot: slot.logSlot,
            servings: item.servings,
          );
      count++;
    }
    return count;
  }

  Future<int> logAll() async {
    final current = state;
    if (current == null) return 0;
    var count = 0;
    for (final m in current.meals) {
      count += await logMeal(m.slot);
    }
    return count;
  }
}

final dietPlanProvider = NotifierProvider<DietPlanNotifier, DietPlan?>(
  DietPlanNotifier.new,
);

/// Totals for the saved plan, or null if there is none.
final dietTotalsProvider = Provider<PlanTotals?>((ref) {
  final plan = ref.watch(dietPlanProvider);
  if (plan == null) return null;
  return DietPlanner.planTotals(plan, ref.watch(dietFoodsByIdProvider));
});
