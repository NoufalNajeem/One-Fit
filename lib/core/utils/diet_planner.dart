import 'dart:math' as math;

import '../models/diet_models.dart';
import '../models/fitness_models.dart';
import 'health_calculators.dart';
import 'recomp_calculator.dart';

enum DietNutrient {
  protein('Protein'),
  carbs('Carbs'),
  fat('Fat'),
  fiber('Fibre');

  const DietNutrient(this.label);
  final String label;
}

class PlanTotals {
  const PlanTotals({
    this.kcal = 0,
    this.protein = 0,
    this.carbs = 0,
    this.fat = 0,
    this.fiber = 0,
  });

  final double kcal;
  final double protein;
  final double carbs;
  final double fat;
  final double fiber;

  PlanTotals operator +(PlanTotals o) => PlanTotals(
    kcal: kcal + o.kcal,
    protein: protein + o.protein,
    carbs: carbs + o.carbs,
    fat: fat + o.fat,
    fiber: fiber + o.fiber,
  );

  double of(DietNutrient n) => switch (n) {
    DietNutrient.protein => protein,
    DietNutrient.carbs => carbs,
    DietNutrient.fat => fat,
    DietNutrient.fiber => fiber,
  };
}

/// Daily targets a diet is planned against.
class DietTargets {
  const DietTargets({
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.fiber,
  });

  final double kcal;
  final double protein;
  final double carbs;
  final double fat;
  final double fiber;

  factory DietTargets.fromPlan(NutritionPlan plan) => DietTargets(
    kcal: plan.targetCalories,
    protein: plan.proteinGrams,
    carbs: plan.carbsGrams,
    fat: plan.fatGrams,
    fiber: DietPlanner.fiberTarget(plan.targetCalories),
  );

  double of(DietNutrient n) => switch (n) {
    DietNutrient.protein => protein,
    DietNutrient.carbs => carbs,
    DietNutrient.fat => fat,
    DietNutrient.fiber => fiber,
  };
}

class PaceAdvice {
  const PaceAdvice({
    required this.goal,
    required this.pace,
    required this.reason,
  });

  final GoalType goal;
  final GoalPace pace;
  final String reason;
}

class HealthGate {
  const HealthGate({
    required this.level,
    this.title = '',
    this.notes = const [],
  });

  final GateLevel level;
  final String title;
  final List<String> notes;

  bool get blocked => level == GateLevel.blocked;
}

class BalanceItem {
  const BalanceItem({required this.label, required this.ok, this.hint = ''});

  final String label;
  final bool ok;
  final String hint;
}

/// Builds and adjusts a one-day diet from the user's targets, eating pattern
/// and the food catalogue. Pure Dart so every rule can be unit-tested.
///
/// Evidence used (ICMR-NIN Dietary Guidelines for Indians 2024, WHO):
/// weight change of 0.25 to 0.5 kg a week (about 250 to 500 kcal a day),
/// protein from the goal-based g/kg targets spread across meals, fat 20 to 30%
/// of energy, carbohydrate for the rest, fibre of at least 14 g per 1,000 kcal
/// and never under 25 g, vegetables and fruit at most meals, and a protein food
/// at every main meal. Total daily intake matters far more than meal count, so
/// 3 to 6 meals are all allowed.
abstract final class DietPlanner {
  static const double fiberPerThousandKcal = 14;
  static const double minFiber = 25;

  static double fiberTarget(double kcal) =>
      math.max(minFiber, kcal / 1000 * fiberPerThousandKcal);

  // ---------------------------------------------------------------- slots

  static List<DietSlot> slotsFor(int meals) => switch (meals.clamp(3, 6)) {
    3 => const [DietSlot.breakfast, DietSlot.lunch, DietSlot.dinner],
    4 => const [
      DietSlot.breakfast,
      DietSlot.lunch,
      DietSlot.evening,
      DietSlot.dinner,
    ],
    5 => const [
      DietSlot.breakfast,
      DietSlot.midMorning,
      DietSlot.lunch,
      DietSlot.evening,
      DietSlot.dinner,
    ],
    _ => const [
      DietSlot.breakfast,
      DietSlot.midMorning,
      DietSlot.lunch,
      DietSlot.evening,
      DietSlot.dinner,
      DietSlot.bedtime,
    ],
  };

  /// Share of the day's calories each slot should carry (sums to 1).
  static List<double> kcalShares(int meals) => switch (meals.clamp(3, 6)) {
    3 => const [0.28, 0.38, 0.34],
    4 => const [0.25, 0.35, 0.10, 0.30],
    5 => const [0.22, 0.08, 0.32, 0.10, 0.28],
    _ => const [0.20, 0.07, 0.28, 0.09, 0.26, 0.10],
  };

  /// Protein is weighted toward main meals (about 20 to 40 g each).
  static List<double> proteinShares(int meals) => switch (meals.clamp(3, 6)) {
    3 => const [0.27, 0.38, 0.35],
    4 => const [0.25, 0.33, 0.12, 0.30],
    5 => const [0.22, 0.08, 0.30, 0.12, 0.28],
    _ => const [0.20, 0.07, 0.26, 0.12, 0.25, 0.10],
  };

