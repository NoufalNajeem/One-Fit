import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/diet_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/providers/cycle_provider.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/chart_axis.dart';
import 'package:fit_one/core/utils/coach_engine.dart';
import 'package:fit_one/core/utils/diet_compatibility.dart';
import 'package:fit_one/core/utils/everyday_protein.dart';
import 'package:fit_one/core/utils/food_search.dart';
import 'package:fit_one/core/utils/goal_weight.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/profile_edit.dart';
import 'package:fit_one/features/nutrition/food_type_dialog.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:fit_one/features/shell/app_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Round 42: Lose fat and Gain weight goals, the simpler calculator,
/// everyday protein from Kai, veg or non-veg, matching recent foods.
void main() {
  late List<FoodItem> foods;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    foods = (jsonDecode(
      File('assets/data/foods.json').readAsStringSync(),
    ) as List).cast<Map>().map(FoodItem.fromMap).toList();
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  UserProfile person({
    GoalType goal = GoalType.maintain,
    GoalPace pace = GoalPace.moderate,
    double w = 70,
    double h = 172,
    BiologicalSex sex = BiologicalSex.male,
  }) => UserProfile.initial().copyWith(
    name: 'Arun',
    sex: sex,
    birthYear: 1996,
    weightKg: w,
    heightCm: h,
    goalType: goal,
    goalPace: pace,
    activityLevel: ActivityLevel.moderate,
    onboardingComplete: true,
  );

  group('goals', () {
    test('five goals: which way they go and which paces they offer', () {
      expect(GoalType.values.map((g) => g.short), [
        'Lose weight',
        'Lose fat',
        'Maintain',
        'Gain muscle',
        'Gain weight',
      ]);
      expect(GoalType.fatLoss.losing, isTrue);
      expect(GoalType.weightGain.gaining, isTrue);
      expect(GoalType.fatLoss.lifting && GoalType.gain.lifting, isTrue);
      expect(GoalType.weightGain.lifting, isFalse);
      expect(GoalPace.optionsFor(GoalType.fatLoss), [
        GoalPace.mild,
        GoalPace.moderate,
      ]);
      expect(GoalPace.optionsFor(GoalType.weightGain), GoalPace.values);
      expect(
        GoalPace.fitFor(GoalType.fatLoss, GoalPace.steady),
        GoalPace.moderate,
      );
      expect(GoalPace.steady.kcalFor(GoalType.weightGain), 750);
      expect(GoalPace.steady.kcalFor(GoalType.gain), 500);
      expect(GoalPace.steady.labelFor(GoalType.weightGain), contains('+0.75'));
      // Older saved profiles keep working.
      final back = UserProfile.fromMap(
        person(goal: GoalType.weightGain).toMap(),
      );
      expect(back.goalType, GoalType.weightGain);
    });

    test(
      'Lose fat: smaller deficit (20% cap) and more protein than Lose weight',
      () {
        final lose = HealthCalculators.buildNutritionPlan(
          person(goal: GoalType.lose, pace: GoalPace.steady, w: 60, h: 160),
        );
        final fat = HealthCalculators.buildNutritionPlan(
          person(
            goal: GoalType.fatLoss,
            pace: GoalPace.moderate,
            w: 60,
            h: 160,
          ),
        );
        expect(fat.targetCalories, greaterThanOrEqualTo(fat.tdee * 0.80 - 0.5));
        expect(lose.targetCalories, lessThan(fat.targetCalories));
        expect(
          fat.proteinPlan.factorUsed,
          greaterThan(lose.proteinPlan.factorUsed),
        );
        expect(fat.proteinPlan.reason, contains('strength training'));
      },
    );

    test('Gain weight: up to +750 kcal, more fat, moderate protein', () {
      final p = person(goal: GoalType.weightGain, pace: GoalPace.steady, w: 52);
      final plan = HealthCalculators.buildNutritionPlan(p);
      expect(plan.targetCalories, closeTo(plan.tdee + 750, 0.5));
      expect(plan.fatGrams * 9, closeTo(plan.targetCalories * 0.30, 1));
      expect(plan.proteinPlan.factorUsed, 1.6);
      final muscle = HealthCalculators.buildNutritionPlan(
        person(goal: GoalType.gain, pace: GoalPace.steady, w: 52),
      );
      expect(muscle.targetCalories, closeTo(muscle.tdee + 500, 0.5));
    });

    test('goal weights point the right way for the new goals', () {
      final fat = GoalWeight.suggest(
        goal: GoalType.fatLoss,
        weightKg: 80,
        heightCm: 175,
      )!;
      expect(fat, 77);
      final under = GoalWeight.suggest(
        goal: GoalType.weightGain,
        weightKg: 50,
        heightCm: 175,
      )!;
      expect(under, greaterThanOrEqualTo(60)); // about BMI 20
      expect(
        GoalWeight.check(
          goal: GoalType.weightGain,
          currentKg: 50,
          goalKg: 49,
          heightCm: 175,
        ).error,
        isNotNull,
      );
      expect(
        GoalWeight.check(
          goal: GoalType.weightGain,
          currentKg: 85,
          goalKg: 88,
          heightCm: 172,
        ).warning,
        contains('Gain muscle'),
      );
      expect(
        GoalWeight.reached(goal: GoalType.fatLoss, currentKg: 75, goalKg: 76),
        isTrue,
      );
    });

    test(
      'Lose fat and Gain muscle set the Recomp goal; the others clear it',
      () {
        final base = person();
        expect(
          ProfileEdit.normalise(
            base,
            base.copyWith(goalType: GoalType.fatLoss),
          ).bodyGoal,
          BodyGoal.cut,
        );
        final gain = ProfileEdit.normalise(
          base,
          base.copyWith(goalType: GoalType.weightGain),
        );
        expect(gain.bodyGoal, isNull);
        expect(gain.goalWeightKg, greaterThan(base.weightKg));
      },
    );
  });

  group('everyday protein', () {
    List<String> ids(List<FoodItem> l) => [for (final f in l) f.id];

    test('every listed food exists in the food list', () {
      final known = {for (final f in foods) f.id};
      for (final p in EverydayProteins.all) {
        expect(known, contains(p.foodId), reason: p.label);
      }
    });

    test('losing: lean picks, one per kind', () {
      final picks = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.fatLoss,
        kcalLeft: 2000,
        count: 8,
      );
      expect(picks.first.proteinG / picks.first.calories, greaterThan(0.15));
      final groups = picks
          .map(
            (f) =>
                EverydayProteins.all.firstWhere((p) => p.foodId == f.id).group,
          )
          .toList();
      expect(groups.toSet().length, groups.length);
    });

    test('Gain weight prefers filling foods', () {
      final lean = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.lose,
        kcalLeft: 2000,
      );
      final dense = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.weightGain,
        kcalLeft: 2000,
      );
      double avg(List<FoodItem> l) =>
          l.fold<double>(0, (s, f) => s + f.calories) / l.length;
      expect(avg(dense), greaterThan(avg(lean)));
    });

    test('vegetarian, vegan and foods avoided are respected', () {
      final veg = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.gain,
        kcalLeft: 2000,
        pattern: DietPattern.veg,
        count: 8,
      );
      for (final f in veg) {
        expect(
          DietPattern.veg.allows(DietCompatibility.inferPattern(f)),
          isTrue,
          reason: f.name,
        );
      }
      expect(ids(veg), isNot(contains('chicken_breast_grilled')));
      final vegan = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.gain,
        kcalLeft: 2000,
        pattern: DietPattern.vegan,
        count: 8,
      );
      expect(ids(vegan), isNot(contains('paneer_fresh')));
      expect(ids(vegan), contains('soya_chunks_dry'));
      final noSoy = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.gain,
        kcalLeft: 2000,
        pattern: DietPattern.vegan,
        avoid: {DietAvoid.soy},
        count: 8,
      );
      expect(
        ids(noSoy).any((id) => id.contains('soya') || id.contains('tofu')),
        isFalse,
      );
      // Nothing bigger than what is left today.
      final small = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.gain,
        kcalLeft: 120,
        count: 8,
      );
      expect(small.every((f) => f.calories <= 120), isTrue);
    });
  });

  group('Kai: what should I eat?', () {
    CoachData data(DietPattern pattern, List<FoodItem> suggestions) =>
        CoachData(
          name: 'Arun',
          now: DateTime(2026, 12, 25, 13),
          goal: GoalType.gain,
          kcalTarget: 2400,
          proteinTarget: 140,
          carbsTarget: 280,
          fatTarget: 70,
          kcalEaten: 600,
          proteinEaten: 30,
          carbsEaten: 80,
          fatEaten: 20,
          foodLogs: const [],
          waterMl: 1000,
          waterGoalMl: 2500,
          steps: 3000,
          stepGoal: 8000,
          stepSource: 'phone',
          activeMinutes: 10,
          burnedKcal: 100,
          foods: foods,
          suggestions: suggestions,
          foodPattern: pattern,
        );

    test('non-veg: a non-veg list and a veg list, from everyday foods', () {
      final picks = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.gain,
        kcalLeft: 1800,
        count: 8,
      );
      final r = CoachEngine.answer(
        'What should I eat?',
        data(DietPattern.nonveg, picks),
      );
      expect(r.text, contains('Non-veg'));
      expect(r.text, contains('Veg:'));
      expect(
        r.text,
        anyOf(
          contains('chicken'),
          contains('egg'),
          contains('beef'),
          contains('Fish'),
          contains('Sardines'),
        ),
      );
      expect(
        r.text,
        anyOf(
          contains('Paneer'),
          contains('Soya'),
          contains('Whey'),
          contains('yogurt'),
        ),
      );
    });

    test('vegetarian: one list, nothing non-veg', () {
      final picks = EverydayProteins.pick(
        foods: foods,
        goal: GoalType.gain,
        kcalLeft: 1800,
        pattern: DietPattern.veg,
        count: 8,
      );
      final r = CoachEngine.answer(
        'What should I eat?',
        data(DietPattern.veg, picks),
      );
      expect(r.text, contains('Vegetarian foods that fit'));
      expect(r.text, isNot(contains('Non-veg')));
      expect(r.text.toLowerCase(), isNot(contains('chicken')));
    });

    test('"high protein foods" follows the food type too', () {
      final r = CoachEngine.answer(
        'high protein foods',
        data(DietPattern.veg, const []),
      );
      for (final line in r.text.split('\n')) {
        expect(
          line.toLowerCase(),
          isNot(matches(RegExp(r'chicken|beef|fish|mutton|tuna'))),
        );
      }
    });
  });

  group('food type', () {
    test('saved with the profile; non-veg until chosen', () {
      final p = person();
      expect(p.foodPattern, isNull);
      expect(p.eats, DietPattern.nonveg);
      final veg = UserProfile.fromMap(
        p.copyWith(foodPattern: DietPattern.veg).toMap(),
      );
      expect(veg.foodPattern, DietPattern.veg);
    });

    Future<ProviderContainer> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: ProviderScope(
            child: MaterialApp(theme: AppTheme.light(), home: home),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump();
      return ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
    }

    testWidgets('asked once in a popup the first time Nutrition opens', (
      tester,
    ) async {
      await FitStorage.saveProfile(person());
      askFoodTypeAuto = true;
      addTearDown(() => askFoodTypeAuto = false);
      final c = await pump(tester, const NutritionScreen());
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('What do you eat?'), findsOneWidget);
      await tester.tap(find.text('Vegetarian'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.read(userProfileProvider).foodPattern, DietPattern.veg);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('What do you eat?'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('recent foods that match what is typed (Manglish too)', () {
    FoodItem f(String id) => foods.firstWhere((x) => x.id == id);
    final recent = [
      f('egg_whole_boiled'),
      f('kerala_white_rice'),
      f('egg_whites_cooked'),
    ];
    final frequent = [f('egg_whole_boiled'), f('paneer_fresh')];
    final hits = recentMatching(
      'eg',
      recent,
      frequent,
      CuisinePreference.kerala,
    );
    expect(hits.map((x) => x.id), ['egg_whole_boiled', 'egg_whites_cooked']);
    expect(
      recentMatching('', recent, frequent, CuisinePreference.kerala),
      isEmpty,
    );
    expect(
      recentMatching(
        'paneer',
        recent,
        frequent,
        CuisinePreference.kerala,
      ).map((x) => x.id),
      ['paneer_fresh'],
    );
  });

  test('chart axis steps stay readable', () {
    expect(niceAxisStep(niceAxisMax(27000)), 10000);
    expect(niceAxisMax(27000), 30000);
    expect(niceAxisStep(niceAxisMax(4200)), 2000);
    expect(niceAxisMax(4200), 6000);
    expect(niceAxisStep(niceAxisMax(90)), 25);
    expect(niceAxisMax(0), 1);
  });

  group('existing women after the update', () {
    UserProfile woman({bool done = true}) => UserProfile.initial().copyWith(
      name: 'Anu',
      sex: BiologicalSex.female,
      onboardingComplete: done,
    );

    test('switched on once: women, set up, never tracked', () {
      const off = CycleState();
      expect(
        CycleNotifier.shouldAutoEnable(
          profile: woman(),
          state: off,
          alreadyDone: false,
        ),
        isTrue,
      );
      expect(
        CycleNotifier.shouldAutoEnable(
          profile: woman(),
          state: off,
          alreadyDone: true,
        ),
        isFalse,
        reason: 'only once: turning it off later sticks',
      );
      expect(
        CycleNotifier.shouldAutoEnable(
          profile: woman(done: false),
          state: off,
          alreadyDone: false,
        ),
        isFalse,
      );
      expect(
        CycleNotifier.shouldAutoEnable(
          profile: woman().copyWith(sex: BiologicalSex.male),
          state: off,
          alreadyDone: false,
        ),
        isFalse,
      );
      final trackedThenOff = CycleState(
        periods: [CyclePeriodRange(start: DateTime(2026, 11, 20))],
      );
      expect(
        CycleNotifier.shouldAutoEnable(
          profile: woman(),
          state: trackedThenOff,
          alreadyDone: false,
        ),
        isFalse,
        reason: 'tracked before and turned it off: stays off',
      );
    });

    Finder navLabel(String s) =>
        find.descendant(of: find.byType(NavigationBar), matching: find.text(s));

    // Frames plus real time, so the switch-on's saves (started in a frame
    // callback) finish before the test goes on.
    Future<void> settleShell(WidgetTester tester) async {
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<ProviderContainer> pumpShell(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 860),
            disableAnimations: true,
          ),
          child: ProviderScope(
            child: MaterialApp(theme: AppTheme.light(), home: const AppShell()),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await settleShell(tester);
      return ProviderScope.containerOf(tester.element(find.byType(AppShell)));
    }

    testWidgets('opening the updated app shows the Cycle tab, once', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await FitStorage.saveProfile(woman());
        await FitStorage.savePermissionsPrompted();
      });
      final c = await pumpShell(tester);
      expect(c.read(cycleProvider).settings.enabled, isTrue);
      expect(navLabel('Cycle'), findsOneWidget);
      expect(FitStorage.loadCycleAutoOnDone(), isTrue);
      // She turns it off: the next start leaves it off.
      unawaited(c.read(cycleProvider.notifier).setEnabled(false));
      await settleShell(tester);
      await tester.pumpWidget(const SizedBox());
      final c2 = await pumpShell(tester);
      expect(c2.read(cycleProvider).settings.enabled, isFalse);
      expect(navLabel('Cycle'), findsNothing);
    });
  });
}
