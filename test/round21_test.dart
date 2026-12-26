import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/calories_burned.dart';
import 'package:fit_one/core/utils/day_summary.dart';
import 'package:fit_one/core/utils/exercise_search.dart';
import 'package:fit_one/core/utils/food_quantity.dart';
import 'package:fit_one/core/utils/food_search.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/summary_advice.dart';
import 'package:fit_one/features/nutrition/log_food_sheet.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:fit_one/features/workouts/active_workout_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

FoodItem _egg() => const FoodItem(
  id: 'test_egg',
  name: 'Test egg',
  category: 'Protein',
  servingLabel: '1 serving',
  servingGrams: 100,
  calories: 200,
  proteinG: 12,
  carbsG: 2,
  fatG: 14,
  note: '',
);

Exercise _ex(String id, String name, {MuscleGroup m = MuscleGroup.back}) =>
    Exercise(
      id: id,
      name: name,
      category: WorkoutCategory.gym,
      muscleGroup: m,
      difficulty: DifficultyLevel.beginner,
      equipment: 'Cable',
      defaultSets: 3,
      defaultReps: '8-12',
      restSeconds: 90,
      instructions: const [],
    );

DaySummary _day({
  double kcal = 0,
  double p = 0,
  double c = 0,
  double f = 0,
  int meals = 0,
  int water = 0,
  int steps = 0,
}) => DaySummary(
  day: DateTime(2026, 12, 22),
  steps: steps,
  activeMinutes: 0,
  distanceKm: 0,
  caloriesEaten: kcal,
  proteinG: p,
  carbsG: c,
  fatG: f,
  meals: meals,
  waterMl: water,
  burned: const BurnedCalories(stepsKcal: 0, workoutKcal: 0),
  sessions: const [],
  workoutMinutes: 0,
  weightKg: null,
);

Future<ProviderContainer> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(390, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, disableAnimations: true),
      child: UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.dark(), home: home),
      ),
    ),
  );
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
  return container;
}

/// A button that opens the log sheet for [food].
class _Opener extends ConsumerWidget {
  const _Opener(this.food);