  // ----------------------------------------------------------- goal advice

  /// A sensible goal and pace for the person's body, always 0.25 or 0.5 kg a
  /// week (the safe range) and never an aggressive cut.
  static PaceAdvice adviceFor(UserProfile p) {
    final bmi = RecompCalculator.bmi(p.weightKg, p.heightCm);
    if (p.age < 18) {
      return const PaceAdvice(
        goal: GoalType.maintain,
        pace: GoalPace.mild,
        reason: 'Under 18, the plan keeps your weight steady while you grow.',
      );
    }
    if (bmi < 18.5) {
      return const PaceAdvice(
        goal: GoalType.weightGain,
        pace: GoalPace.moderate,
        reason: 'Your BMI is below 18.5, so gaining about 0.5 kg a week is advised.',
      );
    }
    if (bmi < 23) {
      return const PaceAdvice(
        goal: GoalType.maintain,
        pace: GoalPace.mild,
        reason: 'Your weight is in a healthy range. Maintain it, or choose a slow gain (0.25 kg a week) to build muscle.',
      );
    }
    if (bmi < 25) {
      return const PaceAdvice(
        goal: GoalType.lose,
        pace: GoalPace.mild,
        reason: 'You are slightly above the healthy range for South Asians. A slow loss of 0.25 kg a week is enough.',
      );
    }
    return PaceAdvice(
      goal: GoalType.lose,
      pace: bmi >= 27.5 ? GoalPace.moderate : GoalPace.mild,
      reason: bmi >= 27.5
          ? 'Losing about 0.5 kg a week is a safe, steady pace for your BMI.'
          : 'A loss of 0.25 to 0.5 kg a week is safe. Start with 0.25 kg and step up if it feels easy.',
    );
  }

  /// Only the two safe paces are offered by the diet builder.
  static const List<GoalPace> safePaces = [GoalPace.mild, GoalPace.moderate];

  static String paceLabel(GoalPace pace, {GoalType? goal}) => switch (pace) {
    GoalPace.mild => '0.25 kg a week',
    GoalPace.moderate => '0.5 kg a week',
    GoalPace.steady =>
      goal == GoalType.weightGain ? '0.75 kg a week' : '0.5 kg a week (capped)',
  };

  // ------------------------------------------------------------ safety gate

  static HealthGate gate(Set<HealthFlag> flags, {required int age}) {
    if (flags.contains(HealthFlag.kidney) ||
        flags.contains(HealthFlag.eatingDisorder)) {
      return const HealthGate(
        level: GateLevel.blocked,
        title: 'Please speak to a doctor or dietitian first',
        notes: [
          'A diet plan from an app is not safe for kidney disease or for anyone with an eating disorder now or in the past.',
          'A registered dietitian can build a plan that fits your health. You can still log food and track your day in Fit One.',
        ],
      );
    }
    if (flags.contains(HealthFlag.pregnantOrNursing)) {
      return const HealthGate(
        level: GateLevel.restricted,
        title: 'Maintenance only while pregnant or breastfeeding',
        notes: [
          'Weight-loss plans are not suitable now, so this plan keeps your calories at maintenance.',
          'Needs change a lot during pregnancy and feeding. Please follow your doctor or dietitian\'s advice first.',
        ],
      );
    }
    if (age < 18) {
      return const HealthGate(
        level: GateLevel.restricted,
        title: 'Maintenance only under 18',
        notes: [
          'Your body is still growing, so the plan keeps calories at maintenance. Ask a parent and your doctor before changing your diet.',
        ],
      );
    }
    final notes = <String>[
      if (flags.contains(HealthFlag.diabetes)) 'Diabetes: favour whole grains, pulses and vegetables, keep rice and sweet portions modest and spread carbs across the day. Ask your doctor about meal timing, especially if you take medicine or insulin.',
      if (flags.contains(HealthFlag.bloodPressure)) 'High blood pressure: keep salt under 5 g a day, go easy on pickles, papad and salted fish, and ask your doctor before changing medicine.',
      if (flags.contains(HealthFlag.heart)) 'Heart or cholesterol: limit fried food and coconut oil, choose fish, pulses, nuts and vegetables, and follow your doctor\'s advice.',
      if (flags.contains(HealthFlag.thyroid)) 'Thyroid: weight can change slowly with a thyroid condition. Keep your medicine and check-ups as your doctor advises.',
      if (age >= 60) 'Over 60: protein and fluids matter more with age. Check the plan with your doctor if you have any condition.',
    ];
    if (notes.isNotEmpty) {
      return HealthGate(
        level: GateLevel.caution,
        title: 'Check this plan with your doctor',
        notes: notes,
      );
    }
    return const HealthGate(level: GateLevel.ok);
  }

  // -------------------------------------------------------------- filtering

  static bool allowed(DietFood f, DietPreferences prefs) {
    if (!prefs.pattern.allows(f.entry.pattern)) return false;
    for (final a in prefs.avoid) {
      if (f.entry.allergens.contains(a.tag)) return false;
    }
    return true;
  }

