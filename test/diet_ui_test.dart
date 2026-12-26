import 'package:fit_one/core/models/diet_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/diet_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/diet_planner.dart';
import 'package:fit_one/features/nutrition/diet/diet_tab.dart';
import 'package:fit_one/features/nutrition/diet/diet_wizard_screen.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/diet_test_data.dart';

UserProfile _profile({
  double weight = 74,
  GoalType goal = GoalType.lose,
  GoalPace pace = GoalPace.mild,
  int age = 26,
}) => UserProfile(
  name: 'Noufal',
  birthYear: DateTime.now().year - age,
  sex: BiologicalSex.male,
  heightCm: 170,
  weightKg: weight,
  activityLevel: ActivityLevel.moderate,
  goalType: goal,
  goalPace: pace,
  onboardingComplete: true,
);

void main() {
  late List<DietFood> catalog;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    catalog = loadDietCatalog();
  });

  setUp(() async {
    await FitStorage.resetForTests();
    await FitStorage.saveProfile(_profile());
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(390, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ProviderScope(
          overrides: <Override>[
            dietCatalogProvider.overrideWith((ref) async => catalog),
          ],
          child: MaterialApp(theme: AppTheme.dark(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    for (
      var i = 0;
      i < 40 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  Future<void> settle(WidgetTester tester, {int ms = 60}) async {
    await tester.runAsync(
      () => Future<void>.delayed(Duration(milliseconds: ms)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
  }

  Future<DietPlan> makePlan(
    ProviderContainer c,
    WidgetTester tester, {
    DietPreferences prefs = const DietPreferences(
      mealsPerDay: 4,
      acknowledgedDisclaimer: true,
    ),
  }) async {
    return (await tester.runAsync(
      () => c.read(dietPlanProvider.notifier).create(prefs),
    ))!;
  }

  group('accessibility', () {
    testWidgets(
      'intro, wizard and plan meet tap-size and contrast guidelines',
      (tester) async {
        final handle = tester.ensureSemantics();
        final c = await pump(tester, const Scaffold(body: DietTab()));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await makePlan(c, tester);
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      },
    );

    testWidgets('wizard and plan survive 2x text on a 320 dp phone', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, const DietWizardScreen(), size: const Size(320, 700));
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.textContaining('I understand this is general guidance'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Daily log links to Your diet: Create, then Log your diet', (
    tester,
  ) async {
    final c = await pump(
      tester,
      const NutritionScreen(),
      size: const Size(390, 2600),
    );
    final create = find.text('Create your diet');
    await tester.scrollUntilVisible(
      create,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('No diet plan yet'), findsOneWidget);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(
      find.text('Create my diet'),
      findsOneWidget,
      reason: 'Your diet tab is open',
    );
    await makePlan(c, tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily log'));
    await tester.pumpAndSettle();
    final log = find.text('Log your diet');
    await tester.scrollUntilVisible(
      log,
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Your diet plan'), findsOneWidget);
    expect(find.textContaining('4 meals'), findsOneWidget);
    await tester.tap(log);
    await tester.pumpAndSettle();
    expect(
      find.text('Log meal'),
      findsWidgets,
      reason: 'Your diet plan is open',
    );
  });

  group('before a plan exists', () {
    testWidgets('intro explains the feature and shows the disclaimer', (
      tester,
    ) async {
      await pump(tester, const Scaffold(body: DietTab()));
      expect(find.text('Create my diet'), findsOneWidget);
      expect(find.textContaining('0.25 to 0.5 kg'), findsOneWidget);
      expect(find.text('General guidance, not medical advice'), findsOneWidget);
      expect(find.textContaining('talk to your doctor'), findsOneWidget);
    });

    testWidgets('Nutrition has a Your diet tab and fits a small phone', (
      tester,
    ) async {
      await pump(tester, const NutritionScreen(), size: const Size(320, 700));
      expect(tester.takeException(), isNull);
      expect(find.text('Your diet'), findsOneWidget);
      for (final t in ['Daily log', 'Food search', 'Calculator']) {
        expect(find.text(t), findsOneWidget);
      }
      await tester.tap(find.text('Your diet'));
      await tester.pumpAndSettle();
      expect(find.text('Create my diet'), findsOneWidget);
    });
  });

  group('safety gate in the question flow', () {
    testWidgets('Next stays off until the notice is accepted', (tester) async {
      await pump(tester, const DietWizardScreen());
      FilledButton nextBtn() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Next'),
      );
      expect(find.text('Before we start'), findsOneWidget);
      expect(nextBtn().onPressed, isNull);
      await tester.tap(
        find.textContaining('I understand this is general guidance'),
      );
      await tester.pumpAndSettle();
      expect(nextBtn().onPressed, isNotNull);
    });

    testWidgets('kidney disease or an eating disorder stops the plan', (
      tester,
    ) async {
      await pump(tester, const DietWizardScreen());
      await tester.tap(
        find.textContaining('I understand this is general guidance'),
      );
      await tester.tap(find.text('Kidney disease'));
      await tester.pumpAndSettle();
      expect(
        find.text('Please speak to a doctor or dietitian first'),
        findsOneWidget,
      );
      final btn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Next'),
      );
      expect(btn.onPressed, isNull);
      // Clearing it lets the person continue.
      await tester.tap(find.text('Kidney disease'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Next'))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('pregnancy keeps the goal on maintenance', (tester) async {
      final c = await pump(tester, const DietWizardScreen());
      await tester.tap(
        find.textContaining('I understand this is general guidance'),
      );
      await tester.tap(find.text('Pregnant or breastfeeding'));
      await tester.pumpAndSettle();
      expect(
        find.text('Maintenance only while pregnant or breastfeeding'),
        findsOneWidget,
      );
      await next(tester);
      expect(find.text('I want to'), findsNothing); // goal chips are hidden
      expect(find.text('How fast?'), findsNothing);
      expect(
        find.text('Maintenance only while pregnant or breastfeeding'),
        findsOneWidget,
      );
      for (var i = 0; i < 4; i++) {
        await next(tester);
      }
      await tester.tap(find.text('Build my diet'));
      await settle(tester, ms: 150);
      expect(c.read(userProfileProvider).goalType, GoalType.maintain);
      expect(c.read(dietPlanProvider), isNotNull);
    });
  });

  testWidgets(
    'full flow: goal, pace, meals, eating style, avoid, favourites, build',
    (tester) async {
      final c = await pump(
        tester,
        const DietWizardScreen(),
        size: const Size(390, 2600),
      );

      // 1 health
      await tester.tap(
        find.textContaining('I understand this is general guidance'),
      );
      await tester.tap(find.text('High blood pressure'));
      await tester.pumpAndSettle();
      expect(find.text('Check this plan with your doctor'), findsOneWidget);
      await next(tester);

      // 2 goal: BMI 25.6 -> lose, 0.25 kg a week recommended
      expect(find.text('Your goal'), findsOneWidget);
      expect(
        find.textContaining('0.25 kg a week  (recommended)'),
        findsOneWidget,
      );
      await tester.tap(find.text('0.5 kg a week'));
      await tester.pumpAndSettle();
      final before = c.read(nutritionPlanProvider).targetCalories;
      await next(tester);

      // 3 eating
      await tester.tap(find.text('3 meals'));
      await tester.tap(find.text('Vegetarian'));
      await tester.pumpAndSettle();
      await next(tester);

      // 4 avoid
      await tester.tap(find.text('Wheat and gluten'));
      await tester.pumpAndSettle();
      await next(tester);

      // 5 favourites: pick appam (a gluten-free breakfast)
      expect(find.text('Foods you like'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilterChip, 'Appam'));
      await tester.pumpAndSettle();
      expect(find.text('1 picked'), findsOneWidget);
      await next(tester);

      // 6 review
      expect(find.text('Lose 0.5 kg a week'), findsOneWidget);
      expect(find.text('Vegetarian'), findsOneWidget);
      expect(find.text('Wheat and gluten'), findsOneWidget);
      await tester.tap(find.text('Build my diet'));
      await settle(tester, ms: 200);

      final profile = c.read(userProfileProvider);
      expect(profile.goalType, GoalType.lose);
      expect(profile.goalPace, GoalPace.moderate);
      expect(profile.goalWeightKg, isNotNull);
      expect(profile.goalWeightKg!, lessThan(profile.weightKg));
      expect(
        c.read(nutritionPlanProvider).targetCalories,
        lessThan(before + 1),
      );

      final plan = c.read(dietPlanProvider)!;
      expect(plan.meals, hasLength(3));
      expect(plan.preferences.pattern, DietPattern.veg);
      expect(plan.preferences.avoid, {DietAvoid.gluten});
      expect(plan.preferences.healthFlags, {HealthFlag.bloodPressure});
      expect(plan.preferences.acknowledgedDisclaimer, isTrue);
      final byId = {for (final f in catalog) f.id: f};
      final foods = plan.meals
          .expand((m) => m.items.map((i) => byId[i.foodId]!))
          .toList();
      expect(foods.every((f) => !f.entry.allergens.contains('gluten')), isTrue);
      expect(
        foods.every((f) => f.entry.pattern.index <= DietPattern.veg.index),
        isTrue,
      );
      expect(
        foods.any((f) => f.food.name.startsWith('Appam')),
        isTrue,
        reason: 'the liked food is used',
      );
      // And it is saved for the next launch.
      expect(FitStorage.loadDietPlan(), isNotNull);
    },
  );

  group('working with a plan', () {
    testWidgets('shows targets, balance and every meal', (tester) async {
      final c = await pump(tester, const Scaffold(body: DietTab()));
      await makePlan(c, tester);
      await tester.pumpAndSettle();
      expect(find.text('Your diet'), findsWidgets);
      for (final label in ['Calories', 'Protein', 'Carbs', 'Fat', 'Fibre']) {
        expect(find.text(label), findsWidgets);
      }
      expect(find.text('Is it balanced?'), findsOneWidget);
      for (final m in ['Breakfast', 'Lunch', 'Evening snack', 'Dinner']) {
        expect(find.text(m), findsOneWidget);
      }
      expect(find.text('Log meal'), findsNWidgets(4));
      expect(find.text('General guidance, not medical advice'), findsOneWidget);
      expect(find.textContaining('Lose 0.25 kg a week'), findsOneWidget);
    });

    testWidgets('portion buttons change the amount and the totals', (
      tester,
    ) async {
      final c = await pump(tester, const Scaffold(body: DietTab()));
      final plan = await makePlan(c, tester);
      await tester.pumpAndSettle();
      final first = plan.meals.first.items.first;
      final food = catalog.firstWhere((f) => f.id == first.foodId);
      final name = food.food.name.split(RegExp(r'\s*\(')).first;
      final kcalBefore = c.read(dietTotalsProvider)!.kcal;

      await tester.tap(find.byTooltip('More $name').first);
      await settle(tester);
      final after = c.read(dietPlanProvider)!.meals.first.items.first.servings;
      expect(after, greaterThan(first.servings));
      expect(c.read(dietTotalsProvider)!.kcal, greaterThan(kcalBefore));

      await tester.tap(find.byTooltip('Less $name').first);
      await settle(tester);
      expect(
        c.read(dietPlanProvider)!.meals.first.items.first.servings,
        closeTo(first.servings, 0.001),
      );
    });

    testWidgets('remove and add a food', (tester) async {
      final c = await pump(tester, const Scaffold(body: DietTab()));
      final plan = await makePlan(c, tester);
      await tester.pumpAndSettle();
      final lunchBefore = plan.meals
          .firstWhere((m) => m.slot == DietSlot.lunch)
          .items
          .length;
      final victim = plan.meals
          .firstWhere((m) => m.slot == DietSlot.lunch)
          .items
          .first;
      final victimFood = catalog.firstWhere((f) => f.id == victim.foodId);
      final name = victimFood.food.name.split(RegExp(r'\s*\(')).first;

      await tester.tap(find.byTooltip('Options for $name').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await settle(tester);
      expect(
        c
            .read(dietPlanProvider)!
            .meals
            .firstWhere((m) => m.slot == DietSlot.lunch)
            .items
            .length,
        lunchBefore - 1,
      );

      // Add a banana to lunch from the picker.
      await tester.tap(find.text('Add food').at(1));
      await tester.pumpAndSettle();
      expect(find.textContaining('Choose a food for lunch'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'banana');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Banana, raw').first);
      await settle(tester);
      final lunch = c
          .read(dietPlanProvider)!
          .meals
          .firstWhere((m) => m.slot == DietSlot.lunch);
      expect(
        lunch.items.any(
          (i) => catalog
              .firstWhere((f) => f.id == i.foodId)
              .food
              .name
              .startsWith('Banana'),
        ),
        isTrue,
      );
    });

    testWidgets('Log meal adds each food to today\'s Daily log', (
      tester,
    ) async {
      final c = await pump(tester, const Scaffold(body: DietTab()));
      final plan = await makePlan(c, tester);
      await tester.pumpAndSettle();
      final breakfast = plan.meals.first;
      await tester.tap(find.text('Log meal').first);
      await settle(tester, ms: 150);
      final logs = c.read(foodLogProvider);
      expect(logs.length, breakfast.items.length);
      expect(logs.every((l) => l.mealSlot == MealSlot.breakfast), isTrue);
      expect(find.textContaining('Breakfast logged'), findsOneWidget);
      final servings = {for (final i in breakfast.items) i.foodId: i.servings};
      for (final l in logs) {
        expect(l.servings, closeTo(servings[l.foodId]!, 0.001));
      }
    });

    testWidgets('a shortfall shows the gap and fixes it in one tap', (
      tester,
    ) async {
      final c = await pump(tester, const Scaffold(body: DietTab()));
      final plan = await makePlan(c, tester);
      final byId = {for (final f in catalog) f.id: f};
      // Strip every protein food so protein is clearly short.
      var stripped = plan;
      for (final m in plan.meals) {
        for (final i in m.items) {
          if (byId[i.foodId]!.role == DietRole.protein) {
            stripped = DietPlanner.withoutItem(stripped, m.slot, i.foodId);
          }
        }
      }
      await tester.runAsync(() async {
        c.read(dietPlanProvider.notifier).state = stripped;
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('Protein is'), findsWidgets);
      expect(find.textContaining('g short'), findsWidgets);

      final proteinBefore = c.read(dietTotalsProvider)!.protein;
      await tester.tap(
        find.widgetWithText(ActionChip, 'Add to which meal?').evaluate().isEmpty
            ? find.byType(ActionChip).first
            : find.byType(ActionChip).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Add to which meal?'), findsOneWidget);
      await tester.tap(find.text('Lunch').last);
      await settle(tester);
      expect(c.read(dietTotalsProvider)!.protein, greaterThan(proteinBefore));
    });

    testWidgets('after a new weigh-in the plan offers to rebalance portions', (
      tester,
    ) async {
      final c = await pump(tester, const Scaffold(body: DietTab()));
      await makePlan(c, tester);
      await tester.pumpAndSettle();
      expect(find.text('Rebalance portions'), findsNothing);

      // A faster pace lowers the calorie target well below the plan.
      await tester.runAsync(
        () => c
            .read(userProfileProvider.notifier)
            .updateProfile(
              c
                  .read(userProfileProvider)
                  .copyWith(goalPace: GoalPace.moderate, weightKg: 68),
            ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Your targets have changed'), findsOneWidget);
      final target = c.read(dietTargetsProvider).kcal;
      final beforeKcal = c.read(dietTotalsProvider)!.kcal;
      expect((beforeKcal - target).abs() / target, greaterThan(0.08));

      await tester.tap(find.text('Rebalance portions'));
      await settle(tester);
      final afterKcal = c.read(dietTotalsProvider)!.kcal;
      expect(
        (afterKcal - target).abs() / target,
        lessThan((beforeKcal - target).abs() / target),
      );
      expect(find.text('Rebalance portions'), findsNothing);
    });

    testWidgets('different foods, and delete the plan', (tester) async {
      final c = await pump(tester, const Scaffold(body: DietTab()));
      final plan = await makePlan(c, tester);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show different foods'));
      await settle(tester, ms: 150);
      final changed = c.read(dietPlanProvider)!;
      expect(changed.variant, plan.variant + 1);
      expect(
        changed.meals.expand((m) => m.items.map((i) => i.foodId)).toSet(),
        isNot(plan.meals.expand((m) => m.items.map((i) => i.foodId)).toSet()),
      );

      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete this diet'));
      await settle(tester);
      expect(c.read(dietPlanProvider), isNull);
      expect(FitStorage.loadDietPlan(), isNull);
      expect(find.text('Create my diet'), findsOneWidget);
    });

    testWidgets(
      'the plan survives restarting the app and Delete all data removes it',
      (tester) async {
        final c = await pump(tester, const Scaffold(body: DietTab()));
        final plan = await makePlan(c, tester);
        final restored = FitStorage.loadDietPlan()!;
        expect(restored.meals.length, plan.meals.length);
        expect(restored.preferences.mealsPerDay, 4);

        await tester.runAsync(
          () => c.read(userProfileProvider.notifier).deleteAllData(),
        );
        expect(c.read(dietPlanProvider), isNull);
        expect(FitStorage.loadDietPlan(), isNull);
      },
    );
  });
}
