import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/unit_converter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HealthCalculators BMR, TDEE & bounds', () {
    test('calculates Mifflin-St Jeor BMR for male, female, and preferNotToSay', () {
      expect(
        HealthCalculators.calculateBmr(
          weightKg: 75,
          heightCm: 180,
          age: 30,
          sex: BiologicalSex.male,
        ),
        closeTo(1730.0, 0.01),
      );
      expect(
        HealthCalculators.calculateBmr(
          weightKg: 60,
          heightCm: 165,
          age: 28,
          sex: BiologicalSex.female,
        ),
        closeTo(1330.25, 0.01),
      );
      expect(
        HealthCalculators.calculateBmr(
          weightKg: 70,
          heightCm: 170,
          age: 25,
          sex: BiologicalSex.preferNotToSay,
        ),
        closeTo(1559.5, 0.01),
      );
    });

    test('clamps out-of-range height, weight, and age inputs', () {
      final low = HealthCalculators.calculateBmr(
        weightKg: 10,
        heightCm: 50,
        age: 5,
        sex: BiologicalSex.female,
      );
      final expectedLow = HealthCalculators.calculateBmr(
        weightKg: 30,
        heightCm: 100,
        age: 13,
        sex: BiologicalSex.female,
      );
      expect(low, expectedLow);

      final high = HealthCalculators.calculateBmr(
        weightKg: 400,
        heightCm: 300,
        age: 140,
        sex: BiologicalSex.male,
      );
      final expectedHigh = HealthCalculators.calculateBmr(
        weightKg: 300,
        heightCm: 250,
        age: 100,
        sex: BiologicalSex.male,
      );
      expect(high, expectedHigh);
    });
  });

  group('Calorie safety floor, deficit cap & macros', () {
    test('caps aggressive deficit at 25% of TDEE and respects sex/BMR floor', () {
      final smallFemale = UserProfile(
        name: 'Asha',
        birthYear: 1996,
        sex: BiologicalSex.female,
        heightCm: 155,
        weightKg: 50,
        activityLevel: ActivityLevel.sedentary,
        goalType: GoalType.lose,
        goalPace: GoalPace.steady,
      );
      final plan =
          HealthCalculators.buildNutritionPlan(smallFemale, currentYear: 2026);

      // BMR = 1168.75, TDEE = 1402.5, 75% TDEE = 1051.875, floor = max(1168.75, 1200) = 1200
      expect(plan.deficitCapped, isTrue);
      expect(plan.targetCalories, closeTo(1200, 0.01));

      final tallMale = UserProfile(
        name: 'Sam',
        birthYear: 1994,
        sex: BiologicalSex.male,
        heightCm: 195,
        weightKg: 110,
        activityLevel: ActivityLevel.sedentary,
        goalType: GoalType.lose,
        goalPace: GoalPace.steady,
      );
      final tallPlan =
          HealthCalculators.buildNutritionPlan(tallMale, currentYear: 2026);
      // BMR = 2163.75, TDEE = 2596.5 -> floor is BMR (2163.75) > 75% TDEE (1947.38) > 1500
      expect(tallPlan.deficitCapped, isTrue);
      expect(tallPlan.targetCalories, closeTo(tallPlan.bmr, 0.01));
    });

    test('enforces maintain-only goal for users under 18', () {
      final teen = UserProfile(
        name: 'Leo',
        birthYear: 2010,
        sex: BiologicalSex.male,
        heightCm: 170,
        weightKg: 62,
        activityLevel: ActivityLevel.moderate,
        goalType: GoalType.lose,
        goalPace: GoalPace.moderate,
      );
      final plan =
          HealthCalculators.buildNutritionPlan(teen, currentYear: 2026);
      expect(plan.under18GuardApplied, isTrue);
      expect(plan.targetCalories, closeTo(plan.tdee, 0.01));
    });

    test('macro grams sum back to target calories within 1% across goals', () {
      for (final goal in GoalType.values) {
        for (final weight in [48.0, 72.0, 120.0]) {
          final profile = UserProfile(
            name: 'Test',
            birthYear: 1995,
            sex: BiologicalSex.male,
            heightCm: 176,
            weightKg: weight,
            activityLevel: ActivityLevel.moderate,
            goalType: goal,
            goalPace: GoalPace.moderate,
          );
          final plan = HealthCalculators.buildNutritionPlan(
            profile,
            currentYear: 2026,
          );
          final sumKcal = (plan.proteinGrams * 4) +
              (plan.carbsGrams * 4) +
              (plan.fatGrams * 9);
          expect(
            sumKcal,
            closeTo(plan.targetCalories, plan.targetCalories * 0.01),
          );
        }
      }
    });
  });

  group('Hydration, reminders, celebrations, steps & units', () {
    test('calculates water goal with exercise bonus and clamping', () {
      expect(HealthCalculators.calculateWaterGoalMl(weightKg: 35), 1500);
      expect(HealthCalculators.calculateWaterGoalMl(weightKg: 70), 2450);
      expect(
        HealthCalculators.calculateWaterGoalMl(
          weightKg: 70,
          exerciseMinutes: 30,
        ),
        2950,
      );
      expect(HealthCalculators.calculateWaterGoalMl(weightKg: 140), 4000);
    });

    test('water reminder respects waking hours and cancels on goal completion', () {
      expect(
        HealthCalculators.shouldScheduleWaterReminder(
          now: DateTime(2026, 12, 19, 8, 59),
          consumedMl: 500,
          goalMl: 2500,
          wakingStartHour: 9,
          wakingEndHour: 21,
          remindersEnabled: true,
        ),
        isFalse,
      );
      expect(
        HealthCalculators.shouldScheduleWaterReminder(
          now: DateTime(2026, 12, 19, 14, 0),
          consumedMl: 1000,
          goalMl: 2500,
          wakingStartHour: 9,
          wakingEndHour: 21,
          remindersEnabled: true,
        ),
        isTrue,
      );
      expect(
        HealthCalculators.shouldScheduleWaterReminder(
          now: DateTime(2026, 12, 19, 14, 0),
          consumedMl: 2500,
          goalMl: 2500,
          wakingStartHour: 9,
          wakingEndHour: 21,
          remindersEnabled: true,
        ),
        isFalse,
      );
      expect(
        HealthCalculators.shouldScheduleWaterReminder(
          now: DateTime(2026, 12, 19, 21, 0),
          consumedMl: 1200,
          goalMl: 2500,
          wakingStartHour: 9,
          wakingEndHour: 21,
          remindersEnabled: true,
        ),
        isFalse,
      );
    });

    test('celebration helper fires only on crossing and once per day', () {
      expect(
        HealthCalculators.shouldCelebrateGoalToday(
          previousRatio: 0.92,
          nextRatio: 1.0,
          celebratedDateKey: null,
          todayDateKey: '2026-12-19',
        ),
        isTrue,
      );
      expect(
        HealthCalculators.shouldCelebrateGoalToday(
          previousRatio: 0.92,
          nextRatio: 1.05,
          celebratedDateKey: '2026-12-19',
          todayDateKey: '2026-12-19',
        ),
        isFalse,
      );
    });

    test('converts metric and imperial units accurately', () {
      expect(UnitConverter.lbToKg(UnitConverter.kgToLb(75)), closeTo(75, 0.01));
      final fi = UnitConverter.cmToFeetInches(180);
      expect(fi.feet, 5);
      expect(fi.inches, 11);
      expect(UnitConverter.mlToFlOz(500), closeTo(16.9, 0.1));
    });

    test('IdleMotionAnalyzer distinguishes stationary vs active movement', () {
      final analyzer = IdleMotionAnalyzer(movementThreshold: 0.65);
      expect(analyzer.isSignificantMovement(0.0, 9.81, 0.05), isFalse);
      expect(analyzer.isSignificantMovement(2.0, 11.5, 1.8), isTrue);
    });

    test('computeStepStreak counts from yesterday and adds today only if met', () {
      final today = DateTime(2026, 12, 19);
      final snapshots = [
        StepSnapshot(
          dateKey: '2026-12-16',
          steps: 7000,
          activeMinutes: 40,
          updatedAt: DateTime(2026, 12, 16, 20),
        ),
        StepSnapshot(
          dateKey: '2026-12-17',
          steps: 6000,
          activeMinutes: 35,
          updatedAt: DateTime(2026, 12, 17, 20),
        ),
        StepSnapshot(
          dateKey: '2026-12-18',
          steps: 6500,
          activeMinutes: 38,
          updatedAt: DateTime(2026, 12, 18, 20),
        ),
        // Today has 0 steps in the morning -> streak from yesterday should be 3, NOT 0!
        StepSnapshot(
          dateKey: '2026-12-19',
          steps: 0,
          activeMinutes: 0,
          updatedAt: DateTime(2026, 12, 19, 8),
        ),
      ];
      expect(
        HealthCalculators.computeStepStreak(
          snapshots: snapshots,
          dailyStepGoal: 10000,
          today: today,
        ),
        3,
      );

      // Once today crosses 60% of 10,000 (= 6,000 steps), streak becomes 4.
      final withTodayMet = [
        ...snapshots.where((s) => s.dateKey != '2026-12-19'),
        StepSnapshot(
          dateKey: '2026-12-19',
          steps: 6000,
          activeMinutes: 40,
          updatedAt: DateTime(2026, 12, 19, 18),
        ),
      ];
      expect(
        HealthCalculators.computeStepStreak(
          snapshots: withTodayMet,
          dailyStepGoal: 10000,
          today: today,
        ),
        4,
      );
    });
  });

  group('Round 3 protein, oil, tips, complete-protein & warmup/cooldown logic', () {
    UserProfile makeProfile({
      int age = 28,
      double heightCm = 175,
      double weightKg = 70,
      ActivityLevel activity = ActivityLevel.moderate,
      GoalType goal = GoalType.maintain,
    }) {
      return UserProfile(
        name: 'Asha',
        birthYear: 2026 - age,
        sex: BiologicalSex.female,
        heightCm: heightCm,
        weightKg: weightKg,
        activityLevel: activity,
        goalType: goal,
      );
    }

    test('protein target table matches goal, activity, BMI>=25 ref weight, 60+, and kcal cap', () {
      // 1) Sedentary maintain (BMI < 25): 0.8–1.0 (target 0.9)
      final sedMaintain = HealthCalculators.calculateProteinPlan(
        makeProfile(activity: ActivityLevel.sedentary, goal: GoalType.maintain),
        currentYear: 2026,
      );
      expect(sedMaintain.usedBmiReferenceCap, isFalse);
      expect(sedMaintain.minFactor, closeTo(0.8, 0.001));
      expect(sedMaintain.factorUsed, closeTo(0.9, 0.001));
      expect(sedMaintain.maxFactor, closeTo(1.0, 0.001));
      expect(sedMaintain.targetGrams, closeTo(70 * 0.9, 0.1));

      // 2) Active / training maintain: 1.2–1.6 (target 1.4)
      final activeMaintain = HealthCalculators.calculateProteinPlan(
        makeProfile(activity: ActivityLevel.moderate, goal: GoalType.maintain),
        currentYear: 2026,
      );
      expect(activeMaintain.minFactor, closeTo(1.2, 0.001));
      expect(activeMaintain.factorUsed, closeTo(1.4, 0.001));
      expect(activeMaintain.maxFactor, closeTo(1.6, 0.001));

      // 3) Fat loss (deficit): 1.6–2.2 (target 1.8)
      final deficit = HealthCalculators.calculateProteinPlan(
        makeProfile(goal: GoalType.lose),
        currentYear: 2026,
      );
      expect(deficit.minFactor, closeTo(1.6, 0.001));
      expect(deficit.factorUsed, closeTo(1.8, 0.001));
      expect(deficit.maxFactor, closeTo(2.2, 0.001));

      // 4) Muscle gain (surplus): 1.6–2.0 (target 1.8)
      final surplus = HealthCalculators.calculateProteinPlan(
        makeProfile(goal: GoalType.gain),
        currentYear: 2026,
      );
      expect(surplus.minFactor, closeTo(1.6, 0.001));
      expect(surplus.factorUsed, closeTo(1.8, 0.001));
      expect(surplus.maxFactor, closeTo(2.0, 0.001));

      // 5) BMI >= 25 uses reference weight at BMI 25 instead of 120 kg
      final heavySed = HealthCalculators.calculateProteinPlan(
        makeProfile(
          heightCm: 170,
          weightKg: 120,
          activity: ActivityLevel.sedentary,
          goal: GoalType.maintain,
        ),
        currentYear: 2026,
      );
      const expectedRefKg = 25.0 * 1.7 * 1.7;
      expect(heavySed.usedBmiReferenceCap, isTrue);
      expect(heavySed.referenceWeightKg, closeTo(expectedRefKg, 0.05));
      expect(heavySed.targetGrams, closeTo(expectedRefKg * 0.9, 0.2));

      // 6) Age 60+ enforces >= 1.0–1.2 g/kg even when sedentary maintain
      final senior = HealthCalculators.calculateProteinPlan(
        makeProfile(
          age: 66,
          activity: ActivityLevel.sedentary,
          goal: GoalType.maintain,
        ),
        currentYear: 2026,
      );
      expect(senior.minFactor, greaterThanOrEqualTo(1.0));
      expect(senior.maxFactor, greaterThanOrEqualTo(1.2));
      expect(senior.targetGrams, greaterThanOrEqualTo(70 * 1.1 - 0.1));

      // 7) 45%-of-kcal ceiling clamps targetGrams
      final capped = HealthCalculators.calculateProteinPlan(
        makeProfile(weightKg: 70, goal: GoalType.lose),
        currentYear: 2026,
        targetCaloriesOverride: 1000,
      );
      expect(capped.kcalCapped, isTrue);
      expect(capped.targetGrams, closeTo((1000 * 0.45) / 4.0, 0.01));
    });

    test('applyOilLevel adjusts calories and fat only when supported', () {
      const curry = FoodItem(
        id: 'kadala',
        name: 'Kadala Curry',
        category: 'Kerala',
        servingLabel: '1 cup',
        servingGrams: 180,
        calories: 216,
        proteinG: 9.8,
        carbsG: 28,
        fatG: 7.2,
        note: 'Home recipe',
        supportsOilLevel: true,
        cuisine: 'kerala',
      );
      final light = HealthCalculators.applyOilLevel(curry, OilLevel.light);
      final normal = HealthCalculators.applyOilLevel(curry, OilLevel.normal);
      final rich = HealthCalculators.applyOilLevel(curry, OilLevel.rich);

      expect(normal.calories, 216);
      expect(light.calories, closeTo(196, 0.01)); // -0.5 tsp = -20 kcal
      expect(light.fatG, closeTo(4.95, 0.01));
      expect(rich.calories, closeTo(256, 0.01)); // +1 tsp = +40 kcal
      expect(rich.fatG, closeTo(11.7, 0.01));

      const nonOil = FoodItem(
        id: 'banana',
        name: 'Nendran Banana',
        category: 'Kerala',
        servingLabel: '1 medium',
        servingGrams: 130,
        calories: 154,
        proteinG: 1.6,
        carbsG: 36,
        fatG: 0.4,
        note: 'Fruit',
        supportsOilLevel: false,
      );
      expect(
        HealthCalculators.applyOilLevel(nonOil, OilLevel.rich).calories,
        154,
      );
    });

    test('evaluateCompleteProteinMeals counts complete foods and complementary pairs', () {
      final now = DateTime(2026, 12, 19, 8, 30);
      final logs = [
        FoodLogEntry(
          id: '1',
          foodId: 'kerala_rice_puttu',
          foodName: 'Rice Puttu',
          servingLabel: '1 piece',
          mealSlot: MealSlot.breakfast,
          servings: 1,
          calories: 237,
          proteinG: 4.2,
          carbsG: 46,
          fatG: 4,
          loggedAt: now,
        ),
        FoodLogEntry(
          id: '2',
          foodId: 'kerala_kadala_curry',
          foodName: 'Kadala Curry',
          servingLabel: '1 cup',
          mealSlot: MealSlot.breakfast,
          servings: 1,
          calories: 216,
          proteinG: 9.8,
          carbsG: 28,
          fatG: 7.2,
          loggedAt: now,
        ),
        FoodLogEntry(
          id: '3',
          foodId: 'kerala_pazham_pori',
          foodName: 'Pazham Pori',
          servingLabel: '1 piece',
          mealSlot: MealSlot.snack,
          servings: 1,
          calories: 206,
          proteinG: 1.9,
          carbsG: 32,
          fatG: 7.8,
          loggedAt: now,
        ),
      ];
      final summary = HealthCalculators.evaluateCompleteProteinMeals(logs, {});
      expect(summary.totalLoggedMeals, 2);
      expect(summary.mealsWithCompleteProtein, 1); // breakfast Puttu+Kadala
      expect(summary.slotsMissingComplete, [MealSlot.snack]);
    });

    test('selectDailyTip respects user goal and restricts under-18 users to maintain/all', () {
      const tips = [
        DailyTip(id: 'l1', text: 'Lose tip', goal: 'lose', contextTag: 'food'),
        DailyTip(id: 'g1', text: 'Gain tip', goal: 'gain', contextTag: 'food'),
        DailyTip(id: 'm1', text: 'Maintain tip', goal: 'maintain', contextTag: 'food'),
      ];
      final teenTryingLose = makeProfile(age: 16, goal: GoalType.lose);
      final adultLose = makeProfile(age: 28, goal: GoalType.lose);

      final teenTip = HealthCalculators.selectDailyTip(
        tips: tips,
        profile: teenTryingLose,
        today: DateTime(2026, 12, 19),
      );
      expect(teenTip?.goal, isIn(['maintain', 'all']));

      final adultPoolTip = HealthCalculators.selectDailyTip(
        tips: [tips.first],
        profile: adultLose,
        today: DateTime(2026, 12, 19),
      );
      expect(adultPoolTip?.id, 'l1');
    });

    test('selectWarmupAndCooldown matches routine muscle groups', () {
      const all = [
        Exercise(
          id: 'wu_cardio',
          name: 'Light Cardio',
          category: WorkoutCategory.warmup,
          muscleGroup: MuscleGroup.fullBody,
          difficulty: DifficultyLevel.beginner,
          equipment: 'Body Only',
          defaultSets: 1,
          defaultReps: '2 min',
          restSeconds: 30,
          instructions: [],
        ),
        Exercise(
          id: 'wu_legs',
          name: 'Leg Swings',
          category: WorkoutCategory.warmup,
          muscleGroup: MuscleGroup.legs,
          targetMuscles: [MuscleGroup.legs],
          difficulty: DifficultyLevel.beginner,
          equipment: 'Body Only',
          defaultSets: 1,
          defaultReps: '10/leg',
          restSeconds: 30,
          instructions: [],
        ),
        Exercise(
          id: 'wu_chest',
          name: 'Arm Circles',
          category: WorkoutCategory.warmup,
          muscleGroup: MuscleGroup.shoulders,
          targetMuscles: [MuscleGroup.chest, MuscleGroup.shoulders],
          difficulty: DifficultyLevel.beginner,
          equipment: 'Body Only',
          defaultSets: 1,
          defaultReps: '30 s',
          restSeconds: 30,
          instructions: [],
        ),
        Exercise(
          id: 'cd_legs',
          name: 'Quad Stretch',
          category: WorkoutCategory.cooldown,
          muscleGroup: MuscleGroup.legs,
          targetMuscles: [MuscleGroup.legs],
          difficulty: DifficultyLevel.beginner,
          equipment: 'Body Only',
          defaultSets: 1,
          defaultReps: '25 s',
          restSeconds: 30,
          instructions: [],
        ),
        Exercise(
          id: 'cd_chest',
          name: 'Chest Stretch',
          category: WorkoutCategory.cooldown,
          muscleGroup: MuscleGroup.chest,
          targetMuscles: [MuscleGroup.chest],
          difficulty: DifficultyLevel.beginner,
          equipment: 'Body Only',
          defaultSets: 1,
          defaultReps: '25 s',
          restSeconds: 30,
          instructions: [],
        ),
      ];
      const legSquat = Exercise(
        id: 'squat',
        name: 'Back Squat',
        category: WorkoutCategory.gym,
        muscleGroup: MuscleGroup.legs,
        difficulty: DifficultyLevel.beginner,
        equipment: 'Barbell',
        defaultSets: 3,
        defaultReps: '8–10',
        restSeconds: 90,
        instructions: [],
      );

      final plan = HealthCalculators.selectWarmupAndCooldown(
        allExercises: all,
        routineExercises: const [legSquat],
      );
      expect(plan.warmups.any((e) => e.id == 'wu_legs'), isTrue);
      expect(plan.cooldowns.first.id, 'cd_legs');
    });
  });
}