  /// Foods a person may pick by hand in a role (includes "occasional" foods).
  static List<DietFood> options({
    required List<DietFood> catalog,
    required DietPreferences prefs,
    Set<DietRole>? roles,
    String? mealType,
    bool includeLimited = true,
  }) {
    return catalog
        .where(
          (f) =>
              allowed(f, prefs) &&
              f.role != DietRole.drink &&
              (roles == null || roles.contains(f.role)) &&
              (includeLimited || !f.entry.limit) &&
              (mealType == null || f.entry.meals.contains(mealType)),
        )
        .toList();
  }

  // ----------------------------------------------------------------- totals

  static PlanTotals foodTotals(FoodItem f, double servings) => PlanTotals(
    kcal: f.calories * servings,
    protein: f.proteinG * servings,
    carbs: f.carbsG * servings,
    fat: f.fatG * servings,
    fiber: f.fiberG * servings,
  );

  static PlanTotals mealTotals(PlannedMeal meal, Map<String, DietFood> byId) {
    var t = const PlanTotals();
    for (final i in meal.items) {
      final f = byId[i.foodId];
      if (f != null) t = t + foodTotals(f.food, i.servings);
    }
    return t;
  }

  static PlanTotals planTotals(DietPlan plan, Map<String, DietFood> byId) {
    var t = const PlanTotals();
    for (final m in plan.meals) {
      t = t + mealTotals(m, byId);
    }
    return t;
  }

  /// 1 for ordinary protein needs, up to 9 when protein is a quarter of the
  /// day's calories, so dense foods (yogurt, tofu, soya, paneer, egg) win.
  static double proteinWeightFor(DietTargets t) {
    if (t.kcal <= 0) return 1;
    final share = t.protein * 4 / t.kcal;
    return 1 + 8 * ((share - 0.15) / 0.10).clamp(0.0, 1.0);
  }

  // ---------------------------------------------------------------- portions

  /// Largest sensible amount of one food in a meal, in grams (or ml).
  static double _maxGrams(DietRole role) => switch (role) {
    DietRole.carb => 330, // about two cups of cooked rice
    DietRole.protein => 300,
    DietRole.veg => 250,
    DietRole.fruit => 300,
    DietRole.dairy => 400,
    DietRole.fat => 40,
    _ => 120,
  };

  /// The most servings of [f] one meal should hold: the catalogue limit,
  /// trimmed so the weight stays realistic. Always at least half a serving.
  static double maxServings(DietFood f, {double stretch = 1}) {
    final byLimit = f.entry.max * stretch;
    final grams = f.food.servingGrams;
    if (grams <= 0) return byLimit;
    final byWeight = (_maxGrams(f.role) * stretch / grams * 2).floor() / 2;
    return math.max(0.5, math.min(byLimit, byWeight));
  }

  // ------------------------------------------------------------------ build

  static double _half(double v) => (v * 2).round() / 2;

  /// Builds a full day. [variant] rotates which foods are chosen, so a new
  /// number gives a different but equally balanced day.
  static DietPlan build({
    required DietTargets targets,
    required DietPreferences prefs,
    required List<DietFood> catalog,
    int variant = 0,
    bool preferKerala = true,
    DateTime? now,
  }) {
    final ctx = _Ctx(
      catalog,
      prefs,
      variant,
      preferKerala,
      proteinWeight: proteinWeightFor(targets),
    );
    final slots = slotsFor(prefs.mealsPerDay);
    final kShares = kcalShares(prefs.mealsPerDay);
    final pShares = proteinShares(prefs.mealsPerDay);

    final meals = <PlannedMeal>[];
    for (var i = 0; i < slots.length; i++) {
      meals.add(
        _buildMeal(
          slot: slots[i],
          slotIndex: i,
          kcal: targets.kcal * kShares[i],
          protein: targets.protein * pShares[i],
          ctx: ctx,
        ),
      );
    }
    final byId = {for (final f in catalog) f.id: f};
    final tuned = tune(
      DietPlan(
        preferences: prefs,
        meals: meals,
        createdAt: now ?? DateTime.now(),
        variant: variant,
      ),
      targets,
      byId,
    );
    return tuned;
  }

