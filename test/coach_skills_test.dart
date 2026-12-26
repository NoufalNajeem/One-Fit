import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/diet_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/services/legacy_cleanup.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/coach_engine.dart';
import 'package:fit_one/core/utils/coach_knowledge.dart';
import 'package:fit_one/core/utils/coach_skills.dart';
import 'package:fit_one/features/coach/coach_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<FoodItem> foods;
  late List<Exercise> library;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    foods = (jsonDecode(
      File('assets/data/foods.json').readAsStringSync(),
    ) as List).cast<Map>().map(FoodItem.fromMap).toList();
    library = (jsonDecode(
      File('assets/data/exercises.json').readAsStringSync(),
    ) as List).whereType<Map>().map(Exercise.fromMap).toList();
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  Exercise named(String n) => library.firstWhere((e) => e.name == n);

  CoachData data({
    GoalType goal = GoalType.lose,
    Map<String, List<FoodLogEntry>> recent = const {},
    List<WeightEntry> weights = const [],
    List<WorkoutSession> sessions = const [],
  }) => CoachData(
    name: 'Noufal',
    now: DateTime(2026, 12, 23, 13),
    goal: goal,
    kcalTarget: 2000,
    proteinTarget: 140,
    carbsTarget: 220,
    fatTarget: 60,
    kcalEaten: 900,
    proteinEaten: 50,
    carbsEaten: 100,
    fatEaten: 30,
    foodLogs: const [],
    waterMl: 1000,
    waterGoalMl: 3000,
    steps: 4000,
    stepGoal: 10000,
    stepSource: 'phone',
    activeMinutes: 20,
    burnedKcal: 200,
    weightKg: 75,
    goalWeightKg: 69.5,
    foods: foods,
    exercises: library,
    sessions: sessions,
    heightCm: 170,
    bmr: 1700,
    tdee: 2400,
    paceKgPerWeek: -0.5,
    recentLogs: recent,
    weights: weights,
  );

  CoachReply ask(String q, [CoachData? d]) =>
      CoachEngine.answer(q, d ?? data());

  group('Understanding', () {
    test('typos and Manglish words are understood', () {
      expect(CoachLanguage.normalize('protien today'), 'protein today');
      expect(
        CoachLanguage.normalize('how many calroies left?'),
        'how many calories left?',
      );
      expect(
        CoachLanguage.normalize('innu ethra kalori kazhichu'),
        'today how much calories ate',
      );
      // Real words and food names stay as they are.
      expect(CoachLanguage.normalize('i weigh 74'), 'i weigh 74');
      expect(CoachLanguage.normalize('calories in puttu'), 'calories in puttu');
      expect(ask('protien today').text, contains('protein so far'));
    });

    test('amounts: numbers, words, grams and pieces per serving', () {
      final a = CoachAmount.parse('2 chapati')!;
      expect((a.value, a.unit, a.rest), (2.0, null, 'chapati'));
      final g = CoachAmount.parse('150g chicken breast')!;
      expect((g.value, g.unit, g.rest), (150.0, 'g', 'chicken breast'));
      expect(CoachAmount.parse('half cup rice')!.value, 0.5);
      expect(CoachAmount.parse('chapati 3')!.value, 3);
      expect(CoachAmount.parse('apple'), isNull);
      expect(CoachAmount.piecesPerServing('2 large eggs (100 g)'), 2);
      expect(CoachAmount.piecesPerServing('132 g (4 whites)'), 4);
      expect(CoachAmount.piecesPerServing('1 cup (180 g)'), isNull);
    });

    test('plain foods win over dishes unless a dish is named', () {
      String find(String q) => CoachSkills.findFood(q, data())!.name;
      expect(find('egg'), 'Eggs, whole, hard-boiled');
      expect(find('chicken'), startsWith('Chicken breast'));
      expect(find('rice'), startsWith('Rice, white'));
      expect(find('paneer'), startsWith('Paneer'));
      expect(find('chicken biryani'), contains('Biryani'));
    });

    test(
      'familiar exercises win: "bench press" is the barbell bench press',
      () {
        expect(
          CoachSkills.findExercise('bench press', data())!.name,
          'Barbell Bench Press - Medium Grip',
        );
        expect(
          CoachSkills.findExercise('squats', data())!.name,
          'Barbell Squat',
        );
      },
    );

    test('two questions in one get both answers', () {
      final r = ask('calories and protein today');
      expect(r.text, contains('kcal left'));
      expect(r.text, contains('protein so far'));
    });

    test('not understood: the closest questions are offered', () {
      final r = ask('protien breakfst idea pls');
      expect(r.followUps, isNotEmpty);
      final none = ask('xyzzy blorp');
      expect(none.title, 'What I can do');
    });

    test('fact keywords start at a word ("rain" is not in "train")', () {
      expect(
        CoachKnowledge.find('what should i train today', CoachKnowledge.facts),
        isNull,
      );
      expect(
        CoachKnowledge.find(
          'its raining, home workout?',
          CoachKnowledge.facts,
        )!.id,
        'monsoon',
      );
      expect(ask('is rice at night bad').title, 'Rice and weight');
      expect(ask('what to eat after workout').title, 'After a workout');
    });
  });

  group('Food', () {
    test('an amount scales the numbers and logs in one tap', () {
      final r = ask('calories in 2 chapati');
      expect(r.stats.first.value, '228');
      final a = r.actions.single;
      expect(a.servings, 2);
      expect(a.kind, CoachActionKind.logFood);
      // "3 eggs" when one serving is 2 eggs = 1.5 servings.
      expect(ask('3 eggs calories').actions.single.servings, 1.5);
      expect(ask('protein in 150g chicken breast').stats[1].value, '46.5 g');
    });

    test('logging from a sentence: amount, meal and one tap', () {
      final r = ask('log 2 chapati for dinner');
      expect(r.title, 'Log Whole Wheat Chapati');
      final a = r.actions.first;
      expect((a.servings, a.meal), (2.0, MealSlot.dinner));
      expect(
        r.actions.last.servings,
        isNull,
        reason: 'Change amount opens the sheet',
      );
      // No meal said: from the time (13:00 is lunch).
      expect(ask('I ate 3 eggs').actions.first.meal, MealSlot.lunch);
      expect(
        ask('log 500 ml water').actions.single.kind,
        CoachActionKind.logWater,
      );
    });

    test('weight from a sentence, kg or lb', () {
      final r = ask(
        'my weight is 74.2',
        data(
          weights: [
            WeightEntry(
              dateKey: '2026-12-22',
              weightKg: 74.5,
              recordedAt: DateTime(2026, 12, 22),
            ),
          ],
        ),
      );
      expect(r.actions.single.kind, CoachActionKind.logWeight);
      expect(r.actions.single.weightKg, 74.2);
      expect(r.text, contains('-0.3 kg'));
      expect(
        ask('i weigh 165 lbs').actions.single.weightKg,
        closeTo(74.8, 0.1),
      );
      expect(ask('weight 900').actions, isEmpty);
    });

    test('comparing two foods gives a goal-aware pick', () {
      final r = ask('puttu vs appam');
      expect(r.title, 'Rice Puttu vs Appam');
      expect(r.text, contains('pick Appam'));
      final c = ask('which has more protein chicken or fish');
      expect(c.title, startsWith('Chicken breast vs'));
    });

    test('finding foods: protein, vegetarian, vegan, snacks, low calorie', () {
      final veg = ask('high protein veg foods');
      for (final line in veg.text.split('\n')) {
        final name = line.substring(2).split(':').first;
        final f = foods.firstWhere((x) => x.name.startsWith(name));
        expect(
          CoachSkills.dietOf(f),
          anyOf(DietPattern.veg, DietPattern.vegan),
          reason: name,
        );
      }
      final vegan = ask('vegan protein sources');
      expect(vegan.text, contains('Tofu'));
      expect(vegan.text, isNot(contains('Paneer')));
      final snacks = ask('snacks under 200 kcal');
      expect(snacks.text, isNot(contains('Shrimp')));
      expect(ask('low calorie snacks').text, isNot(contains('Mustard')));
    });

    test('a meal idea fits the calories left, with one-tap logging', () {
      final r = ask('plan my dinner');
      expect(r.title, 'Dinner idea');
      final kcal = int.parse(r.stats.first.value.replaceAll(',', ''));
      expect(kcal, lessThanOrEqualTo(1100));
      expect(r.actions.first.meal, MealSlot.dinner);
      expect(ask('meal for 500 kcal').text, contains('of your 500 kcal'));
    });

    test('food history by day, meal and food', () {
      FoodLogEntry log(String name, MealSlot m, double s, double kcal) =>
          FoodLogEntry(
            id: name,
            foodId: name,
            foodName: name,
            servingLabel: '2 large eggs (100 g)',
            mealSlot: m,
            servings: s,
            calories: kcal,
            proteinG: 10,
            carbsG: 5,
            fatG: 5,
            loggedAt: DateTime(2026, 12, 22, 9),
          );
      final d = data(
        recent: {
          '2026-12-23': const [],
          '2026-12-22': [
            log('Eggs, whole', MealSlot.breakfast, 1.5, 232),
            log('Biryani', MealSlot.lunch, 1, 280),
          ],
        },
      );
      final y = ask('what did i eat yesterday', d);
      expect(y.title, 'What you ate yesterday');
      expect(y.text, contains('Breakfast: 232 kcal'));
      expect(y.text, contains('9:00 AM  Eggs ×1.5: 232 kcal'));
      expect(y.stats.first.value, '512');
      expect(ask('my lunch yesterday', d).text, isNot(contains('Breakfast')));
      expect(
        ask('how many eggs did i eat this week', d).text,
        contains('About 3 eggs'),
      );
      expect(ask('what did i eat today', d).text, 'Nothing logged today.');
      expect(ask('what did i eat on tuesday', d).title, contains('yesterday'));
    });
  });

  group('Numbers', () {
    test('one-rep max with training weights', () {
      final r = ask('1rm 80 kg x 5');
      expect(r.stats.first.value, '91.7 kg');
      expect(ask('one rep max 100 for 3 reps').text, contains('107.9'));
      expect(ask('1rm please').text, contains('Tell me a weight'));
    });

    test('calories burned, burning off food, steps', () {
      expect(ask('calories burned in 30 min running').stats.first.value, '338');
      expect(ask('45 minutes badminton calories').text, contains('309 kcal'));
      final off = ask('burn off a porotta');
      expect(off.title, 'Burn it off');
      expect(off.text, contains('Malabar Parotta'));
      expect(
        ask('steps to burn 300 kcal').text,
        startsWith('About 7,000 steps'),
      );
      expect(ask('calories in 10000 steps').stats.first.value, '429');
    });

    test('unit conversions and BMI for given numbers', () {
      expect(ask('75 kg in lbs').text, '75 kg = 165.3 lb.');
      expect(ask('165 lbs to kg').text, '165 lb = 74.8 kg.');
      expect(ask('5 ft 7 in cm').text, '5 ft 7 in = 170 cm.');
      expect(ask('170 cm in feet').text, '170 cm = 5 ft 7 in.');
      expect(ask('5 km in miles').text, '5 km = 3.1 miles.');
      expect(ask('bmi for 80 kg 175 cm').stats.first.value, '26.1');
    });

    test('weight trend and pace to goal', () {
      final d = data(
        weights: [
          WeightEntry(
            dateKey: '2026-11-25',
            weightKg: 76.2,
            recordedAt: DateTime(2026, 11, 25),
          ),
          WeightEntry(
            dateKey: '2026-12-22',
            weightKg: 74.5,
            recordedAt: DateTime(2026, 12, 22),
          ),
        ],
      );
      final r = ask('my weight trend', d);
      expect(r.stats.first.value, '−1.7 kg');
      expect(r.text, contains('69.5 kg in about'));
      expect(
        ask('how much weight have i lost').text,
        contains('two weigh-ins'),
      );
    });
  });

  group('Exercises', () {
    test('finder by muscle and equipment starts with well-known lifts', () {
      final chest = ask('chest workout');
      expect(chest.text.split('\n').first, contains('Barbell Bench Press'));
      final biceps = ask('biceps exercises with dumbbells');
      for (final line
          in biceps.text.split('\n').where((l) => l.startsWith('• '))) {
        expect(line, contains('Curl'));
        expect(line, contains('(Dumbbell)'));
      }
      expect(
        ask('best exercise for glutes').text.split('\n').first,
        contains('Hip Thrust'),
      );
      final home = ask('home leg exercises');
      expect(home.text, contains('Bodyweight Squat'));
      expect(home.text, isNot(contains('Barbell')));
      final tri = ask('triceps exercises');
      expect(tri.text, isNot(contains('Hyperextension')));
      expect(ask('kettlebell workout').title, 'Kettlebell exercises');
    });

    test('alternatives keep the muscle and change the kit', () {
      final r = ask('alternative to bench press');
      expect(r.title, 'Instead of Barbell Bench Press - Medium Grip');
      expect(r.text, contains('Dumbbell Bench Press'));
      expect(
        ask('substitute for squats at home').text,
        contains('Bodyweight Squat'),
      );
    });

    test('exercise history: last time, best set and progress', () {
      final bench = named('Barbell Bench Press - Medium Grip');
      WorkoutSession s(String id, DateTime at, double kg) => WorkoutSession(
        id: id,
        routineId: 'r',
        routineName: 'Push',
        startedAt: at,
        finishedAt: at.add(const Duration(hours: 1)),
        setLogs: [
          WorkoutSetLog(
            exerciseId: bench.id,
            setIndex: 0,
            reps: 8,
            weightKg: kg,
            completed: true,
          ),
        ],
        elapsedSeconds: 3600,
        estimatedCalories: 300,
      );
      final d = data(
        sessions: [
          s('a', DateTime(2026, 12, 15, 18), 60),
          s('b', DateTime(2026, 12, 22, 18), 62.5),
        ],
      );
      final r = ask('last time i did bench press', d);
      expect(r.text, contains('Last done yesterday: 62.5 kg × 8'));
      expect(r.text, contains('up 4%'));
      expect(ask('my bench press progress').text, contains('No sets'));
    });

    test('how-to answers stay short and use the familiar exercise', () {
      final r = ask('how to do bench press');
      expect(r.title, 'Barbell Bench Press - Medium Grip');
      expect(r.text.split('\n')[2].length, lessThan(160));
    });
  });

  test('the old Smart chat model file is recognised for cleanup', () {
    expect(LegacyCleanup.isLegacyModel('Qwen3-0.6B.litertlm'), isTrue);
    expect(LegacyCleanup.isLegacyModel('qwen3-0.6b.litertlm.part'), isTrue);
    expect(LegacyCleanup.isLegacyModel('avatar_1797684673561.jpg'), isFalse);
    expect(LegacyCleanup.isLegacyModel('fitone_settings.hive'), isFalse);
  });

  testWidgets('one tap logs the food, Undo removes it, weight saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        bundledFoodsProvider.overrideWith((ref) async => foods),
        shippedExercisesProvider.overrideWith((ref) async => library),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(390, 1600),
              disableAnimations: true,
            ),
            child: Scaffold(body: CoachSheet()),
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.runAsync(() => container.read(bundledFoodsProvider.future));
    await tester.pumpAndSettle();

    Future<void> say(String q) async {
      await tester.enterText(find.byType(TextField), q);
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();
    }

    await say('log 2 chapati for dinner');
    expect(find.text('Log to Dinner'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Log to Dinner'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    final logs = container.read(foodLogProvider);
    expect(logs.single.mealSlot, MealSlot.dinner);
    expect(logs.single.servings, 2);
    expect(
      find.textContaining('Logged Whole Wheat Chapati to dinner: 228 kcal'),
      findsOneWidget,
    );

    await tester.runAsync(() async {
      await tester.tap(find.text('Undo'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(container.read(foodLogProvider), isEmpty);
    expect(find.text('Removed. Nothing else changed.'), findsOneWidget);

    await say('my weight is 74.2');
    await tester.runAsync(() async {
      await tester.tap(find.text('Save 74.2 kg'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(container.read(weightEntriesProvider).last.weightKg, 74.2);
    expect(find.textContaining('Saved 74.2 kg for today'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
