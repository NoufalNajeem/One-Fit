import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/diet_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/diet_planner.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/diet_test_data.dart';

UserProfile _profile({
  BiologicalSex sex = BiologicalSex.male,
  double w = 75,
  double h = 172,
  int age = 30,
  GoalType goal = GoalType.maintain,
  GoalPace pace = GoalPace.mild,
}) => UserProfile(
  name: 'T',
  birthYear: DateTime.now().year - age,
  sex: sex,
  heightCm: h,
  weightKg: w,
  activityLevel: ActivityLevel.moderate,
  goalType: goal,
  goalPace: pace,
);

DietTargets _targets(UserProfile p) =>
    DietTargets.fromPlan(HealthCalculators.buildNutritionPlan(p));

void main() {
  final catalog = loadDietCatalog();
  final byId = {for (final f in catalog) f.id: f};

  group('meal structure', () {
    test('slots and shares match the number of meals and add up to 1', () {
      for (final n in [3, 4, 5, 6]) {
        expect(DietPlanner.slotsFor(n), hasLength(n));
        expect(DietPlanner.kcalShares(n), hasLength(n));
        expect(
          DietPlanner.kcalShares(n).reduce((a, b) => a + b),
          closeTo(1, 1e-9),
        );
        expect(
          DietPlanner.proteinShares(n).reduce((a, b) => a + b),
          closeTo(1, 1e-9),
        );
        expect(DietPlanner.slotsFor(n).first, DietSlot.breakfast);
        expect(DietPlanner.slotsFor(n).contains(DietSlot.lunch), isTrue);
        expect(DietPlanner.slotsFor(n).contains(DietSlot.dinner), isTrue);
      }
      expect(DietPlanner.slotsFor(2), hasLength(3)); // clamped
      expect(DietPlanner.slotsFor(9), hasLength(6));
    });

    test('main meals carry more protein than snacks', () {
      final slots = DietPlanner.slotsFor(5);
      final shares = DietPlanner.proteinShares(5);
      final lunch = shares[slots.indexOf(DietSlot.lunch)];
      final snack = shares[slots.indexOf(DietSlot.midMorning)];
      expect(lunch, greaterThan(snack * 2));
    });

    test('fibre target is 14 g per 1000 kcal and never under 25 g', () {
      expect(DietPlanner.fiberTarget(1200), 25);
      expect(DietPlanner.fiberTarget(2000), 28);
      expect(DietPlanner.fiberTarget(3000), 42);
    });
  });

  group('goal and pace advice', () {
    test('underweight is advised to gain about 0.5 kg a week', () {
      final a = DietPlanner.adviceFor(_profile(w: 50, h: 175));
      expect(a.goal, GoalType.weightGain);
      expect(a.pace, GoalPace.moderate);
    });

    test(
      'healthy weight maintains; overweight loses slowly; obese loses at 0.5',
      () {
        expect(
          DietPlanner.adviceFor(_profile(w: 62, h: 172)).goal,
          GoalType.maintain,
        );
        final slight = DietPlanner.adviceFor(
          _profile(w: 70, h: 170),
        ); // BMI 24.2
        expect((slight.goal, slight.pace), (GoalType.lose, GoalPace.mild));
        final obese = DietPlanner.adviceFor(
          _profile(w: 95, h: 170),
        ); // BMI 32.9
        expect((obese.goal, obese.pace), (GoalType.lose, GoalPace.moderate));
      },
    );

    test(
      'never recommends the aggressive pace; under 18 stays on maintenance',
      () {
        for (final w in [45.0, 60.0, 72.0, 85.0, 110.0, 140.0]) {
          expect(
            DietPlanner.adviceFor(_profile(w: w)).pace,
            isNot(GoalPace.steady),
          );
        }
        expect(DietPlanner.safePaces, [GoalPace.mild, GoalPace.moderate]);
        expect(
          DietPlanner.adviceFor(_profile(age: 16, w: 90)).goal,
          GoalType.maintain,
        );
      },
    );
  });

  group('safety gate', () {
    test('kidney disease and eating disorders are blocked', () {
      for (final f in [HealthFlag.kidney, HealthFlag.eatingDisorder]) {
        final g = DietPlanner.gate({f}, age: 30);
        expect(g.blocked, isTrue, reason: f.name);
        expect(g.title, contains('doctor'));
      }
    });

    test('pregnancy and under 18 are maintenance-only', () {
      expect(
        DietPlanner.gate({HealthFlag.pregnantOrNursing}, age: 28).level,
        GateLevel.restricted,
      );
      expect(DietPlanner.gate({}, age: 16).level, GateLevel.restricted);
    });

    test('common conditions get specific advice and a doctor check', () {
      final g = DietPlanner.gate({
        HealthFlag.diabetes,
        HealthFlag.bloodPressure,
      }, age: 40);
      expect(g.level, GateLevel.caution);
      expect(g.notes.length, 2);
      expect(g.notes.join(' '), contains('doctor'));
      expect(DietPlanner.gate({}, age: 40).level, GateLevel.ok);
      expect(DietPlanner.gate({}, age: 65).level, GateLevel.caution);
    });
  });

  group('food filtering', () {
    test('eating patterns include the ones below them', () {
      expect(DietPattern.nonveg.allows(DietPattern.vegan), isTrue);
      expect(DietPattern.vegan.allows(DietPattern.veg), isFalse);
      expect(DietPattern.veg.allows(DietPattern.egg), isFalse);
      expect(DietPattern.egg.allows(DietPattern.egg), isTrue);
    });

    test('a vegan can never be offered meat, fish, egg or dairy', () {
      const prefs = DietPreferences(pattern: DietPattern.vegan);
      final ok = DietPlanner.options(catalog: catalog, prefs: prefs);
      expect(ok, isNotEmpty);
      for (final f in ok) {
        final n = f.food.name.toLowerCase();
        final noPlantMilk = n.replaceAll(RegExp(r'(almond|oat|soy) milk'), '');
        expect(
          RegExp(
            r'chicken|beef|\beggs?\b|fish|meen|curd|milk|paneer|yogurt|whey|cheese|salmon|tuna|shrimp',
          ).hasMatch(noPlantMilk),
          isFalse,
          reason: n,
        );
      }
    });

    test('allergen avoidance removes the right foods', () {
      List<String> names(Set<DietAvoid> avoid) => DietPlanner.options(
        catalog: catalog,
        prefs: DietPreferences(avoid: avoid),
      ).map((f) => f.food.name.toLowerCase()).toList();

      expect(
        names({DietAvoid.gluten}).where((n) => n.contains('chapati')),
        isEmpty,
      );
      expect(
        names({DietAvoid.nuts})
            .where((n) => RegExp(r'almond|cashew|peanut|walnut').hasMatch(n)),
        isEmpty,
      );
      expect(
        names({DietAvoid.dairy}).where(
          (n) => RegExp(
            r'milk, (nonfat|reduced|whole)|curd|paneer|yogurt|whey|payasam',
          ).hasMatch(n),
        ),
        isEmpty,
      );
      expect(
        names({DietAvoid.soy})
            .where((n) => RegExp(r'tofu|soya|edamame|soy milk').hasMatch(n)),
        isEmpty,
      );
      expect(
        names(
          {DietAvoid.seafood},
        ).where((n) => RegExp(r'meen|fish|tuna|shrimp|salmon|cod').hasMatch(n)),
        isEmpty,
      );
      expect(names({DietAvoid.beef}).where((n) => n.contains('beef')), isEmpty);
      expect(
        names({DietAvoid.egg}).where((n) => RegExp(r'\beggs?\b').hasMatch(n)),
        isEmpty,
      );
    });

    test('almond milk counts as a nut', () {
      final almond = catalog.firstWhere(
        (f) => f.food.name.toLowerCase().startsWith('almond milk'),
      );
      expect(almond.entry.allergens, contains('nuts'));
    });

    test('every catalogue entry points at a real food with sane data', () {
      final foods = (jsonDecode(
        File('assets/data/foods.json').readAsStringSync(),
      ) as List).map((m) => (m as Map)['id']).toSet();
      final raw = (jsonDecode(
        File('assets/data/diet_catalog.json').readAsStringSync(),
      ) as List);
      for (final m in raw.cast<Map>()) {
        expect(foods, contains(m['id']));
        expect(m['meals'], isNotEmpty, reason: '${m['id']}');
        expect((m['max'] as num) > 0, isTrue);
      }
      expect(catalog.length, raw.length);
    });

    test(
      'even with many foods avoided there is always a way to build every meal',
      () {
        const prefs = DietPreferences(
          pattern: DietPattern.vegan,
          avoid: {
            DietAvoid.dairy,
            DietAvoid.nuts,
            DietAvoid.gluten,
            DietAvoid.soy,
          },
        );
        for (final role in [DietRole.carb, DietRole.protein, DietRole.veg]) {
          for (final meal in ['lunch', 'dinner']) {
            final c = DietPlanner.options(
              catalog: catalog,
              prefs: prefs,
              roles: {role},
              mealType: meal,
              includeLimited: false,
            );
            expect(c.length, greaterThanOrEqualTo(3), reason: '$role at $meal');
          }
        }
      },
    );
  });

  group('built plans', () {
    final profiles = <String, UserProfile>{
      'small woman cutting': _profile(
        sex: BiologicalSex.female,
        w: 55,
        h: 158,
        age: 32,
        goal: GoalType.lose,
      ),
      'average man': _profile(),
      'big man cutting': _profile(
        w: 98,
        h: 178,
        goal: GoalType.lose,
        pace: GoalPace.moderate,
      ),
      'lifter bulking': _profile(w: 80, h: 180, age: 24, goal: GoalType.gain),
    };
    final avoids = <Set<DietAvoid>>[
      {},
      {DietAvoid.dairy},
      {DietAvoid.gluten, DietAvoid.nuts},
      {DietAvoid.soy, DietAvoid.seafood, DietAvoid.beef},
    ];

    test('every combination lands near the targets and respects every choice', () {
      var builds = 0;
      for (final e in profiles.entries) {
        final t = _targets(e.value);
        for (final pattern in DietPattern.values) {
          for (final meals in [3, 4, 5, 6]) {
            for (final avoid in avoids) {
              final prefs = DietPreferences(
                mealsPerDay: meals,
                pattern: pattern,
                avoid: avoid,
              );
              final plan = DietPlanner.build(
                targets: t,
                prefs: prefs,
                catalog: catalog,
              );
              builds++;
              final tag =
                  '${e.key}/${pattern.name}/$meals/${avoid.map((a) => a.name)}';
              final tot = DietPlanner.planTotals(plan, byId);

              expect(plan.meals, hasLength(meals), reason: tag);
              expect(
                tot.kcal,
                inInclusiveRange(t.kcal * 0.9, t.kcal * 1.1),
                reason: '$tag kcal ${tot.kcal.round()} vs ${t.kcal.round()}',
              );
              // Egg and non-veg plans must land within about 70% or better of the
              // protein target even in the hardest corner (a small woman on a
              // 1,600 kcal cut, avoiding soy, fish and beef).
              // Vegetarian and vegan plans may fall further short when the
              // target is about a quarter of calories and foods are restricted:
              // the app then shows the gap and suggests fixes instead.
              final plantOnlyNoSoy =
                  pattern == DietPattern.vegan || pattern == DietPattern.veg;
              expect(
                tot.protein,
                greaterThanOrEqualTo(
                  t.protein * (plantOnlyNoSoy ? 0.55 : 0.70),
                ),
                reason:
                    '$tag protein ${tot.protein.round()} vs ${t.protein.round()}',
              );

              for (final m in plan.meals) {
                expect(m.items, isNotEmpty, reason: '$tag ${m.slot.name}');
                if (!m.slot.isSnack) {
                  expect(
                    DietPlanner.mealTotals(m, byId).protein,
                    greaterThanOrEqualTo(plantOnlyNoSoy ? 5 : 10),
                    reason: '$tag ${m.slot.name}',
                  );
                }
                for (final i in m.items) {
                  final f = byId[i.foodId]!;
                  expect(
                    DietPlanner.allowed(f, prefs),
                    isTrue,
                    reason: '$tag ${f.food.name}',
                  );
                  expect(
                    f.entry.limit,
                    isFalse,
                    reason: '$tag picked an occasional food: ${f.food.name}',
                  );
                  expect(
                    i.servings * 2,
                    (i.servings * 2).roundToDouble(),
                    reason: 'half servings only',
                  );
                  expect(
                    i.servings,
                    inInclusiveRange(0.5, f.entry.max * 1.4),
                    reason: '$tag ${f.food.name}',
                  );
                }
              }
              // Variety: no food repeats within the day.
              final ids = plan.meals
                  .expand((m) => m.items.map((i) => i.foodId))
                  .toList();
              expect(
                ids.length,
                ids.toSet().length,
                reason: '$tag repeats a food',
              );
            }
          }
        }
      }
      expect(builds, 4 * 4 * 4 * 4);
    });

    test('plans are made of everyday foods: rice, chapati, egg, chicken, fish, paneer, dal, milk, banana', () {
      final t = _targets(_profile());
      for (final pattern in DietPattern.values) {
        for (final variant in [0, 1, 2, 3]) {
          final plan = DietPlanner.build(
            targets: t,
            prefs: DietPreferences(mealsPerDay: 5, pattern: pattern),
            catalog: catalog,
            variant: variant,
          );
          final items = plan.meals
              .expand((m) => m.items)
              .map((i) => byId[i.foodId]!)
              .toList();
          final common = items.where((f) => f.entry.common).length;
          expect(
            common / items.length,
            greaterThanOrEqualTo(0.9),
            reason:
                '${pattern.name} v$variant uses unusual foods: '
                '${items.where((f) => !f.entry.common).map((f) => f.food.name)}',
          );
        }
      }
    });

    test(
      'the foods people actually name are all treated as everyday foods',
      () {
        bool common(String startsWith) => catalog.any(
          (f) =>
              f.food.name.toLowerCase().startsWith(startsWith.toLowerCase()) &&
              f.entry.common,
        );
        for (final name in [
          'Kerala Matta',
          'White Rice',
          'Whole Wheat Chapati',
          'Kerala Dosa',
          'Idli',
          'Appam',
          'Rice Puttu',
          'Eggs, whole',
          'Chicken breast',
          'Nadan Chicken Curry',
          'Meen Curry',
          'Kerala Beef Curry',
          'Soya chunks',
          'Tofu',
          'Paneer',
          'Greek yogurt',
          'Homemade Curd',
          'Parippu Curry',
          'Cherupayar',
          'Peanuts',
          'Peanut butter',
          'Milk, whole',
          'Milk, nonfat',
          'Banana',
          'Apple',
          'Orange',
          'Papaya',
        ]) {
          expect(common(name), isTrue, reason: name);
        }
        // Unusual foods are not.
        for (final name in [
          'Barley',
          'Quinoa',
          'Bulgur',
          'Tempeh',
          'Kale',
          'Arugula',
          'Artichoke',
          'Macadamia',
        ]) {
          final f = catalog.where((f) => f.food.name.startsWith(name));
          expect(f.every((x) => !x.entry.common), isTrue, reason: name);
        }
      },
    );

    test('a typical lunch and dinner is rice or chapati with a protein and vegetables', () {
      final t = _targets(_profile());
      final plan = DietPlanner.build(
        targets: t,
        prefs: const DietPreferences(mealsPerDay: 4),
        catalog: catalog,
      );
      for (final slot in [DietSlot.lunch, DietSlot.dinner]) {
        final foods = plan.meals
            .firstWhere((m) => m.slot == slot)
            .items
            .map((i) => byId[i.foodId]!)
            .toList();
        expect(
          foods.any((f) => f.role == DietRole.carb),
          isTrue,
          reason: '${slot.name} carb',
        );
        expect(
          foods.any((f) => f.role == DietRole.protein),
          isTrue,
          reason: '${slot.name} protein',
        );
        expect(
          foods.where((f) => f.role == DietRole.veg).length,
          greaterThanOrEqualTo(1),
          reason: '${slot.name} veg',
        );
      }
    });

    test('is deterministic, and a new variant gives a different day', () {
      final t = _targets(_profile());
      const prefs = DietPreferences(mealsPerDay: 4);
      final a = DietPlanner.build(targets: t, prefs: prefs, catalog: catalog);
      final b = DietPlanner.build(targets: t, prefs: prefs, catalog: catalog);
      expect(
        jsonEncode(a.toMap()..remove('createdAt')),
        jsonEncode(b.toMap()..remove('createdAt')),
      );
      final c = DietPlanner.build(
        targets: t,
        prefs: prefs,
        catalog: catalog,
        variant: 1,
      );
      final idsA = a.meals.expand((m) => m.items.map((i) => i.foodId)).toSet();
      final idsC = c.meals.expand((m) => m.items.map((i) => i.foodId)).toSet();
      expect(idsA, isNot(idsC));
    });

    test('Kerala food is preferred for breakfast when asked', () {
      final t = _targets(_profile());
      final plan = DietPlanner.build(
        targets: t,
        prefs: const DietPreferences(),
        catalog: catalog,
      );
      final breakfast = plan.meals.first.items
          .map((i) => byId[i.foodId]!)
          .toList();
      expect(
        breakfast.any(
          (f) => f.food.cuisine == 'kerala' || f.food.category == 'Kerala',
        ),
        isTrue,
      );
    });

    test('the foods a person picks are used', () {
      final t = _targets(_profile());
      final fish = catalog.firstWhere(
        (f) => f.food.name.startsWith('Meen Curry'),
      );
      final oats = catalog.firstWhere(
        (f) => f.food.name.startsWith('Oats, rolled'),
      );
      final prefs = DietPreferences(favouriteIds: [fish.id, oats.id]);
      final plan = DietPlanner.build(
        targets: t,
        prefs: prefs,
        catalog: catalog,
      );
      final all = plan.meals
          .expand((m) => m.items.map((i) => i.foodId))
          .toSet();
      expect(all, contains(fish.id));
      expect(all, contains(oats.id));
      // Oats are a breakfast food, so that is where they should land.
      expect(plan.meals.first.items.map((i) => i.foodId), contains(oats.id));
    });

    test('a high-calorie bulk is reached without absurd portions', () {
      final t = DietTargets(
        kcal: 3200,
        protein: 150,
        carbs: 400,
        fat: 90,
        fiber: 45,
      );
      final plan = DietPlanner.build(
        targets: t,
        prefs: const DietPreferences(mealsPerDay: 5),
        catalog: catalog,
      );
      final tot = DietPlanner.planTotals(plan, byId);
      expect(tot.kcal, inInclusiveRange(3200 * 0.88, 3200 * 1.1));
      for (final m in plan.meals) {
        for (final i in m.items) {
          expect(
            i.servings,
            lessThanOrEqualTo(byId[i.foodId]!.entry.max * 1.4),
          );
        }
      }
    });
  });

  group('editing a plan', () {
    final t = _targets(_profile());
    final plan = DietPlanner.build(
      targets: t,
      prefs: const DietPreferences(mealsPerDay: 4),
      catalog: catalog,
    );
    final lunch = plan.meals.firstWhere((m) => m.slot == DietSlot.lunch);

    test('change portion, remove and add', () {
      final first = lunch.items.first.foodId;
      final more = DietPlanner.withServings(plan, DietSlot.lunch, first, 3);
      expect(
        more.meals
            .firstWhere((m) => m.slot == DietSlot.lunch)
            .items
            .first
            .servings,
        3,
      );

      final fewer = DietPlanner.withoutItem(plan, DietSlot.lunch, first);
      expect(
        fewer.meals.firstWhere((m) => m.slot == DietSlot.lunch).items.length,
        lunch.items.length - 1,
      );

      final apple = catalog.firstWhere((f) => f.food.name.startsWith('Apple'));
      final added = DietPlanner.withItem(
        plan,
        DietSlot.lunch,
        PlannedFood(foodId: apple.id, servings: 1),
      );
      expect(
        added.meals
            .firstWhere((m) => m.slot == DietSlot.lunch)
            .items
            .last
            .foodId,
        apple.id,
      );
      // Adding the same food again merges into one row.
      final twice = DietPlanner.withItem(
        added,
        DietSlot.lunch,
        PlannedFood(foodId: apple.id, servings: 1),
      );
      final row = twice.meals
          .firstWhere((m) => m.slot == DietSlot.lunch)
          .items
          .where((i) => i.foodId == apple.id);
      expect(row, hasLength(1));
      expect(row.single.servings, 2);
    });

    test('swapping keeps the calories about the same', () {
      final item = lunch.items.firstWhere(
        (i) => byId[i.foodId]!.role == DietRole.protein,
      );
      final old = byId[item.foodId]!;
      final replacement = catalog.firstWhere(
        (f) =>
            f.role == DietRole.protein &&
            f.id != old.id &&
            f.entry.pattern == DietPattern.vegan &&
            f.entry.meals.contains('lunch'),
      );
      final swapped = DietPlanner.swap(
        plan,
        DietSlot.lunch,
        old.id,
        replacement,
        byId,
      );
      final row = swapped.meals
          .firstWhere((m) => m.slot == DietSlot.lunch)
          .items
          .firstWhere((i) => i.foodId == replacement.id);
      final before = old.food.calories * item.servings;
      final after = replacement.food.calories * row.servings;
      expect(
        (after - before).abs(),
        lessThanOrEqualTo(replacement.food.calories * 0.5 + 1),
      );
    });

    test('shuffling a meal changes it and keeps the day balanced', () {
      final shuffled = DietPlanner.shuffleMeal(
        plan: plan,
        slot: DietSlot.dinner,
        targets: t,
        catalog: catalog,
      );
      expect(shuffled.variant, plan.variant + 1);
      final before = plan.meals
          .firstWhere((m) => m.slot == DietSlot.dinner)
          .items
          .map((i) => i.foodId)
          .toSet();
      final after = shuffled.meals
          .firstWhere((m) => m.slot == DietSlot.dinner)
          .items
          .map((i) => i.foodId)
          .toSet();
      expect(after, isNot(before));
      final tot = DietPlanner.planTotals(shuffled, byId);
      expect(tot.kcal, inInclusiveRange(t.kcal * 0.9, t.kcal * 1.1));
      // Other meals are untouched.
      for (final slot in [DietSlot.breakfast, DietSlot.lunch]) {
        expect(
          shuffled.meals
              .firstWhere((m) => m.slot == slot)
              .items
              .map((i) => i.foodId)
              .toList(),
          plan.meals
              .firstWhere((m) => m.slot == slot)
              .items
              .map((i) => i.foodId)
              .toList(),
        );
      }
    });

    test('rebalancing after the targets change scales portions', () {
      final bigger = DietTargets(
        kcal: t.kcal * 1.2,
        protein: t.protein * 1.2,
        carbs: t.carbs * 1.2,
        fat: t.fat * 1.2,
        fiber: t.fiber,
      );
      final tuned = DietPlanner.tune(plan, bigger, byId);
      expect(
        DietPlanner.planTotals(tuned, byId).kcal,
        greaterThan(DietPlanner.planTotals(plan, byId).kcal),
      );
      final smaller = DietTargets(
        kcal: t.kcal * 0.8,
        protein: t.protein * 0.8,
        carbs: t.carbs * 0.8,
        fat: t.fat * 0.8,
        fiber: t.fiber,
      );
      final shrunk = DietPlanner.tune(plan, smaller, byId);
      expect(
        DietPlanner.planTotals(shrunk, byId).kcal,
        lessThan(DietPlanner.planTotals(plan, byId).kcal),
      );
    });
  });

  group('gaps, balance and saving', () {
    test('suggestions fit the gap, the diet and the allergies', () {
      const prefs = DietPreferences(
        pattern: DietPattern.vegan,
        avoid: {DietAvoid.soy},
      );
      final s = DietPlanner.suggest(
        nutrient: DietNutrient.protein,
        catalog: catalog,
        prefs: prefs,
      );
      expect(s, isNotEmpty);
      expect(s.length, lessThanOrEqualTo(4));
      for (final f in s) {
        expect(f.food.proteinG, greaterThanOrEqualTo(8));
        expect(DietPlanner.allowed(f, prefs), isTrue);
        expect(f.entry.limit, isFalse);
      }
      final fibre = DietPlanner.suggest(
        nutrient: DietNutrient.fiber,
        catalog: catalog,
        prefs: const DietPreferences(),
      );
      expect(fibre.every((f) => f.food.fiberG >= 3), isTrue);
      final fat = DietPlanner.suggest(
        nutrient: DietNutrient.fat,
        catalog: catalog,
        prefs: const DietPreferences(avoid: {DietAvoid.nuts}),
      );
      expect(fat.every((f) => !f.entry.allergens.contains('nuts')), isTrue);
    });

    test('balance check passes a built plan and flags a missing group', () {
      final t = _targets(_profile());
      final plan = DietPlanner.build(
        targets: t,
        prefs: const DietPreferences(mealsPerDay: 4),
        catalog: catalog,
      );
      final ok = DietPlanner.balance(plan: plan, byId: byId, targets: t);
      expect(
        ok.where((b) => b.ok).length,
        greaterThanOrEqualTo(5),
        reason: ok.where((b) => !b.ok).map((b) => b.label).join(', '),
      );

      // Remove every vegetable: that item must turn red with a hint.
      var stripped = plan;
      for (final m in plan.meals) {
        for (final i in m.items) {
          if (byId[i.foodId]!.role == DietRole.veg) {
            stripped = DietPlanner.withoutItem(stripped, m.slot, i.foodId);
          }
        }
      }
      final bad = DietPlanner.balance(plan: stripped, byId: byId, targets: t);
      final veg = bad.firstWhere((b) => b.label.startsWith('Vegetables'));
      expect(veg.ok, isFalse);
      expect(veg.hint, isNotEmpty);
    });

    test('a plan and its choices survive saving and loading', () {
      final t = _targets(_profile());
      final prefs = DietPreferences(
        mealsPerDay: 5,
        pattern: DietPattern.egg,
        avoid: {DietAvoid.nuts, DietAvoid.soy},
        favouriteIds: [catalog.first.id],
        healthFlags: {HealthFlag.diabetes},
        acknowledgedDisclaimer: true,
      );
      final plan = DietPlanner.build(
        targets: t,
        prefs: prefs,
        catalog: catalog,
        variant: 3,
      );
      final back = DietPlan.fromMap(
        jsonDecode(jsonEncode(plan.toMap())) as Map,
      );
      expect(back.preferences.mealsPerDay, 5);
      expect(back.preferences.pattern, DietPattern.egg);
      expect(back.preferences.avoid, {DietAvoid.nuts, DietAvoid.soy});
      expect(back.preferences.healthFlags, {HealthFlag.diabetes});
      expect(back.preferences.acknowledgedDisclaimer, isTrue);
      expect(back.variant, 3);
      expect(jsonEncode(back.toMap()), jsonEncode(plan.toMap()));
    });
  });
}