  static PlannedMeal _buildMeal({
    required DietSlot slot,
    required int slotIndex,
    required double kcal,
    required double protein,
    required _Ctx ctx,
  }) {
    final items = <PlannedFood>[];
    var fixedKcal = 0.0;
    var fixedProtein = 0.0;

    void addFixed(DietFood? f, [double servings = 1]) {
      if (f == null) return;
      final s = math.min(servings, maxServings(f));
      items.add(PlannedFood(foodId: f.id, servings: s));
      ctx.used.add(f.id);
      fixedKcal += f.food.calories * s;
      fixedProtein += f.food.proteinG * s;
    }

    // Side items only come from foods that suit this meal.
    DietFood? pick(List<DietRole> roles, int salt) =>
        ctx.pick(roles, slot, salt + slotIndex * 5, strict: true);

    // Main protein and carb may relax the meal rule if nothing else fits.
    DietFood? pickMain(List<DietRole> roles, int salt) =>
        ctx.pick(roles, slot, salt + slotIndex * 5);

    final hasMainProtein = !slot.isSnack;

    switch (slot) {
      case DietSlot.breakfast:
        addFixed(pick([DietRole.fruit], 1));
      case DietSlot.midMorning:
        addFixed(pick([DietRole.fruit], 2));
      case DietSlot.lunch:
        addFixed(pick([DietRole.veg], 3));
        addFixed(pick([DietRole.veg], 4));
        addFixed(pick([DietRole.dairy], 5));
      case DietSlot.dinner:
        addFixed(pick([DietRole.veg], 6));
        addFixed(pick([DietRole.veg], 7));
      case DietSlot.evening:
        // Nuts if allowed, otherwise a fruit.
        addFixed(pick([DietRole.fat, DietRole.fruit], 8));
      case DietSlot.bedtime:
        addFixed(pick([DietRole.dairy, DietRole.fruit], 9));
    }

    // Protein: the main protein food (or a protein-rich snack).
    final proteinRoles = hasMainProtein
        ? (slot == DietSlot.breakfast
              ? [DietRole.protein, DietRole.dairy]
              : [DietRole.protein])
        : [DietRole.dairy, DietRole.snack, DietRole.protein];
    final canTopUpProtein = slot != DietSlot.bedtime;
    DietFood? protFood;
    if (canTopUpProtein) {
      protFood = pickMain(proteinRoles, 10);
      if (protFood != null) {
        final need = math.max(0, protein - fixedProtein);
        var s = _half(need / math.max(protFood.food.proteinG, 1));
        // Never let one food take more than 60% of the meal's calories.
        final maxByKcal = _half(
          0.6 * kcal / math.max(protFood.food.calories, 1),
        );
        s = math.min(s, math.max(0.5, maxByKcal));
        s = s.clamp(0.5, maxServings(protFood)).toDouble();
        items.insert(0, PlannedFood(foodId: protFood.id, servings: s));
        ctx.used.add(protFood.id);
        fixedKcal += protFood.food.calories * s;
        fixedProtein += protFood.food.proteinG * s;
      }
    }

    // Carbohydrate food fills the remaining calories in main meals.
    final needsCarb =
        slot == DietSlot.breakfast ||
        slot == DietSlot.lunch ||
        slot == DietSlot.dinner;
    if (needsCarb) {
      final carb = pickMain([DietRole.carb], 11);
      if (carb != null) {
        final remaining = kcal - fixedKcal;
        final s = remaining <= 0
            ? 0.5
            : _half(remaining / math.max(carb.food.calories, 1))
                  .clamp(0.5, maxServings(carb))
                  .toDouble();
        items.insert(0, PlannedFood(foodId: carb.id, servings: s));
        ctx.used.add(carb.id);
      }
    } else if (protFood == null && items.isEmpty) {
      // Snack with nothing found: leave empty rather than invent food.
    }
    return PlannedMeal(slot: slot, items: items);
  }

  // ------------------------------------------------------------------- tune