  final FoodItem food;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: FilledButton(
        onPressed: () => showLogFoodSheet(context, ref, food, () {}),
        child: const Text('open'),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  group('typed amounts', () {
    test('decimals, fractions and mixed numbers', () {
      expect(FoodQuantity.parseAmount('0.25'), 0.25);
      expect(FoodQuantity.parseAmount('.25'), 0.25);
      expect(FoodQuantity.parseAmount('0,25'), 0.25);
      expect(FoodQuantity.parseAmount('1/4'), 0.25);
      expect(FoodQuantity.parseAmount('3 / 4'), 0.75);
      expect(FoodQuantity.parseAmount('1 1/2'), 1.5);
      expect(FoodQuantity.parseAmount('½'), 0.5);
      expect(FoodQuantity.parseAmount('1½'), 1.5);
      expect(FoodQuantity.parseAmount('2'), 2);
    });

    test('a fraction in the serving label is read as a fraction', () {
      final half = FoodQuantity.parseUnit('45 g (1/2 cup)')!;
      expect(half.unit, 'cup');
      expect(half.perServing, 0.5);
      expect(FoodQuantity.parseUnit('1 1/2 cups')!.perServing, 1.5);
      expect(FoodQuantity.parseUnit('2 large eggs')!.perServing, 2);
    });

    test('rejects empty, zero and nonsense', () {
      expect(FoodQuantity.parseAmount(''), isNull);
      expect(FoodQuantity.parseAmount('0'), isNull);
      expect(FoodQuantity.parseAmount('1/0'), isNull);
      expect(FoodQuantity.parseAmount('abc'), isNull);
    });
  });

  group('exercise search', () {
    final all = [
      _ex('a', 'Wide-Grip Lat Pulldown'),
      _ex('b', 'Pull-up'),
      _ex('c', 'Lat Pulldown'),
      _ex('d', 'Seated Cable Row'),
      _ex('e', 'Barbell Curl', m: MuscleGroup.arms),
    ];

    test('exact name first, then names starting with it, then words', () {
      final r = ExerciseSearch.filter(all, 'lat pulldown');
      expect(r.map((e) => e.id).take(2), ['c', 'a']);
      final p = ExerciseSearch.filter(all, 'pull');
      expect(p.first.id, 'b');
      expect(p.map((e) => e.id), containsAll(['a', 'c']));
    });

    test('words in any order and muscle matches come after names', () {
      expect(ExerciseSearch.filter(all, 'pulldown wide').single.id, 'a');
      final back = ExerciseSearch.filter(all, 'back');
      expect(back.map((e) => e.id), isNot(contains('e')));
      expect(ExerciseSearch.filter(all, 'zzz'), isEmpty);
      expect(ExerciseSearch.filter(all, ''), all);
    });
  });

  group('summary advice', () {
    late final NutritionPlan plan = HealthCalculators.buildNutritionPlan(
      FitStorage.loadProfile(),
    );

    test('a day short on protein, water and steps says how to fix it', () {
      final advice = SummaryAdvice.forDay(
        _day(
          kcal: plan.targetCalories * 0.6,
          p: plan.proteinGrams - 40,
          c: plan.carbsGrams * 0.5,
          f: plan.fatGrams * 0.5,
          meals: 3,
          water: 1000,
          steps: 4000,
        ),
        plan,
        stepGoal: 10000,
        dayOver: false,
      );
      final topics = advice.map((a) => a.topic).toList();
      expect(topics, contains(AdviceTopic.protein));
      expect(topics, contains(AdviceTopic.water));
      expect(topics, contains(AdviceTopic.steps));
      expect(
        advice.firstWhere((a) => a.topic == AdviceTopic.protein).title,
        'Get 40 g more protein',
      );
      expect(
        advice.firstWhere((a) => a.topic == AdviceTopic.steps).title,
        'Walk 6,000 more steps',
      );
      // Today is not over: no "ate too little" yet.
      expect(advice.where((a) => a.title.contains('too little')), isEmpty);
    });

    test('too much fat and carbs are named with the amount over', () {
      final advice = SummaryAdvice.forDay(
        _day(
          kcal: plan.targetCalories,
          p: plan.proteinGrams,
          c: plan.carbsGrams + 60,
          f: plan.fatGrams + 25,
          meals: 4,
          water: plan.waterGoalMl,
          steps: 12000,
        ),
        plan,
        stepGoal: 10000,
        dayOver: true,
      );
      expect(advice.map((a) => a.title), contains('Cut fat by 25 g'));
      expect(advice.map((a) => a.title), contains('Cut carbs by 60 g'));
    });

    test('a good day says so', () {
      final advice = SummaryAdvice.forDay(
        _day(
          kcal: plan.targetCalories,
          p: plan.proteinGrams,
          c: plan.carbsGrams,
          f: plan.fatGrams,
          meals: 4,
          water: plan.waterGoalMl,
          steps: 11000,
        ),
        plan,
        stepGoal: 10000,
        dayOver: true,
      );
      expect(advice.single.isGood, isTrue);
    });

    test('week averages only count days with food, and count workouts', () {
      final days = [
        _day(kcal: 2000, p: 100, meals: 3, water: 2000, steps: 8000),
        _day(kcal: 1000, p: 50, meals: 2, water: 1000, steps: 4000),
        _day(),
        _day(),
        _day(),
        _day(),
        _day(),
      ];
      final w = WeekTotals.from(days);
      expect(w.daysWithFood, 2);
      expect(w.avgCalories, 1500);
      expect(w.avgSteps, 6000);
      expect(w.workouts, 0);
      final advice = SummaryAdvice.forWeek(w, plan, stepGoal: 10000);
      expect(advice.map((a) => a.title), contains('No workouts this week'));
      expect(advice.map((a) => a.title), contains('Log food on more days'));
    });
  });

  group('workout clock', () {
    final start = DateTime(2026, 12, 22, 10);
    WorkoutSession s({DateTime? tick, int elapsed = 60}) => WorkoutSession(
      id: 's',
      routineId: 'r',
      routineName: 'Pull',
      startedAt: start,
      setLogs: const [],
      elapsedSeconds: elapsed,
      lastTickAt: tick,
    );

    test('keeps counting while away, up to the limit', () {
      final running = s(tick: start);
      expect(
        running.liveElapsedSeconds(start.add(const Duration(minutes: 5))),
        360,
      );
      expect(
        running.liveElapsedSeconds(start.add(const Duration(hours: 5))),
        60,
      );
      expect(s().liveElapsedSeconds(start.add(const Duration(minutes: 5))), 60);
    });

    test('carries the part of a second that is not counted yet', () {
      var x = s(tick: start, elapsed: 0);
      x = x.advanceClock(start.add(const Duration(milliseconds: 1700)));
      expect(x.elapsedSeconds, 1);
      x = x.advanceClock(start.add(const Duration(milliseconds: 2100)));
      expect(x.elapsedSeconds, 2);
    });

    test('the anchor is saved and read back', () {
      final back = WorkoutSession.fromMap(
        jsonDecode(jsonEncode(s(tick: start).toMap())) as Map,
      );
      expect(back.lastTickAt, start);
      expect(s(tick: start).copyWith(lastTickAt: null).lastTickAt, isNull);
    });

    test('bar clock text', () {
      expect(workoutClock(54), '54s');
      expect(workoutClock(114), '1min 54s');
      expect(workoutClock(3725), '1h 02min 5s');
    });
  });

  group('food list', () {
    test('muesli and cornflakes are there, also as musli', () {
      final foods = (jsonDecode(
        File('assets/data/foods.json').readAsStringSync(),
      ) as List).cast<Map>().map(FoodItem.fromMap).toList();
      final hits = searchFoods(foods: foods, query: 'musli');
      expect(hits.first.food.name, contains('Muesli'));
      expect(
        searchFoods(foods: foods, query: 'muesli').map((m) => m.food.id),
        containsAll([
          'muesli_plain',
          'muesli_fruit_nut',
          'muesli_high_protein',
        ]),
      );
      expect(
        searchFoods(foods: foods, query: 'corn flakes').first.food.id,
        startsWith('cornflakes'),
      );
    });
  });

  group('food log for any day', () {
    test('log to yesterday, edit, and ids never clash', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final notifier = c.read(foodLogProvider.notifier);
      final now = DateTime.now();
      final y = DateTime(now.year, now.month, now.day - 1);
      final at = MealSlot.logTime(MealSlot.dinner, y, now);
      final a = await notifier.logFood(
        food: _egg(),
        mealSlot: MealSlot.dinner,
        timestamp: at,
      );
      final b = await notifier.logFood(
        food: _egg(),
        mealSlot: MealSlot.dinner,
        timestamp: at,
      );
      expect(a.id, isNot(b.id));
      expect(c.read(foodLogProvider), isEmpty);
      final yKey = FitStorage.dateKey(y);
      expect(c.read(dayFoodLogProvider(yKey)), hasLength(2));
      expect(at.hour, 20);

      await notifier.updateEntry(a.copyWith(servings: 0.25, calories: 50));
      final edited = c
          .read(dayFoodLogProvider(yKey))
          .firstWhere((e) => e.id == a.id);
      expect(edited.servings, 0.25);
      expect(edited.calories, 50);

      // Moving it to today shows it in today's log.
      await notifier.updateEntry(edited.copyWith(loggedAt: now));
      expect(c.read(foodLogProvider).map((e) => e.id), [a.id]);
      expect(c.read(dayFoodLogProvider(yKey)), hasLength(1));
    });

    test('an entry whose food is gone can still be edited', () {
      final e = FoodLogEntry(
        id: 'x',
        foodId: 'online_1',
        foodName: 'Shop muesli',
        servingLabel: '45 g',
        mealSlot: MealSlot.breakfast,
        servings: 2,
        calories: 360,
        proteinG: 20,
        carbsG: 50,
        fatG: 8,
        loggedAt: DateTime(2026, 12, 22, 8),
      );
      final f = foodFromEntry(e);
      expect(f.calories, 180);
      expect(f.proteinG, 10);
      expect(f.servingLabel, '45 g');
    });
  });

