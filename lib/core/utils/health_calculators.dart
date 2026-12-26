import 'dart:math' as math;

import 'recomp_calculator.dart';
import '../models/fitness_models.dart';

class ProteinPlan {
  const ProteinPlan({
    required this.minGrams,
    required this.targetGrams,
    required this.maxGrams,
    required this.referenceWeightKg,
    required this.usedBmiReferenceCap,
    required this.factorUsed,
    required this.minFactor,
    required this.maxFactor,
    required this.reason,
    required this.kcalCapped,
  });

  final double minGrams;
  final double targetGrams;
  final double maxGrams;
  final double referenceWeightKg;
  final bool usedBmiReferenceCap;
  final double factorUsed;
  final double minFactor;
  final double maxFactor;
  final String reason;
  final bool kcalCapped;
}

class NutritionPlan {
  const NutritionPlan({
    required this.bmr,
    required this.tdee,
    required this.targetCalories,
    required this.proteinGrams,
    required this.carbsGrams,
    required this.fatGrams,
    required this.waterGoalMl,
    required this.deficitCapped,
    required this.under18GuardApplied,
    required this.proteinPlan,
    this.calorieAdjustmentApplied = 0,
  });

  final double bmr;
  final double tdee;
  final double targetCalories;
  final double proteinGrams;
  final double carbsGrams;
  final double fatGrams;
  final int waterGoalMl;
  final bool deficitCapped;
  final bool under18GuardApplied;
  final ProteinPlan proteinPlan;

  /// Weekly check-in tweak actually included in [targetCalories] (kcal).
  final int calorieAdjustmentApplied;
}

class CompleteProteinSummary {
  const CompleteProteinSummary({
    required this.mealsWithCompleteProtein,
    required this.totalLoggedMeals,
    required this.slotsMissingComplete,
  });

  final int mealsWithCompleteProtein;
  final int totalLoggedMeals;
  final List<MealSlot> slotsMissingComplete;
}

class RoutinePhasePlan {
  const RoutinePhasePlan({required this.warmups, required this.cooldowns});

  final List<Exercise> warmups;
  final List<Exercise> cooldowns;
}