  /// Nudges portion sizes (in half servings) until the day lands within about
  /// 5% of the calorie target and at least 92% of the protein target.
  static DietPlan tune(
    DietPlan plan,
    DietTargets targets,
    Map<String, DietFood> byId,
  ) {
    var meals = [
      for (final m in plan.meals) m.copyWith(items: [...m.items]),
    ];

    PlanTotals total() => planTotals(plan.copyWith(meals: meals), byId);

    ({int m, int i})? find(
      bool Function(DietFood f, PlannedFood item) test, {
      required bool Function(PlannedFood item, DietFood f) can,
      bool largestKcal = true,
    }) {
      ({int m, int i})? best;
      var bestScore = -1.0;
      for (var m = 0; m < meals.length; m++) {
        for (var i = 0; i < meals[m].items.length; i++) {
          final item = meals[m].items[i];
          final f = byId[item.foodId];
          if (f == null || !test(f, item) || !can(item, f)) continue;
          final score = f.food.calories * item.servings;
          if (score > bestScore) {
            bestScore = score;
            best = (m: m, i: i);
          }
        }
      }
      return best;
    }

    void bump(({int m, int i}) at, double delta) {
      final item = meals[at.m].items[at.i];
      final items = [...meals[at.m].items];
      items[at.i] = item.copyWith(servings: item.servings + delta);
      meals[at.m] = meals[at.m].copyWith(items: items);
    }

    final slack = targets.kcal > 2600
        ? 1.4
        : 1.0; // bigger plates for big targets
    for (var iter = 0; iter < 60; iter++) {
      final t = total();
      if (t.kcal > targets.kcal * 1.05) {
        final at = find(
          (f, _) => f.role == DietRole.carb || f.role == DietRole.fat,
          can: (item, _) => item.servings > 0.5,
        );
        if (at != null) {
          bump(at, -0.5);
          continue;
        }
        // Next trim fruit, dairy and snacks, and only then protein foods:
        // protein is kept near its target unless calories are well over.
        final extras = find(
          (f, _) =>
              f.role == DietRole.fruit ||
              f.role == DietRole.dairy ||
              f.role == DietRole.snack,
          can: (item, _) => item.servings > 0.5,
        );
        if (extras != null) {
          bump(extras, -0.5);
          continue;
        }
        final prot = find(
          (f, _) => f.role == DietRole.protein,
          can: (item, f) =>
              item.servings > 0.5 &&
              (t.kcal > targets.kcal * 1.08 ||
                  t.protein - f.food.proteinG * 0.5 >= targets.protein * 0.95),
        );
        if (prot != null) {
          bump(prot, -0.5);
          continue;
        }
        // Last resorts before overshooting a calorie target: smaller
        // vegetable portions, then drop the least useful snack item.
        final veg = find(
          (f, _) => f.role == DietRole.veg,
          can: (item, _) => item.servings > 0.5,
        );
        if (veg != null) {
          bump(veg, -0.5);
          continue;
        }
        if (t.kcal > targets.kcal * 1.08) {
          var dropMeal = -1;
          var dropIndex = -1;
          var dropProtein = double.infinity;
          for (var m = 0; m < meals.length; m++) {
            if (!meals[m].slot.isSnack || meals[m].items.length < 2) continue;
            for (var i = 0; i < meals[m].items.length; i++) {
              final f = byId[meals[m].items[i].foodId];
              if (f == null) continue;
              final p = f.food.proteinG * meals[m].items[i].servings;
              if (p < dropProtein) {
                dropProtein = p;
                dropMeal = m;
                dropIndex = i;
              }
            }
          }
          if (dropMeal >= 0) {
            final items = [...meals[dropMeal].items]..removeAt(dropIndex);
            meals[dropMeal] = meals[dropMeal].copyWith(items: items);
            continue;
          }
        }
        break;
      }
      if (t.protein > targets.protein * 1.25) {
        final at = find(
          (f, _) => f.role == DietRole.protein,
          can: (item, f) =>
              item.servings > 0.5 &&
              t.protein - f.food.proteinG * 0.5 >= targets.protein,
        );
        if (at != null) {
          bump(at, -0.5);
          continue;
        }
      }
      if (t.protein < targets.protein * 0.92) {
        final at = find(
          (f, _) => f.role == DietRole.protein || f.role == DietRole.dairy,
          can: (item, f) =>
              item.servings + 0.5 <= maxServings(f, stretch: slack) &&
              // No point raising protein if it pushes calories over: the two
              // steps would only undo each other.
              t.kcal + f.food.calories * 0.5 <= targets.kcal * 1.05,
        );
        if (at != null) {
          bump(at, 0.5);
          continue;
        }
        // Calories are at their limit: trade half a serving of starch or fat
        // for half a serving of protein, so protein rises and calories hold.
        final giveUp = find(
          (f, _) => f.role == DietRole.carb || f.role == DietRole.fat,
          can: (item, _) => item.servings > 0.5,
        );
        final takeOn = find(
          (f, _) => f.role == DietRole.protein || f.role == DietRole.dairy,
          can: (item, f) =>
              item.servings + 0.5 <= maxServings(f, stretch: slack) &&
              f.food.proteinG * 0.5 >= 3,
        );
        if (giveUp != null && takeOn != null) {
          bump(giveUp, -0.5);
          bump(takeOn, 0.5);
          continue;
        }
        // Every protein food is at its cap: add a second one to a main meal.
        // Only half a serving, and only if the day stays near its calories.
        final extra = _extraProtein(meals, byId, plan.preferences);
        if (extra != null &&
            t.kcal + extra.food.food.calories * 0.5 <= targets.kcal * 1.03) {
          meals[extra.meal] = meals[extra.meal].copyWith(
            items: [
              ...meals[extra.meal].items,
              PlannedFood(foodId: extra.food.id, servings: 0.5),
            ],
          );
          continue;
        }
      }
      if (t.kcal < targets.kcal * 0.95) {
        final at = find(
          (f, _) => f.role == DietRole.carb,
          can: (item, f) =>
              item.servings + 0.5 <= maxServings(f, stretch: slack),
        );
        if (at != null) {
          bump(at, 0.5);
          continue;
        }
        final snack = find(
          (f, _) =>
              f.role == DietRole.fruit ||
              f.role == DietRole.dairy ||
              f.role == DietRole.snack ||
              f.role == DietRole.fat,
          can: (item, f) => item.servings + 0.5 <= maxServings(f),
        );
        if (snack != null) {
          bump(snack, 0.5);
          continue;
        }
        // Every portion is at its cap: add a second carb food to a main meal.
        final extra = _extraCarb(meals, byId, plan.preferences);
        if (extra != null) {
          meals[extra.meal] = meals[extra.meal].copyWith(
            items: [
              ...meals[extra.meal].items,
              PlannedFood(foodId: extra.food.id, servings: 1),
            ],
          );
          continue;
        }
      }
      break;
    }
    return plan.copyWith(meals: meals);
  }