  group('log sheet', () {
    testWidgets('type a quarter serving', (tester) async {
      final c = await _pump(tester, _Opener(_egg()));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('log-amount')), '1/4');
      await tester.pump();
      expect(find.textContaining('50 kcal'), findsOneWidget);
      expect(find.text('Log food'), findsOneWidget);
      await tester.tap(find.text('Log food'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      final logged = c.read(foodLogProvider).single;
      expect(logged.servings, 0.25);
      expect(logged.calories, closeTo(50, 0.01));
    });

    testWidgets('log to yesterday', (tester) async {
      final c = await _pump(tester, _Opener(_egg()));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yesterday'));
      await tester.pump();
      expect(find.text('Log to yesterday'), findsOneWidget);
      await tester.tap(find.text('Log to yesterday'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(c.read(foodLogProvider), isEmpty);
      final now = DateTime.now();
      final y = FitStorage.dateKey(DateTime(now.year, now.month, now.day - 1));
      expect(c.read(dayFoodLogProvider(y)), hasLength(1));
      expect(find.text('Food logged to yesterday'), findsOneWidget);
    });
  });

  group('daily log', () {
    Future<ProviderContainer> withEgg(WidgetTester tester) async {
      final c = ProviderContainer();
      await c
          .read(foodLogProvider.notifier)
          .logFood(food: _egg(), mealSlot: MealSlot.breakfast);
      c.dispose();
      return _pump(tester, const Scaffold(body: NutritionScreen()));
    }

    testWidgets('tap a logged food to change the amount', (tester) async {
      final c = await withEgg(tester);
      expect(
        find.textContaining('tap a food to change it or swipe it left'),
        findsOneWidget,
      );
      await tester.tap(find.text('Breakfast'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test egg (1x)'));
      await tester.pumpAndSettle();
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.text('Delete from log'), findsOneWidget);
      await tester.tap(find.text('1/2'));
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(c.read(foodLogProvider).single.servings, 0.5);
    });

    testWidgets('delete from the edit sheet, and the bar hides by itself', (
      tester,
    ) async {
      final c = await withEgg(tester);
      await tester.tap(find.text('Breakfast'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test egg (1x)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete from log'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();
      expect(c.read(foodLogProvider), isEmpty);
      expect(find.text('Removed Test egg'), findsOneWidget);
      // The Undo bar goes away after about 5 seconds.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Removed Test egg'), findsNothing);
    });

    testWidgets('step back to yesterday and log a forgotten meal', (
      tester,
    ) async {
      final c = await _pump(tester, const Scaffold(body: NutritionScreen()));
      expect(find.text('Today'), findsWidgets);
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Nothing logged on this day.'), findsOneWidget);
      expect(c.read(foodLogDayProvider), isNotNull);
      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
      expect(c.read(foodLogDayProvider), isNull);
      expect(find.byTooltip('Next day'), findsOneWidget);
    });
  });

  group('workout bar', () {
    testWidgets('shows the open workout, its time and next exercise', (
      tester,
    ) async {
      await FitStorage.saveSession(
        WorkoutSession(
          id: 's1',
          routineId: 'r1',
          routineName: 'Pull',
          startedAt: DateTime.now(),
          setLogs: const [],
          elapsedSeconds: 114,
        ),
      );
      await _pump(
        tester,
        const Scaffold(
          body: SizedBox.shrink(),
          bottomNavigationBar: ActiveWorkoutBar(),
        ),
      );
      expect(find.text('Pull'), findsOneWidget);
      expect(find.text('01:54'), findsOneWidget);
      expect(find.byTooltip('Resume workout'), findsOneWidget);
      expect(find.byTooltip('Discard workout'), findsOneWidget);
    });

    testWidgets('nothing shows without an open workout', (tester) async {
      await _pump(
        tester,
        const Scaffold(
          body: SizedBox.shrink(),
          bottomNavigationBar: ActiveWorkoutBar(),
        ),
      );
      expect(find.byTooltip('Discard workout'), findsNothing);
    });
  });
}