class OilAdjustedMacros {
  const OilAdjustedMacros({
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

/// Pure, unit-tested domain calculators for Fit One.
abstract final class HealthCalculators {
  static const double minHeightCm = 100;
  static const double maxHeightCm = 250;
  static const double minWeightKg = 30;
  static const double maxWeightKg = 300;
  static const int minAge = 13;
  static const int maxAge = 100;

  static double clampHeightCm(double cm) => cm.clamp(minHeightCm, maxHeightCm);
  static double clampWeightKg(double kg) => kg.clamp(minWeightKg, maxWeightKg);
  static int clampAge(int age) => age.clamp(minAge, maxAge);

  /// Mifflin-St Jeor BMR equation.
  /// For [BiologicalSex.preferNotToSay], uses the midpoint of male (+5) and female (-161) = -78.
  static double calculateBmr({
    required double weightKg,
    required double heightCm,
    required int age,
    required BiologicalSex sex,
  }) {
    final w = clampWeightKg(weightKg);
    final h = clampHeightCm(heightCm);
    final a = clampAge(age);
    final base = (10 * w) + (6.25 * h) - (5 * a);
    return switch (sex) {
      BiologicalSex.male => base + 5,
      BiologicalSex.female => base - 161,
      BiologicalSex.preferNotToSay => base - 78,
    };
  }

  static double calculateTdee({
    required double bmr,
    required ActivityLevel activityLevel,
  }) {
    return bmr * activityLevel.multiplier;
  }

  /// Weight-based daily hydration target:
  /// 35 ml/kg + 500 ml per 30 min exercise, clamped to 1,500–4,000 ml, rounded to 50 ml.
  static int calculateWaterGoalMl({
    required double weightKg,
    int exerciseMinutes = 0,
  }) {
    final w = clampWeightKg(weightKg);
    final extra = math.max(0, exerciseMinutes) / 30.0 * 500.0;
    final raw = (w * 35.0) + extra;
    final rounded = ((raw + 25) ~/ 50) * 50;
    return rounded.clamp(1500, 4000);
  }

  /// Computes dynamic protein target and range using reference weight
  /// (actual weight if BMI < 25, otherwise weight at BMI 25), activity/goal table,
  /// age 60+ floor (1.0–1.2 g/kg), and 45%-kcal ceiling.
  static ProteinPlan calculateProteinPlan(
    UserProfile profile, {
    int? currentYear,
    double? targetCaloriesOverride,
  }) {
    final year = currentYear ?? DateTime.now().year;
    final age = clampAge(profile.ageAtYear(year));
    final w = clampWeightKg(profile.weightKg);
    final h = clampHeightCm(profile.heightCm);
    final hMeters = h / 100.0;

    final bmi = w / (hMeters * hMeters);
    final usedBmiReferenceCap = bmi >= 25.0;
    final refWeight = usedBmiReferenceCap ? (25.0 * hMeters * hMeters) : w;

    final under18 = age < 18;
    final effectiveGoal = under18 ? GoalType.maintain : profile.goalType;

    double minF;
    double targetF;
    double maxF;
    String reason;

    // The Recomp goal only sets protein when it matches the goal chosen
    // (cut with Lose fat, lean bulk with Gain muscle, recomp with
    // Maintain); otherwise the goal's own protein applies.
    final bodyGoal = under18 ? null : bodyGoalFor(profile);
    if (bodyGoal != null) {
      final (bMin, bTarget, bMax) = RecompCalculator.proteinFactors(bodyGoal);
      minF = bMin;
      targetF = bTarget;
      maxF = bMax;
      reason = switch (bodyGoal) {
        BodyGoal.cut =>
          'Fat loss while keeping muscle (${bMin.toStringAsFixed(1)}–${bMax.toStringAsFixed(1)} g/kg)',
        BodyGoal.recomp =>
          'Recomposition: building muscle while losing fat (${bMin.toStringAsFixed(1)}–${bMax.toStringAsFixed(1)} g/kg)',
        BodyGoal.leanBulk =>
          'Lean muscle gain (${bMin.toStringAsFixed(1)}–${bMax.toStringAsFixed(1)} g/kg)',
      };
    } else if (effectiveGoal == GoalType.fatLoss) {
      final (fMin, fTarget, fMax) = RecompCalculator.proteinFactors(
        BodyGoal.cut,
      );
      minF = fMin;
      targetF = fTarget;
      maxF = fMax;
      reason =
          'Fat loss while keeping muscle: high protein '
          '(${fMin.toStringAsFixed(1)}–${fMax.toStringAsFixed(1)} g/kg) with strength training';
    } else if (effectiveGoal == GoalType.lose) {
      minF = 1.6;
      targetF = 1.8;
      maxF = 2.2;
      reason = 'Weight-loss target (1.6–2.2 g/kg) helps preserve lean muscle';
    } else if (effectiveGoal == GoalType.weightGain) {
      minF = 1.4;
      targetF = 1.6;
      maxF = 1.8;
      reason =
          'Weight gain: enough protein (1.4–1.8 g/kg); extra carbs and fats '
          'bring the calories';
    } else if (effectiveGoal == GoalType.gain) {
      minF = 1.6;
      targetF = 1.8;
      maxF = 2.0;
      reason = 'Muscle-gain target (1.6–2.0 g/kg) supports muscle synthesis';
    } else if (profile.activityLevel == ActivityLevel.sedentary) {
      minF = 0.8;
      targetF = 0.9;
      maxF = 1.0;
      reason = 'ICMR-NIN RDA for sedentary adults (0.8–1.0 g/kg)';
    } else {
      minF = 1.2;
      targetF = 1.4;
      maxF = 1.6;
      reason = 'Active maintenance range (1.2–1.6 g/kg) supports recovery';
    }

    if (age >= 60 && minF < 1.0) {
      minF = 1.0;
      targetF = math.max(targetF, 1.1);
      maxF = math.max(maxF, 1.2);
      reason =
          'Age 60+ minimum (1.0–1.2 g/kg) helps maintain muscle & strength';
    }

    final bmr = calculateBmr(
      weightKg: w,
      heightCm: h,
      age: age,
      sex: profile.sex,
    );
    final tdee = calculateTdee(bmr: bmr, activityLevel: profile.activityLevel);
    final kcalCeilingBase = targetCaloriesOverride ?? tdee;
    final maxProteinFromEnergy = (kcalCeilingBase * 0.45) / 4.0;

    final rawMin = refWeight * minF;
    final rawTarget = refWeight * targetF;
    final rawMax = refWeight * maxF;

    final kcalCapped = rawTarget > maxProteinFromEnergy;
    final targetG = math.min(rawTarget, maxProteinFromEnergy);
    final minG = math.min(rawMin, targetG);
    final maxG = math.min(rawMax, maxProteinFromEnergy);

    return ProteinPlan(
      minGrams: minG,
      targetGrams: targetG,
      maxGrams: maxG,
      referenceWeightKg: refWeight,
      usedBmiReferenceCap: usedBmiReferenceCap,
      factorUsed: targetF,
      minFactor: minF,
      maxFactor: maxF,
      reason: reason,
      kcalCapped: kcalCapped,
    );
  }

  /// [UserProfile.bodyGoal] when it agrees with [UserProfile.goalType], else
  /// null. Pure, so tested.
  static BodyGoal? bodyGoalFor(UserProfile p) =>
      switch ((p.bodyGoal, p.goalType)) {
        (BodyGoal.cut, GoalType.fatLoss) => BodyGoal.cut,
        (BodyGoal.leanBulk, GoalType.gain) => BodyGoal.leanBulk,
        (BodyGoal.recomp, GoalType.maintain) => BodyGoal.recomp,
        _ => null,
      };

  /// The lowest share of TDEE a losing goal may eat: 75% for Lose weight,
  /// 80% for Lose fat (a smaller deficit keeps muscle).
  static double maxDeficitShare(GoalType goal) =>
      goal == GoalType.fatLoss ? 0.80 : 0.75;

  /// Builds daily calorie and macro targets enforcing:
  /// - Maintain-only for users under 18.
  /// - Safe deficit cap: at most 25% below TDEE.
  /// - Safe calorie floor: max(BMR, 1500 male / 1200 female / 1350 preferNotToSay).
  /// - Macros: dynamic [calculateProteinPlan] (<= 45% kcal cap), fat 25% kcal, carbs remainder.
  static NutritionPlan buildNutritionPlan(
    UserProfile profile, {
    int? currentYear,
    int exerciseMinutesToday = 0,
  }) {
    final year = currentYear ?? DateTime.now().year;
    final age = clampAge(profile.ageAtYear(year));
    final w = clampWeightKg(profile.weightKg);
    final h = clampHeightCm(profile.heightCm);

    final bmr = calculateBmr(
      weightKg: w,
      heightCm: h,
      age: age,
      sex: profile.sex,
    );
    final tdee = calculateTdee(bmr: bmr, activityLevel: profile.activityLevel);

    final under18 = age < 18;
    final effectiveGoal = under18 ? GoalType.maintain : profile.goalType;

    final double sexFloor = switch (profile.sex) {
      BiologicalSex.male => 1500,
      BiologicalSex.female => 1200,
      BiologicalSex.preferNotToSay => 1350,
    };
    final double safetyFloor = math.max(bmr, sexFloor);

    double targetCalories = tdee;
    bool deficitCapped = false;

    if (effectiveGoal.losing) {
      final rawTarget = tdee - profile.goalPace.kcalFor(effectiveGoal);
      // Lose weight: at most 25% below TDEE. Lose fat: at most 20%, so
      // training and muscle are protected.
      final maxDeficitFloor = tdee * maxDeficitShare(effectiveGoal);
      final floor = math.max(safetyFloor, maxDeficitFloor);
      if (rawTarget < floor) {
        targetCalories = floor;
        deficitCapped = true;
      } else {
        targetCalories = rawTarget;
      }
    } else if (effectiveGoal.gaining) {
      // Gain muscle: +250 or +500 a day. Gain weight: up to +750.
      targetCalories = tdee + profile.goalPace.kcalFor(effectiveGoal);
    }

    // Weekly check-in tweak, kept inside the same safety limits as the goal.
    var appliedAdjustment = 0;
    if (!under18 && profile.calorieAdjustmentKcal != 0) {
      final before = targetCalories;
      final wanted = before + profile.calorieAdjustmentKcal.clamp(-400, 400);
      targetCalories = switch (effectiveGoal) {
        GoalType.lose || GoalType.fatLoss => wanted.clamp(
          math.max(safetyFloor, tdee * maxDeficitShare(effectiveGoal)),
          tdee,
        ),
        GoalType.gain => wanted.clamp(tdee, tdee + 600),
        GoalType.weightGain => wanted.clamp(tdee, tdee + 900),
        GoalType.maintain => wanted.clamp(
          math.max(safetyFloor, tdee - 400),
          tdee + 400,
        ),
      }.toDouble();
      appliedAdjustment = (targetCalories - before).round();
    }

    final proteinPlan = calculateProteinPlan(
      profile,
      currentYear: year,
      targetCaloriesOverride: targetCalories,
    );
    final proteinG = proteinPlan.targetGrams;
    // Gain weight gets a little more fat (30%): calorie-dense food makes a
    // surplus easier to eat.
    final fatShare = effectiveGoal == GoalType.weightGain ? 0.30 : 0.25;
    final fatG = (targetCalories * fatShare) / 9.0;
    final remainingKcal = math.max(
      0.0,
      targetCalories - (proteinG * 4.0) - (fatG * 9.0),
    );
    final carbsG = remainingKcal / 4.0;

    return NutritionPlan(
      bmr: bmr,
      tdee: tdee,
      targetCalories: targetCalories,
      proteinGrams: proteinG,
      carbsGrams: carbsG,
      fatGrams: fatG,
      waterGoalMl: calculateWaterGoalMl(
        weightKg: w,
        exerciseMinutes: exerciseMinutesToday,
      ),
      deficitCapped: deficitCapped,
      under18GuardApplied: under18 && profile.goalType != GoalType.maintain,
      proteinPlan: proteinPlan,
      calorieAdjustmentApplied: appliedAdjustment,
    );
  }

  /// Distance in km estimated from steps and height-based stride length.
  static double calculateStepDistanceKm({
    required int steps,
    required double heightCm,
    required BiologicalSex sex,
  }) {
    if (steps <= 0) return 0;
    final hMeters = clampHeightCm(heightCm) / 100.0;
    final factor = switch (sex) {
      BiologicalSex.male => 0.415,
      BiologicalSex.female => 0.413,
      BiologicalSex.preferNotToSay => 0.414,
    };
    return (steps * hMeters * factor) / 1000.0;
  }

  /// Active calories estimated from steps and body weight.
  static double calculateStepCalories({
    required int steps,
    required double weightKg,
  }) {
    if (steps <= 0) return 0;
    return steps * 0.04 * (clampWeightKg(weightKg) / 70.0);
  }

  /// Pure check ensuring confetti plays at most once per goal per day.
  static bool shouldCelebrateGoalToday({
    required double previousRatio,
    required double nextRatio,
    required String? celebratedDateKey,
    required String todayDateKey,
  }) {
    if (celebratedDateKey == todayDateKey) return false;
    return previousRatio < 1.0 && nextRatio >= 1.0;
  }

  /// Computes a plain-language insight comparing current 7 days vs prior 7 days.
  static String? computeWeeklyStepsInsight({
    required List<int> currentWeekSteps,
    required List<int> previousWeekSteps,
  }) {
    final curAvg = currentWeekSteps.isEmpty
        ? 0.0
        : currentWeekSteps.reduce((a, b) => a + b) / currentWeekSteps.length;
    final prevAvg = previousWeekSteps.isEmpty
        ? 0.0
        : previousWeekSteps.reduce((a, b) => a + b) / previousWeekSteps.length;
    if (prevAvg <= 0 || curAvg <= 0) return null;
    final pct = (((curAvg - prevAvg) / prevAvg) * 100).round();
    if (pct >= 5) {
      return 'You walked $pct% more this week than last.';
    }
    if (pct <= -5) {
      return 'Daily steps are down ${pct.abs()}% compared with last week.';
    }
    return 'Your weekly step average is steady compared with last week.';
  }

  /// Pure streak counter (60% of daily step goal): counts consecutive days
  /// backward starting from yesterday so an ongoing streak never resets to 0
  /// each morning, and adds +1 if today already meets the threshold.
  static int computeStepStreak({
    required List<StepSnapshot> snapshots,
    required int dailyStepGoal,
    required DateTime today,
    double thresholdRatio = 0.6,
  }) {
    if (snapshots.isEmpty || dailyStepGoal <= 0) return 0;
    final minSteps = math.max(1, (dailyStepGoal * thresholdRatio).round());
    final metKeys = snapshots
        .where((s) => s.steps >= minSteps)
        .map((s) => s.dateKey)
        .toSet();

    String fmtKey(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    var streak = 0;
    var cursor = DateTime(
      today.year,
      today.month,
      today.day,
    ).subtract(const Duration(days: 1));
    while (metKeys.contains(fmtKey(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    if (metKeys.contains(fmtKey(today))) {
      streak++;
    }
    return streak;
  }

  /// Adjusts calories and fat (~40 kcal and ~4.5 g fat per 1 tsp oil) for
  /// curries and fries supporting cooking-oil choice.
  static OilAdjustedMacros applyOilLevel(
    FoodItem food,
    OilLevel? oilLevel, {
    double servings = 1.0,
  }) {
    final level = food.supportsOilLevel
        ? (oilLevel ?? OilLevel.normal)
        : OilLevel.normal;
    final kcalDelta = level.tspDelta * 40.0;
    final fatDelta = level.tspDelta * 4.5;
    return OilAdjustedMacros(
      calories: math.max(0.0, (food.calories + kcalDelta) * servings),
      proteinG: math.max(0.0, food.proteinG * servings),
      carbsG: math.max(0.0, food.carbsG * servings),
      fatG: math.max(0.0, (food.fatG + fatDelta) * servings),
    );
  }

  /// Evaluates how many logged meals today contain a first-class (complete)
  /// protein food or an evidence-based complementary cereal+legume pairing.
  static CompleteProteinSummary evaluateCompleteProteinMeals(
    List<FoodLogEntry> logs,
    Map<String, FoodItem> foodById,
  ) {
    final bySlot = <MealSlot, List<FoodLogEntry>>{};
    for (final log in logs) {
      bySlot.putIfAbsent(log.mealSlot, () => []).add(log);
    }
    if (bySlot.isEmpty) {
      return const CompleteProteinSummary(
        mealsWithCompleteProtein: 0,
        totalLoggedMeals: 0,
        slotsMissingComplete: [],
      );
    }

    bool isCompleteEntry(FoodLogEntry entry) {
      if (entry.isCompleteProtein) return true;
      final item = foodById[entry.foodId];
      return item?.isCompleteProtein == true;
    }

    bool hasComplementaryPair(List<FoodLogEntry> slotLogs) {
      final names = slotLogs.map((e) => e.foodName.toLowerCase()).join(' | ');
      final ids = slotLogs.map((e) => e.foodId.toLowerCase()).toSet();

      // Any single food flagged complementary (e.g. dosa, idli, rice+parippu dish)
      for (final log in slotLogs) {
        if (log.proteinQuality == ProteinQuality.complementary ||
            foodById[log.foodId]?.proteinQuality ==
                ProteinQuality.complementary) {
          return true;
        }
      }

      final hasGrain =
          names.contains('rice') ||
          names.contains('puttu') ||
          names.contains('chapati') ||
          names.contains('appam') ||
          names.contains('pathiri') ||
          names.contains('kanji');
      final hasLegume =
          names.contains('kadala') ||
          names.contains('parippu') ||
          names.contains('payar') ||
          names.contains('dal') ||
          names.contains('sambar') ||
          ids.any(
            (id) =>
                id.contains('kadala') ||
                id.contains('parippu') ||
                id.contains('payar'),
          );
      return hasGrain && hasLegume;
    }

    var completeMeals = 0;
    final missing = <MealSlot>[];
    for (final entry in bySlot.entries) {
      final slotComplete =
          entry.value.any(isCompleteEntry) || hasComplementaryPair(entry.value);
      if (slotComplete) {
        completeMeals++;
      } else {
        missing.add(entry.key);
      }
    }

    return CompleteProteinSummary(
      mealsWithCompleteProtein: completeMeals,
      totalLoggedMeals: bySlot.length,
      slotsMissingComplete: missing,
    );
  }

  /// Deterministically picks one daily tip respecting the user's goal and age
  /// (users under 18 only receive `maintain` or `all` tips).
  static DailyTip? selectDailyTip({
    required List<DailyTip> tips,
    required UserProfile profile,
    required DateTime today,
    int? currentYear,
  }) {
    if (tips.isEmpty) return null;
    final age = clampAge(profile.ageAtYear(currentYear ?? today.year));
    final allowedGoals = <String>{'all'};
    if (age < 18) {
      allowedGoals.add('maintain');
    } else {
      allowedGoals.add(profile.goalType.name);
      if (profile.goalType == GoalType.maintain) {
        allowedGoals.add('maintain');
      }
    }

    var pool = tips.where((t) => allowedGoals.contains(t.goal)).toList();
    if (pool.isEmpty) return null;

    if (profile.cuisinePreference == CuisinePreference.kerala) {
      // Prioritize Kerala & general encouraging tips equally in deterministic rotation
      final daySeed = today.year * 372 + today.month * 31 + today.day;
      return pool[daySeed % pool.length];
    }
    pool = pool.where((t) => t.contextTag != 'kerala').toList();
    if (pool.isEmpty) {
      pool = tips.where((t) => allowedGoals.contains(t.goal)).toList();
    }
    final daySeed = today.year * 372 + today.month * 31 + today.day;
    return pool[daySeed % pool.length];
  }

  /// Suggests 2–3 protein-rich foods that help close [remainingProteinG],
  /// prioritizing Kerala foods when preferred.
  /// How far a day's intake is past the plan. Protein is only "over" once it
  /// passes the top of its range, since reaching the target is the goal.
  static IntakeCheck checkIntake({
    required double kcal,
    required double proteinG,
    required double carbsG,
    required double fatG,
    required NutritionPlan plan,
  }) {
    double over(double value, double limit, double tolerance) =>
        value - limit > tolerance ? value - limit : 0;
    return IntakeCheck(
      kcalOver: over(kcal, plan.targetCalories, 5),
      proteinOverMaxG: over(proteinG, plan.proteinPlan.maxGrams, 1),
      carbsOverG: over(carbsG, plan.carbsGrams, 1),
      fatOverG: over(fatG, plan.fatGrams, 1),
    );
  }

  /// Everyday protein foods suggested first, in this order, each with the name
  /// fragment of the plain variant to pick (no oily curries or fries).
  static const List<(String family, String nameContains)> commonProteinFoods = [
    ('egg', 'eggs, whole'),
    ('chicken', 'chicken breast'),
    ('whey', 'whey protein'),
    ('paneer', 'paneer (fresh'),
    ('soya', 'soya chunks, dry'),
    ('tofu', 'tofu, firm'),
    ('greek yogurt', 'greek yogurt, plain, nonfat'),
    ('curd', 'homemade curd'),
    ('cottage cheese', 'cottage cheese, 1%'),
    ('tuna', 'tuna, light'),
  ];

  /// Up to [limit] simple, common protein foods that help close
  /// [remainingProteinG]. Large gaps get the biggest, most common sources;
  /// small gaps get foods that will not overshoot by much.
  static List<FoodItem> suggestProteinGapFoods({
    required double remainingProteinG,
    required List<FoodItem> foods,
    CuisinePreference cuisine = CuisinePreference.kerala,
    int limit = 4,
  }) {
    if (remainingProteinG <= 1 || foods.isEmpty) return const [];

    final common = <FoodItem>[];
    for (final (_, fragment) in commonProteinFoods) {
      final match = foods
          .where((f) => f.name.toLowerCase().contains(fragment))
          .firstOrNull;
      if (match != null && match.proteinG >= 6) common.add(match);
    }

    // Small gap: skip items that would overshoot it by a lot.
    final fits = common
        .where((f) => f.proteinG <= remainingProteinG + 10)
        .toList();
    final pool = fits.isNotEmpty ? fits : common;
    if (pool.isNotEmpty) return pool.take(limit).toList();

    // Fallback (catalog without the common foods): lean, non-oily protein.
    final lean =
        foods
            .where(
              (f) =>
                  f.proteinG >= 8 &&
                  !f.supportsOilLevel &&
                  f.fatG <= f.proteinG &&
                  f.calories <= 350,
            )
            .toList()
          ..sort(
            (a, b) => (b.proteinG / (b.calories + 1)).compareTo(
              a.proteinG / (a.calories + 1),
            ),
          );
    return lean.take(limit).toList();
  }

  /// Selects dynamic warm-up movements and static cool-down stretches matching
  /// the muscles trained in [routineExercises].
  static RoutinePhasePlan selectWarmupAndCooldown({
    required List<Exercise> allExercises,
    required List<Exercise> routineExercises,
  }) {
    final targetMuscles = routineExercises
        .map((e) => e.muscleGroup)
        .where((m) => m != MuscleGroup.fullBody)
        .toSet();
    if (targetMuscles.isEmpty) {
      targetMuscles.addAll({
        MuscleGroup.chest,
        MuscleGroup.legs,
        MuscleGroup.back,
      });
    }

    final warmupsAll = allExercises
        .where((e) => e.category == WorkoutCategory.warmup)
        .toList();
    final cooldownsAll = allExercises
        .where((e) => e.category == WorkoutCategory.cooldown)
        .toList();

    final selectedWarmups = <Exercise>[
      ...warmupsAll.where((e) => e.muscleGroup == MuscleGroup.fullBody).take(1),
      ...warmupsAll.where(
        (e) =>
            e.muscleGroup != MuscleGroup.fullBody &&
            e.targetsAny(targetMuscles),
      ),
    ];
    if (selectedWarmups.length < 3) {
      for (final w in warmupsAll) {
        if (!selectedWarmups.any((s) => s.id == w.id)) {
          selectedWarmups.add(w);
        }
        if (selectedWarmups.length >= 4) break;
      }
    }

    // One stretch per trained muscle first (so a chest + back day gets both),
    // then top up from any other matching stretch.
    final selectedCooldowns = <Exercise>[];
    for (final muscle in targetMuscles) {
      final match = cooldownsAll
          .where(
            (c) =>
                c.targetsAny({muscle}) &&
                !selectedCooldowns.any((s) => s.id == c.id),
          )
          .firstOrNull;
      if (match != null) selectedCooldowns.add(match);
    }
    for (final c in cooldownsAll.where((e) => e.targetsAny(targetMuscles))) {
      if (selectedCooldowns.length >= 5) break;
      if (!selectedCooldowns.any((s) => s.id == c.id)) selectedCooldowns.add(c);
    }
    if (selectedCooldowns.length < 3) {
      for (final c in cooldownsAll) {
        if (!selectedCooldowns.any((s) => s.id == c.id)) {
          selectedCooldowns.add(c);
        }
        if (selectedCooldowns.length >= 4) break;
      }
    }

    return RoutinePhasePlan(
      warmups: selectedWarmups.take(4).toList(),
      cooldowns: selectedCooldowns.take(5).toList(),
    );
  }
}

/// Evaluates accelerometer magnitude delta from gravity (~9.81 m/s^2).
class IdleMotionAnalyzer {
  IdleMotionAnalyzer({this.movementThreshold = 0.65});

  final double movementThreshold;
  static const double _gravity = 9.81;

  bool isSignificantMovement(double x, double y, double z) {
    final magnitude = math.sqrt((x * x) + (y * y) + (z * z));
    return (magnitude - _gravity).abs() >= movementThreshold;
  }

  bool isSedentary({
    required DateTime lastActiveAt,
    required DateTime now,
    required int thresholdMinutes,
  }) {
    return now.difference(lastActiveAt).inMinutes >= thresholdMinutes;
  }
}

/// Result of [HealthCalculators.checkIntake]; all values are zero when the day
/// is within the plan.
class IntakeCheck {
  const IntakeCheck({
    required this.kcalOver,
    required this.proteinOverMaxG,
    required this.carbsOverG,
    required this.fatOverG,
  });

  final double kcalOver;
  final double proteinOverMaxG;
  final double carbsOverG;
  final double fatOverG;

  /// One plain sentence, e.g. "180 kcal and 14 g fat over today's target."
  /// Null when nothing is over.
  String? get message {
    final parts = <String>[
      if (kcalOver > 0) '${kcalOver.round()} kcal',
      if (carbsOverG > 0) '${carbsOverG.round()} g carbs',
      if (fatOverG > 0) '${fatOverG.round()} g fat',
      if (proteinOverMaxG > 0) '${proteinOverMaxG.round()} g protein',
    ];
    if (parts.isEmpty) return null;
    final joined = parts.length == 1
        ? parts.first
        : '${parts.sublist(0, parts.length - 1).join(', ')} and ${parts.last}';
    return '$joined over today\'s target';
  }
}