  /// A protein food not yet in the day, for the main meal that has the least.
  static ({int meal, DietFood food})? _extraProtein(
    List<PlannedMeal> meals,
    Map<String, DietFood> byId,
    DietPreferences prefs,
  ) {
    final usedIds = {for (final m in meals) ...m.items.map((i) => i.foodId)};
    int? lowest;
    var lowestProtein = double.infinity;
    for (var i = 0; i < meals.length; i++) {
      if (meals[i].slot.isSnack) continue;
      final p = mealTotals(meals[i], byId).protein;
      if (p < lowestProtein) {
        lowestProtein = p;
        lowest = i;
      }
    }
    if (lowest == null) return null;
    final slot = meals[lowest].slot;
    final options =
        byId.values
            .where(
              (f) =>
                  f.role == DietRole.protein &&
                  !f.entry.limit &&
                  allowed(f, prefs) &&
                  f.entry.meals.contains(slot.mealType) &&
                  !usedIds.contains(f.id),
            )
            .toList()
          ..sort((a, b) {
            if (a.entry.common != b.entry.common) {
              return a.entry.common ? -1 : 1;
            }
            return (b.food.proteinG / math.max(b.food.calories, 20)).compareTo(
              a.food.proteinG / math.max(a.food.calories, 20),
            );
          });
    if (options.isEmpty) return null;
    return (meal: lowest, food: options.first);
  }

  /// A fibre-rich carb food not yet in the day, for the lightest main meal.
  static ({int meal, DietFood food})? _extraCarb(
    List<PlannedMeal> meals,
    Map<String, DietFood> byId,
    DietPreferences prefs,
  ) {
    final usedIds = {for (final m in meals) ...m.items.map((i) => i.foodId)};
    int? lightest;
    var lightestKcal = double.infinity;
    for (var i = 0; i < meals.length; i++) {
      if (meals[i].slot.isSnack) continue;
      final kcal = mealTotals(meals[i], byId).kcal;
      if (kcal < lightestKcal) {
        lightestKcal = kcal;
        lightest = i;
      }
    }
    if (lightest == null) return null;
    final slot = meals[lightest].slot;
    final options =
        byId.values
            .where(
              (f) =>
                  f.role == DietRole.carb &&
                  !f.entry.limit &&
                  allowed(f, prefs) &&
                  f.entry.meals.contains(slot.mealType) &&
                  !usedIds.contains(f.id),
            )
            .toList()
          ..sort(
            (a, b) => (b.food.fiberG / math.max(b.food.calories, 20)).compareTo(
              a.food.fiberG / math.max(a.food.calories, 20),
            ),
          );
    if (options.isEmpty) return null;
    return (meal: lightest, food: options.first);
  }

  // -------------------------------------------------------------- edits

  static DietPlan withServings(
    DietPlan plan,
    DietSlot slot,
    String foodId,
    double servings,
  ) {
    final meals = [
      for (final m in plan.meals)
        if (m.slot != slot)
          m
        else
          m.copyWith(
            items: [
              for (final i in m.items)
                if (i.foodId == foodId) i.copyWith(servings: servings) else i,
            ],
          ),
    ];
    return plan.copyWith(meals: meals);
  }

  static DietPlan withoutItem(DietPlan plan, DietSlot slot, String foodId) {
    final meals = [
      for (final m in plan.meals)
        if (m.slot != slot)
          m
        else
          m.copyWith(
            items: [
              for (final i in m.items)
                if (i.foodId != foodId) i,
            ],
          ),
    ];
    return plan.copyWith(meals: meals);
  }

  static DietPlan withItem(DietPlan plan, DietSlot slot, PlannedFood item) {
    final meals = [
      for (final m in plan.meals)
        if (m.slot != slot)
          m
        else if (m.items.any((i) => i.foodId == item.foodId))
          m.copyWith(
            items: [
              for (final i in m.items)
                if (i.foodId == item.foodId)
                  i.copyWith(servings: i.servings + item.servings)
                else
                  i,
            ],
          )
        else
          m.copyWith(items: [...m.items, item]),
    ];
    return plan.copyWith(meals: meals);
  }

  /// Replaces [oldId] with [replacement], keeping roughly the same calories.
  static DietPlan swap(
    DietPlan plan,
    DietSlot slot,
    String oldId,
    DietFood replacement,
    Map<String, DietFood> byId,
  ) {
    final old = byId[oldId];
    final oldItem = plan.meals
        .firstWhere((m) => m.slot == slot)
        .items
        .firstWhere((i) => i.foodId == oldId);
    final kcal = old == null ? 150.0 : old.food.calories * oldItem.servings;
    final s = _half(kcal / math.max(replacement.food.calories, 1))
        .clamp(0.5, maxServings(replacement))
        .toDouble();
    final meals = [
      for (final m in plan.meals)
        if (m.slot != slot)
          m
        else
          m.copyWith(
            items: [
              for (final i in m.items)
                if (i.foodId == oldId)
                  PlannedFood(foodId: replacement.id, servings: s)
                else
                  i,
            ],
          ),
    ];
    return plan.copyWith(meals: meals);
  }

