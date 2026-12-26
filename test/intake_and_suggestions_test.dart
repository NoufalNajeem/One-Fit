import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:flutter_test/flutter_test.dart';

NutritionPlan _plan() {
  final profile = UserProfile(
    name: 'T',
    birthYear: DateTime.now().year - 28,
    sex: BiologicalSex.male,
    heightCm: 175,
    weightKg: 75,
    activityLevel: ActivityLevel.moderate,
    goalType: GoalType.maintain,
  );
  return HealthCalculators.buildNutritionPlan(profile);
}

void main() {
  final foods = (jsonDecode(
    File('assets/data/foods.json').readAsStringSync(),
  ) as List).whereType<Map>().map(FoodItem.fromMap).toList();

  group('over-limit check', () {
    final plan = _plan();

    test('within the plan reports nothing', () {
      final c = HealthCalculators.checkIntake(
        kcal: plan.targetCalories - 100,
        proteinG: plan.proteinGrams,
        carbsG: plan.carbsGrams - 5,
        fatG: plan.fatGrams - 5,
        plan: plan,
      );
      expect(c.message, isNull);
    });

    test('reports calories, carbs and fat that pass the target', () {
      final c = HealthCalculators.checkIntake(
        kcal: plan.targetCalories + 180,
        proteinG: plan.proteinGrams,
        carbsG: plan.carbsGrams + 20,
        fatG: plan.fatGrams + 14,
        plan: plan,
      );
      expect(c.kcalOver, closeTo(180, 0.01));
      expect(c.carbsOverG, closeTo(20, 0.01));
      expect(c.fatOverG, closeTo(14, 0.01));
      expect(
        c.message,
        '180 kcal, 20 g carbs and 14 g fat over today\'s target',
      );
    });

    test('a single item reads naturally', () {
      final c = HealthCalculators.checkIntake(
        kcal: plan.targetCalories + 60,
        proteinG: 0,
        carbsG: 0,
        fatG: 0,
        plan: plan,
      );
      expect(c.message, '60 kcal over today\'s target');
    });

    test('protein is only over once it passes the top of its range', () {
      final pastTarget = HealthCalculators.checkIntake(
        kcal: 0,
        proteinG: plan.proteinGrams + 5, // above target, below max
        carbsG: 0,
        fatG: 0,
        plan: plan,
      );
      expect(pastTarget.proteinOverMaxG, 0);
      expect(pastTarget.message, isNull);

      final pastMax = HealthCalculators.checkIntake(
        kcal: 0,
        proteinG: plan.proteinPlan.maxGrams + 30,
        carbsG: 0,
        fatG: 0,
        plan: plan,
      );
      expect(pastMax.proteinOverMaxG, closeTo(30, 0.01));
      expect(pastMax.message, contains('g protein'));
    });

    test('tiny overshoots are ignored', () {
      final c = HealthCalculators.checkIntake(
        kcal: plan.targetCalories + 3,
        proteinG: 0,
        carbsG: plan.carbsGrams + 0.5,
        fatG: plan.fatGrams + 0.5,
        plan: plan,
      );
      expect(c.message, isNull);
    });
  });

  group('protein suggestions', () {
    String names(List<FoodItem> l) =>
        l.map((f) => f.name.toLowerCase()).join(' | ');

    test(
      'big gap suggests everyday foods, not oily Kerala curries and fries',
      () {
        final picks = HealthCalculators.suggestProteinGapFoods(
          remainingProteinG: 120,
          foods: foods,
        );
        final text = names(picks);
        expect(picks.length, inInclusiveRange(3, 4));
        expect(text, contains('egg'));
        expect(text, contains('chicken breast'));
        expect(text, contains('whey'));
        expect(text, contains('paneer'));
        for (final bad in [
          'ularthiyathu',
          'varuthathu',
          'fry',
          'pollichathu',
          'roast',
        ]) {
          expect(text, isNot(contains(bad)));
        }
      },
    );

    test('order is stable: egg, chicken, whey, paneer, soya...', () {
      final picks = HealthCalculators.suggestProteinGapFoods(
        remainingProteinG: 120,
        foods: foods,
        limit: 6,
      );
      expect(
        picks
            .map((f) => f.name.split(',').first.toLowerCase())
            .take(5)
            .toList(),
        [
          'eggs',
          'chicken breast',
          'whey protein isolate powder',
          'paneer (fresh indian cheese)',
          'soya chunks',
        ],
      );
    });

    test('small gap avoids big overshoots', () {
      final picks = HealthCalculators.suggestProteinGapFoods(
        remainingProteinG: 8,
        foods: foods,
      );
      expect(picks, isNotEmpty);
      for (final f in picks) {
        expect(f.proteinG, lessThanOrEqualTo(8 + 10));
      }
    });

    test('nothing to suggest when the target is met', () {
      expect(
        HealthCalculators.suggestProteinGapFoods(
          remainingProteinG: 0.5,
          foods: foods,
        ),
        isEmpty,
      );
    });

    test('plain soya chunks exist and are marked complete protein', () {
      final soya = foods.firstWhere(
        (f) => f.name.startsWith('Soya chunks, dry'),
      );
      expect(soya.proteinG, greaterThan(14));
      expect(soya.isCompleteProtein, isTrue);
      expect(soya.aliases, contains('meal maker'));
    });

    test(
      'falls back to lean, non-oily foods if the catalog lacks the usual ones',
      () {
        final custom = [
          const FoodItem(
            id: 'a',
            name: 'Lean thing',
            category: 'x',
            servingLabel: '1',
            servingGrams: 100,
            calories: 150,
            proteinG: 25,
            carbsG: 2,
            fatG: 3,
            note: '',
          ),
          const FoodItem(
            id: 'b',
            name: 'Fried thing',
            category: 'x',
            servingLabel: '1',
            servingGrams: 100,
            calories: 450,
            proteinG: 20,
            carbsG: 20,
            fatG: 30,
            note: '',
            supportsOilLevel: true,
          ),
        ];
        final picks = HealthCalculators.suggestProteinGapFoods(
          remainingProteinG: 40,
          foods: custom,
        );
        expect(picks.map((f) => f.id), ['a']);
      },
    );
  });
}
