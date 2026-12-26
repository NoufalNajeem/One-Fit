import 'dart:io';

import 'package:fit_one/core/app_info.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/utils/food_quantity.dart';
import 'package:fit_one/core/utils/goal_weight.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/recomp_calculator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

UserProfile _p({
  GoalType goal = GoalType.lose,
  double w = 80,
  double h = 172,
  int age = 28,
  int adj = 0,
  GoalPace pace = GoalPace.moderate,
  double? goalKg,
  BiologicalSex sex = BiologicalSex.male,
}) => UserProfile(
  name: 'T',
  birthYear: DateTime.now().year - age,
  sex: sex,
  heightCm: h,
  weightKg: w,
  activityLevel: ActivityLevel.moderate,
  goalType: goal,
  goalPace: pace,
  calorieAdjustmentKcal: adj,
  goalWeightKg: goalKg,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('goal weight rules', () {
    test(
      'suggestions: down about 5 kg, never below a healthy BMI; up about 4 kg',
      () {
        expect(
          GoalWeight.suggest(goal: GoalType.lose, weightKg: 80, heightCm: 172),
          75,
        );
        // 55 kg at 172 cm is at the lowest healthy weight (BMI 18.6): any
        // lower is under BMI 18.5, so there is no suggestion, and the check
        // says losing is not advised.
        expect(
          GoalWeight.suggest(goal: GoalType.lose, weightKg: 55, heightCm: 172),
          isNull,
        );
        expect(
          GoalWeight.check(
            goal: GoalType.lose,
            currentKg: 55,
            goalKg: 54,
            heightCm: 172,
          ).error,
          contains('not advised'),
        );
        // A little above it: the suggestion stops at a healthy weight.
        final near = GoalWeight.suggest(
          goal: GoalType.lose,
          weightKg: 57,
          heightCm: 172,
        )!;
        expect(near, lessThan(57));
        expect(near, greaterThanOrEqualTo(GoalWeight.minHealthyKg(172)));
        expect(
          GoalWeight.suggest(goal: GoalType.gain, weightKg: 60, heightCm: 172),
          64,
        );
        expect(
          GoalWeight.suggest(
            goal: GoalType.maintain,
            weightKg: 70,
            heightCm: 172,
          ),
          isNull,
        );
      },
    );

    test('check blocks the wrong direction and an unsafe low weight', () {
      final lose = GoalWeight.check(
        goal: GoalType.lose,
        currentKg: 80,
        goalKg: 85,
        heightCm: 172,
      );
      expect(lose.isValid, isFalse);
      expect(lose.error, contains('below'));

      final tooLow = GoalWeight.check(
        goal: GoalType.lose,
        currentKg: 70,
        goalKg: 50,
        heightCm: 172,
      );
      expect(tooLow.isValid, isFalse);
      expect(tooLow.error, contains('18.5'));

      final gain = GoalWeight.check(
        goal: GoalType.gain,
        currentKg: 60,
        goalKg: 58,
        heightCm: 172,
      );
      expect(gain.isValid, isFalse);

      expect(
        GoalWeight.check(
          goal: GoalType.lose,
          currentKg: 80,
          goalKg: 72,
          heightCm: 172,
        ).isValid,
        isTrue,
      );
      expect(
        GoalWeight.check(
          goal: GoalType.gain,
          currentKg: 60,
          goalKg: 66,
          heightCm: 172,
        ).isValid,
        isTrue,
      );
    });

    test(
      'warns, but allows, a very long journey or a gain into overweight',
      () {
        final long = GoalWeight.check(
          goal: GoalType.lose,
          currentKg: 120,
          goalKg: 80,
          heightCm: 172,
        );
        expect(long.isValid, isTrue);
        expect(long.warning, isNotNull);
        final heavy = GoalWeight.check(
          goal: GoalType.gain,
          currentKg: 75,
          goalKg: 90,
          heightCm: 172,
        );
        expect(heavy.isValid, isTrue);
        expect(heavy.warning, isNotNull);
      },
    );

    test('timeline follows the pace; none for maintenance or when reached', () {
      // 5 kg at 500 kcal/day is about 0.45 kg a week -> 11 weeks.
      expect(
        GoalWeight.weeksToGoal(
          goal: GoalType.lose,
          currentKg: 80,
          goalKg: 75,
          pace: GoalPace.moderate,
        ),
        11,
      );
      expect(
        GoalWeight.weeksToGoal(
          goal: GoalType.lose,
          currentKg: 80,
          goalKg: 75,
          pace: GoalPace.mild,
        ),
        greaterThan(20),
      );
      expect(
        GoalWeight.weeksToGoal(
          goal: GoalType.maintain,
          currentKg: 80,
          goalKg: 75,
          pace: GoalPace.mild,
        ),
        isNull,
      );
      expect(
        GoalWeight.weeksToGoal(
          goal: GoalType.lose,
          currentKg: 75.1,
          goalKg: 75,
          pace: GoalPace.mild,
        ),
        isNull,
      );
    });

    test('reached and progress', () {
      expect(
        GoalWeight.reached(goal: GoalType.lose, currentKg: 75, goalKg: 75),
        isTrue,
      );
      expect(
        GoalWeight.reached(goal: GoalType.lose, currentKg: 76, goalKg: 75),
        isFalse,
      );
      expect(
        GoalWeight.reached(goal: GoalType.gain, currentKg: 66.2, goalKg: 66),
        isTrue,
      );
      expect(
        GoalWeight.reached(goal: GoalType.maintain, currentKg: 66, goalKg: 66),
        isFalse,
      );
      expect(
        GoalWeight.progress(startKg: 80, currentKg: 77.5, goalKg: 75),
        closeTo(0.5, 0.001),
      );
      expect(GoalWeight.progress(startKg: 80, currentKg: 82, goalKg: 75), 0);
      expect(GoalWeight.progress(startKg: 80, currentKg: 70, goalKg: 75), 1);
    });
  });

  group('weekly calorie tweak stays inside the safety limits', () {
    test('a tweak moves the target by exactly that amount when safe', () {
      final base = HealthCalculators.buildNutritionPlan(_p());
      final eat = HealthCalculators.buildNutritionPlan(_p(adj: 150));
      final less = HealthCalculators.buildNutritionPlan(_p(adj: -150));
      expect(eat.targetCalories, closeTo(base.targetCalories + 150, 0.5));
      expect(less.targetCalories, closeTo(base.targetCalories - 150, 0.5));
      expect(eat.calorieAdjustmentApplied, 150);
    });

    test('a cut can never go below the floor or 25% under maintenance', () {
      final plan = HealthCalculators.buildNutritionPlan(
        _p(adj: -400, pace: GoalPace.steady),
      );
      expect(plan.targetCalories, greaterThanOrEqualTo(plan.tdee * 0.75 - 0.5));
      expect(plan.targetCalories, greaterThanOrEqualTo(plan.bmr));
      expect(plan.targetCalories, greaterThanOrEqualTo(1500)); // male floor
    });

    test(
      'a cut cannot be tweaked above maintenance; a bulk cannot go below it',
      () {
        final cut = HealthCalculators.buildNutritionPlan(_p(adj: 400));
        expect(cut.targetCalories, lessThanOrEqualTo(cut.tdee + 0.5));
        final bulk = HealthCalculators.buildNutritionPlan(
          _p(goal: GoalType.gain, adj: -400),
        );
        expect(bulk.targetCalories, greaterThanOrEqualTo(bulk.tdee - 0.5));
      },
    );

    test('values beyond +/-400 are clamped; under-18s ignore the tweak', () {
      final big = HealthCalculators.buildNutritionPlan(
        _p(goal: GoalType.gain, adj: 2000),
      );
      final base = HealthCalculators.buildNutritionPlan(
        _p(goal: GoalType.gain),
      );
      expect(
        big.targetCalories - base.targetCalories,
        lessThanOrEqualTo(400.5),
      );
      final teen = HealthCalculators.buildNutritionPlan(_p(age: 16, adj: 300));
      expect(teen.targetCalories, closeTo(teen.tdee, 0.5));
      expect(teen.calorieAdjustmentApplied, 0);
    });

    test('changing the goal resets the tweak and fixes the goal weight', () {
      final withTweak = _p(adj: 200, goalKg: 75);
      final bulk = RecompCalculator.applyGoalToProfile(
        withTweak,
        BodyGoal.leanBulk,
      );
      expect(bulk.calorieAdjustmentKcal, 0);
      expect(
        bulk.goalWeightKg,
        greaterThan(bulk.weightKg),
      ); // direction matches
      final recomp = RecompCalculator.applyGoalToProfile(
        withTweak,
        BodyGoal.recomp,
      );
      expect(recomp.goalWeightKg, isNull);
      final cut = RecompCalculator.applyGoalToProfile(
        _p(goal: GoalType.maintain, w: 85),
        BodyGoal.cut,
      );
      expect(cut.goalWeightKg, lessThan(85));
    });
  });

  test('a new weigh-in recalculates calories, protein and water', () async {
    await FitStorage.init(inMemoryForTests: true);
    await FitStorage.resetForTests();
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await container
        .read(userProfileProvider.notifier)
        .updateProfile(
          _p(w: 90, goalKg: 80).copyWith(onboardingComplete: true),
        );
    final before = container.read(nutritionPlanProvider);

    await container
        .read(weightEntriesProvider.notifier)
        .logWeight(weightKg: 84);
    final after = container.read(nutritionPlanProvider);

    expect(container.read(userProfileProvider).weightKg, 84);
    expect(after.bmr, lessThan(before.bmr));
    expect(after.targetCalories, lessThan(before.targetCalories));
    expect(after.waterGoalMl, lessThanOrEqualTo(before.waterGoalMl));
  });

  group('food quantity', () {
    test('counts items from the serving label', () {
      final eggs = FoodQuantity.parseUnit('2 eggs (100 g)')!;
      expect((eggs.perServing, eggs.unit, eggs.step), (2.0, 'eggs', 1.0));
      final eggsMasala = FoodQuantity.parseUnit('2 eggs with masala (160 g)')!;
      expect(eggsMasala.unit, 'eggs');
      final piece = FoodQuantity.parseUnit('1 piece (90 g)')!;
      expect((piece.unit, piece.step), ('piece', 1.0));
      final cup = FoodQuantity.parseUnit('1 cup (180 g)')!;
      expect((cup.unit, cup.step), ('cup', 0.5));
      final ladle = FoodQuantity.parseUnit('1 ladle (140 g)')!;
      expect(ladle.step, 0.5);
    });

    test('reads the unit from brackets when the label starts with grams', () {
      final scoop = FoodQuantity.parseUnit('30 g (1 scoop)')!;
      expect((scoop.perServing, scoop.unit), (1.0, 'scoop'));
      final handful = FoodQuantity.parseUnit('30 g (1 handful)')!;
      expect(handful.step, 0.5);
      expect(
        FoodQuantity.parseUnit('100 g (2 large)'),
        isNull,
      ); // size, not a unit
      final eggs = FoodQuantity.parseUnit('2 large eggs (100 g)')!;
      expect((eggs.perServing, eggs.unit, eggs.step), (2.0, 'eggs', 1.0));
      expect(FoodQuantity.parseUnit('132 g (4 whites)')!.unit, 'whites');
    });

    test('weighed foods have no unit', () {
      expect(FoodQuantity.parseUnit('100 g'), isNull);
      expect(FoodQuantity.parseUnit('150 g'), isNull);
      expect(FoodQuantity.parseUnit('243 ml'), isNull);
    });

    test('weight to servings and number formatting', () {
      expect(FoodQuantity.servingsForGrams(200, 100), 2);
      expect(FoodQuantity.servingsForGrams(75, 150), 0.5);
      expect(FoodQuantity.servingsForGrams(0, 150), isNull);
      expect(FoodQuantity.servingsForGrams(100, 0), isNull);
      expect(FoodQuantity.servingsForGrams(1, 100), 0.05); // clamped
      expect(FoodQuantity.trim(1), '1');
      expect(FoodQuantity.trim(1.5), '1.5');
      expect(FoodQuantity.trim(0.7333), '0.73');
      expect(FoodQuantity.trim(150), '150');
    });
  });

  test('profile fields survive saving and loading', () {
    final saved = _p(
      goalKg: 74.5,
      adj: -100,
    ).copyWith(avatarFileName: 'avatar_1.jpg');
    final back = UserProfile.fromMap(saved.toMap());
    expect(back.goalWeightKg, 74.5);
    expect(back.calorieAdjustmentKcal, -100);
    expect(back.avatarFileName, 'avatar_1.jpg');
    // Old saved profiles without the new fields still load.
    final old = UserProfile.fromMap(
      {..._p().toMap()}..removeWhere(
        (k, _) => [
          'goalWeightKg',
          'calorieAdjustmentKcal',
          'avatarFileName',
        ].contains(k),
      ),
    );
    expect(old.goalWeightKg, isNull);
    expect(old.calorieAdjustmentKcal, 0);
    expect(old.avatarFileName, isNull);
    expect(back.copyWith(clearGoalWeight: true).goalWeightKg, isNull);
    expect(back.copyWith(clearAvatar: true).avatarFileName, isNull);
  });

  test('app version shown in Profile matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([\d.]+)\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec)!;
    expect(AppInfo.version, match.group(1));
    expect(AppInfo.author, 'Noufal Najeem');
  });
}