  /// Rebuilds one meal with different foods, then re-balances the day.
  static DietPlan shuffleMeal({
    required DietPlan plan,
    required DietSlot slot,
    required DietTargets targets,
    required List<DietFood> catalog,
    bool preferKerala = true,
  }) {
    final prefs = plan.preferences;
    final slots = slotsFor(prefs.mealsPerDay);
    final index = slots.indexOf(slot);
    if (index < 0) return plan;
    final variant = plan.variant + 1;
    final ctx = _Ctx(
      catalog,
      prefs,
      variant,
      preferKerala,
      proteinWeight: proteinWeightFor(targets),
    );
    // Foods in the other meals count as already used today.
    final current = plan.meals.firstWhere((m) => m.slot == slot);
    for (final m in plan.meals) {
      if (m.slot != slot) ctx.used.addAll(m.items.map((i) => i.foodId));
    }
    ctx.avoidIds.addAll(current.items.map((i) => i.foodId));
    final rebuilt = _buildMeal(
      slot: slot,
      slotIndex: index,
      kcal: targets.kcal * kcalShares(prefs.mealsPerDay)[index],
      protein: targets.protein * proteinShares(prefs.mealsPerDay)[index],
      ctx: ctx,
    );
    final byId = {for (final f in catalog) f.id: f};
    final next = plan.copyWith(
      variant: variant,
      meals: [
        for (final m in plan.meals)
          if (m.slot == slot) rebuilt else m,
      ],
    );
    return tune(next, targets, byId);
  }

  // ---------------------------------------------------------- suggestions

  /// Foods that would close a shortfall in [nutrient], simplest first.
  static List<DietFood> suggest({
    required DietNutrient nutrient,
    required List<DietFood> catalog,
    required DietPreferences prefs,
    String? mealType,
    int limit = 4,
  }) {
    final roles = switch (nutrient) {
      DietNutrient.protein => {
        DietRole.protein,
        DietRole.dairy,
        DietRole.snack,
      },
      DietNutrient.carbs => {DietRole.carb, DietRole.fruit},
      DietNutrient.fat => {DietRole.fat},
      DietNutrient.fiber => {
        DietRole.veg,
        DietRole.fruit,
        DietRole.protein,
        DietRole.carb,
      },
    };
    double value(DietFood f) => switch (nutrient) {
      DietNutrient.protein => f.food.proteinG,
      DietNutrient.carbs => f.food.carbsG,
      DietNutrient.fat => f.food.fatG,
      DietNutrient.fiber => f.food.fiberG,
    };
    final min = switch (nutrient) {
      DietNutrient.protein => 8.0,
      DietNutrient.carbs => 15.0,
      DietNutrient.fat => 8.0,
      DietNutrient.fiber => 3.0,
    };
    var c = options(
      catalog: catalog,
      prefs: prefs,
      roles: roles,
      mealType: mealType,
      includeLimited: false,
    ).where((f) => value(f) >= min).toList();
    if (c.isEmpty && mealType != null) {
      c = options(
        catalog: catalog,
        prefs: prefs,
        roles: roles,
        includeLimited: false,
      ).where((f) => value(f) >= min).toList();
    }
    // Rank by how much of the nutrient per calorie, then show distinct foods.
    c.sort((a, b) {
      if (a.entry.common != b.entry.common) return a.entry.common ? -1 : 1;
      return (value(b) / math.max(b.food.calories, 20)).compareTo(
        value(a) / math.max(a.food.calories, 20),
      );
    });
    final picked = <DietFood>[];
    final families = <String>{};
    for (final f in c) {
      final family = f.food.name.toLowerCase().split(RegExp(r'[ ,(]')).first;
      if (families.add(family)) picked.add(f);
      if (picked.length >= limit) break;
    }
    return picked;
  }

  // -------------------------------------------------------------- balance

  static List<BalanceItem> balance({
    required DietPlan plan,
    required Map<String, DietFood> byId,
    required DietTargets targets,
  }) {
    double servings(DietRole role, {DietSlot? slot}) {
      var s = 0.0;
      for (final m in plan.meals) {
        if (slot != null && m.slot != slot) continue;
        for (final i in m.items) {
          if (byId[i.foodId]?.role == role) s += i.servings;
        }
      }
      return s;
    }

    final totals = planTotals(plan, byId);
    final slots = plan.meals.map((m) => m.slot).toSet();
    final avoidsDairy =
        plan.preferences.avoid.contains(DietAvoid.dairy) ||
        plan.preferences.pattern == DietPattern.vegan;

    final mainMeals = plan.meals.where((m) => !m.slot.isSnack).toList();
    final proteinEveryMeal = mainMeals.every(
      (m) => mealTotals(m, byId).protein >= 12,
    );
    final vegLunchDinner = [DietSlot.lunch, DietSlot.dinner]
        .where(slots.contains)
        .every((s) => servings(DietRole.veg, slot: s) >= 1.5);
    final fatShare = totals.kcal <= 0
        ? 0.0
        : totals.fat * 9 / totals.kcal * 100;

    return [
      BalanceItem(
        label: 'Vegetables at lunch and dinner',
        ok: vegLunchDinner,
        hint: 'Add two vegetable dishes to lunch and dinner.',
      ),
      BalanceItem(
        label: 'Fruit',
        ok: servings(DietRole.fruit) >= 1,
        hint: 'Add a fruit at breakfast or as a snack.',
      ),
      BalanceItem(
        label: 'Protein at every main meal',
        ok: proteinEveryMeal,
        hint: 'Add a protein food (egg, fish, chicken, pulses, paneer, tofu) to the meal that is low.',
      ),
      BalanceItem(
        label: avoidsDairy ? 'Calcium source' : 'Milk, curd or a substitute',
        ok: servings(DietRole.dairy) >= 1 || avoidsDairy,
        hint: avoidsDairy
            ? 'Include calcium-rich foods such as ragi, greens, or fortified soy milk.'
            : 'Add milk, curd or buttermilk.',
      ),
      BalanceItem(
        label: 'Fibre',
        ok: totals.fiber >= targets.fiber * 0.9,
        hint: 'Add vegetables, pulses, fruit or whole grains.',
      ),
      BalanceItem(
        label: 'Fat in a healthy range',
        ok: fatShare >= 18 && fatShare <= 35,
        hint: fatShare > 35
            ? 'Fat is high. Choose less fried food and fewer nuts.'
            : 'Fat is low. Add nuts, seeds or a little oil.',
      ),
    ];
  }
}

/// Picks foods for roles, favouring the person's choices and rotating by
/// [variant] so rebuilding gives variety.
class _Ctx {
  _Ctx(
    this.catalog,
    this.prefs,
    this.variant,
    this.preferKerala, {
    this.proteinWeight = 1,
  });

  final List<DietFood> catalog;
  final DietPreferences prefs;
  final int variant;
  final bool preferKerala;

  /// How much protein density counts when ranking protein foods. It rises
  /// with how protein-heavy the day's target is.
  final double proteinWeight;
  final Set<String> used = {};

  /// Foods to skip this time (used when shuffling a meal).
  final Set<String> avoidIds = {};

  /// Everyday foods first, then Kerala foods (if preferred), then the food
  /// that is richest in what the role is for (protein or fibre).
  double _score(DietFood f) {
    final fd = f.food;
    final kcal = math.max(fd.calories, 20);
    final proteinRole =
        f.role == DietRole.protein ||
        f.role == DietRole.dairy ||
        f.role == DietRole.snack;
    final density = proteinRole
        ? (fd.proteinG / kcal * 100 / 25).clamp(0.0, 1.0) * proteinWeight
        : (fd.fiberG / kcal * 100 / 10).clamp(0.0, 1.0);
    final kerala =
        preferKerala && (fd.cuisine == 'kerala' || fd.category == 'Kerala')
        ? 1.5
        : 0.0;
    return (f.entry.common ? 3.0 : 0.0) + kerala + density;
  }

  DietFood? pick(
    List<DietRole> roles,
    DietSlot slot,
    int salt, {
    bool strict = false,
  }) {
    // Passes, best first: an everyday food not used yet today; any food not
    // used yet; an everyday food again; anything. Foods the person picked
    // count as everyday.
    const passes = [
      (fresh: true, commonOnly: true),
      (fresh: true, commonOnly: false),
      (fresh: false, commonOnly: true),
      (fresh: false, commonOnly: false),
    ];
    for (final pass in passes) {
      for (final role in roles) {
        var c = catalog
            .where(
              (f) =>
                  f.role == role &&
                  !f.entry.limit &&
                  DietPlanner.allowed(f, prefs) &&
                  f.entry.meals.contains(slot.mealType),
            )
            .toList();
        if (c.isEmpty && slot.isSnack && role == DietRole.protein) continue;
        if (c.isEmpty && strict) continue;
        if (c.isEmpty) {
          c = catalog
              .where(
                (f) =>
                    f.role == role &&
                    !f.entry.limit &&
                    DietPlanner.allowed(f, prefs),
              )
              .toList();
        }
        if (c.isEmpty) continue;

        final favs = c.where((f) => prefs.favouriteIds.contains(f.id)).toList();
        if (favs.isNotEmpty) c = favs;

        bool isFresh(DietFood f) =>
            !used.contains(f.id) && !avoidIds.contains(f.id);
        bool isCommon(DietFood f) =>
            f.entry.common || prefs.favouriteIds.contains(f.id);

        if (pass.fresh) c = c.where(isFresh).toList();
        if (pass.commonOnly) c = c.where(isCommon).toList();
        if (c.isEmpty) continue;

        c.sort((a, b) {
          final s = _score(b).compareTo(_score(a));
          return s != 0 ? s : a.id.compareTo(b.id);
        });
        final top = c.take(favs.isNotEmpty ? c.length : 4).toList();
        return top[(variant + salt) % top.length];
      }
    }
    return null;
  }
}
