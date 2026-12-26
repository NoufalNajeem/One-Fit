import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/services/online_exercise_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/coach_engine.dart';
import 'package:fit_one/core/utils/exercise_search.dart';
import 'package:fit_one/core/utils/health_vitals_math.dart';
import 'package:fit_one/core/widgets/exercise_thumb.dart';
import 'package:fit_one/core/widgets/robot_icon.dart';
import 'package:fit_one/features/coach/coach_sheet.dart';
import 'package:fit_one/features/nutrition/log_food_sheet.dart';
import 'package:fit_one/features/nutrition/meal_builder_sheet.dart';
import 'package:fit_one/features/workouts/exercise_picker_sheet.dart';
import 'package:fit_one/features/workouts/workouts_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

final _wgerPage = {
  'count': 3,
  'results': [
    {
      'id': 695,
      'category': {'id': 12, 'name': 'Back'},
      'equipment': [
        {'id': 1, 'name': 'Cable machine'},
      ],
      'translations': [
        {'language': 1, 'name': 'Latziehen breit', 'description': ''},
        {
          'language': 2,
          'name': 'Wide-grip Pulldown',
          'description':
              '<ol><li>Sit down and grip the bar wide.</li>'
              '<li>Pull it to your chest.</li></ol>',
        },
      ],
    },
    {
      'id': 9,
      'category': {'id': 10, 'name': 'Abs'},
      'equipment': <Object>[],
      'translations': [
        {
          'language': 2,
          'name': 'Hollow Hold',
          'description': '<p>Lie on your back. Lift legs and shoulders.</p>',
        },
      ],
    },
    {
      'id': 10,
      'category': {'id': 10, 'name': 'Abs'},
      'equipment': <Object>[],
      'translations': [
        {'language': 1, 'name': 'Nur Deutsch', 'description': ''},
      ],
    },
  ],
};

class _FakeOnline implements OnlineExerciseSource {
  _FakeOnline(this.result);

  final OnlineExerciseLookup result;
  final queries = <String>[];

  @override
  Future<OnlineExerciseLookup> search(String query) async {
    queries.add(query);
    return result;
  }
}

void main() {
  late List<Exercise> library;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    library = (jsonDecode(
      File('assets/data/exercises.json').readAsStringSync(),
    ) as List).whereType<Map>().map(Exercise.fromMap).toList();
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  group('wger online exercises', () {
    test('English names only, steps from the list, muscle and equipment', () {
      final list = WgerParser.parse(_wgerPage);
      expect(list.map((e) => e.name), ['Wide-grip Pulldown', 'Hollow Hold']);
      final pull = list.first;
      expect(pull.id, 'custom_ex_wger_695');
      expect(pull.isCustom, isTrue);
      expect(pull.muscleGroup, MuscleGroup.back);
      expect(pull.category, WorkoutCategory.gym);
      expect(pull.equipment, 'Cable machine');
      expect(pull.instructions.take(2), [
        'Sit down and grip the bar wide.',
        'Pull it to your chest.',
      ]);
      final hollow = list[1];
      expect(hollow.muscleGroup, MuscleGroup.core);
      expect(hollow.category, WorkoutCategory.home);
      expect(hollow.instructions.first, 'Lie on your back.');
    });

    test('network problems become a plain message', () async {
      final down = WgerExerciseSource(
        client: MockClient((_) async => http.Response('nope', 503)),
      );
      final r = await down.search('pulldown');
      expect(r.exercises, isEmpty);
      expect(r.problem, contains('503'));
      final ok = WgerExerciseSource(
        client: MockClient((req) async {
          expect(req.url.host, 'wger.de');
          expect(req.url.queryParameters['name__search'], 'pulldown');
          return http.Response(jsonEncode(_wgerPage), 200);
        }),
      );
      expect((await ok.search('pulldown')).exercises, hasLength(2));
      expect((await ok.search('p')).exercises, isEmpty);
    });
  });

  group('equipment variants and search spellings', () {
    test('MAG grips, cable flies by height, EZ bar and rope moves exist', () {
      final names = library.map((e) => e.name).toSet();
      for (final n in [
        'Lat Pulldown (MAG Grip, Wide)',
        'Lat Pulldown (MAG Grip, Medium)',
        'Lat Pulldown (MAG Grip, Close)',
        'Cable Fly High to Low (Lower Chest)',
        'Cable Fly Middle (Mid Chest)',
        'Cable Fly Low to High (Upper Chest)',
        'Overhead Triceps Extension (Cable, Straight Bar)',
        'Overhead Triceps Extension (Barbell)',
        'Overhead Triceps Extension (EZ Bar)',
        'Cable Rope Overhead Triceps Extension',
        'Preacher Curl (EZ Bar)',
      ]) {
        expect(names, contains(n));
      }
    });

    test('dumbell, z bar, tricep and pull down find the right moves', () {
      List<String> top(String q) =>
          ExerciseSearch.filter(library, q).take(8).map((e) => e.name).toList();
      expect(top('z bar curl'), contains('EZ-Bar Curl'));
      expect(
        top('overhead tricep'),
        contains('Overhead Triceps Extension (EZ Bar)'),
      );
      expect(
        top('lat pull down mag'),
        contains('Lat Pulldown (MAG Grip, Wide)'),
      );
      expect(top('dumbell fly'), contains('Dumbbell Flyes'));
      expect(
        top('cable fly lower chest').first,
        'Cable Fly High to Low (Lower Chest)',
      );
    });
  });

  test('a watch that reports a device id is shown as Watch', () {
    expect(
      HealthVitalsMath.appName('J4455ea6fd3e03810a5dbdf30637e8b94'),
      'Watch',
    );
    expect(HealthVitalsMath.appName('com.noisefit'), 'Noise');
    expect(HealthVitalsMath.appName('com.example.walker'), 'Walker');
  });

  testWidgets('the exercise picker searches online and saves the pick', (
    tester,
  ) async {
    final online = _FakeOnline(
      OnlineExerciseLookup(WgerParser.parse(_wgerPage)),
    );
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = ProviderContainer(
      overrides: [
        shippedExercisesProvider.overrideWith((ref) async => library),
        onlineExerciseSourceProvider.overrideWithValue(online),
      ],
    );
    addTearDown(container.dispose);
    Exercise? picked;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 1400),
          disableAnimations: true,
        ),
        child: UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async =>
                        picked = await showExercisePicker(context),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.tap(find.text('open'));
    for (var i = 0; i < 40 && find.byType(TextField).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'zzqx hollow');
    await tester.pumpAndSettle();
    expect(find.text('No exercise found'), findsOneWidget);
    await tester.tap(find.text('Search online for "zzqx hollow"'));
    await tester.pumpAndSettle();
    expect(online.queries, ['zzqx hollow']);
    expect(find.text('Found online (wger.de)'), findsOneWidget);
    await tester.tap(find.text('Hollow Hold'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();
    expect(picked?.name, 'Hollow Hold');
    expect(
      container.read(customExercisesProvider).map((e) => e.name),
      contains('Hollow Hold'),
    );
  });

  group('keyboard does not flash shut on search', () {
    // The keyboard opening hides the fields above the search box. That must
    // not rebuild the box (which dropped focus and closed the keyboard again).
    Future<ValueNotifier<double>> pumpWithKeyboard(
      WidgetTester tester,
      Widget home,
    ) async {
      final kb = ValueNotifier<double>(0);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ValueListenableBuilder<double>(
          valueListenable: kb,
          builder: (_, v, _) => MediaQuery(
            data: MediaQueryData(
              size: const Size(390, 844),
              disableAnimations: true,
              viewInsets: EdgeInsets.only(bottom: v),
            ),
            child: ProviderScope(
              overrides: [
                shippedExercisesProvider.overrideWith((ref) async => library),
              ],
              child: MaterialApp(theme: AppTheme.dark(), home: home),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      return kb;
    }

    Future<void> typeWithKeyboard(
      WidgetTester tester,
      ValueNotifier<double> kb,
      Finder field,
    ) async {
      await tester.tap(field);
      await tester.pump();
      final before = tester.state<EditableTextState>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      kb.value = 300;
      await tester.pumpAndSettle();
      final after = tester.state<EditableTextState>(
        find.descendant(of: field, matching: find.byType(EditableText)),
      );
      expect(identical(before, after), isTrue, reason: 'box was rebuilt');
      expect(after.widget.focusNode.hasFocus, isTrue);
      await tester.enterText(field, 'mag');
      await tester.pumpAndSettle();
      expect(after.widget.focusNode.hasFocus, isTrue);
      expect(find.text('mag'), findsOneWidget);
    }

    testWidgets('routine builder search', (tester) async {
      final kb = await pumpWithKeyboard(tester, const WorkoutsScreen());
      await tester.tap(find.text('New routine'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add exercises').first);
      await tester.pumpAndSettle();
      await typeWithKeyboard(
        tester,
        kb,
        find.widgetWithText(TextField, 'Search exercise, muscle or equipment'),
      );
      expect(find.text('Lat Pulldown (MAG Grip, Wide)'), findsOneWidget);
    });

    testWidgets('editor keeps name and days; exercises picked on own page', (
      tester,
    ) async {
      await pumpWithKeyboard(tester, const WorkoutsScreen());
      await tester.tap(find.text('New routine'));
      await tester.pumpAndSettle();
      expect(find.text('Routine name'), findsOneWidget);
      expect(find.text('Exercises (0)'), findsOneWidget);
      // The search lives on its own full page, so the editor never jumps.
      expect(
        find.widgetWithText(TextField, 'Search exercise, muscle or equipment'),
        findsNothing,
      );
      await tester.tap(find.text('Add exercises').first);
      await tester.pumpAndSettle();
      final search = find.widgetWithText(
        TextField,
        'Search exercise, muscle or equipment',
      );
      await tester.enterText(search, 'mag');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lat Pulldown (MAG Grip, Wide)'));
      await tester.pumpAndSettle();
      // Results stay put after picking one.
      await tester.tap(find.text('Lat Pulldown (MAG Grip, Close)'));
      await tester.pumpAndSettle();
      expect(find.text('Done (2)'), findsOneWidget);
      await tester.tap(find.text('Done (2)'));
      await tester.pumpAndSettle();
      // Back on the editor: list folded to a one-line summary.
      expect(find.text('Exercises (2)'), findsOneWidget);
      expect(find.text('Routine name'), findsOneWidget);
      expect(
        find.byTooltip('Remove Lat Pulldown (MAG Grip, Wide)'),
        findsNothing,
      );
      expect(find.text('+ 1 more'), findsOneWidget);
      await tester.tap(find.text('+ 1 more'));
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Remove Lat Pulldown (MAG Grip, Wide)'),
        findsOneWidget,
      );
      expect(find.text('Save routine'), findsOneWidget);
      // Open list: drag handles to reorder.
      expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));
      final handle = find.byType(ReorderableDragStartListener).first;
      final g = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(0, 15));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pumpAndSettle();
      expect(find.text('1. Lat Pulldown (MAG Grip, Close)'), findsOneWidget);
    });

    testWidgets('the tick next to the name saves it', (tester) async {
      await FitStorage.saveRoutine(
        WorkoutRoutine(
          id: 'routine_x',
          name: 'Pull 1',
          exerciseIds: const ['lat_pulldown_mag_wide'],
          weekdays: const [DateTime.monday],
          preferredHour: 18,
          preferredMinute: 0,
          createdAt: DateTime(2026, 12, 1),
        ),
      );
      await pumpWithKeyboard(tester, const WorkoutsScreen());
      await tester.tap(find.text('Pull 1'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      // The name shows once, in the bar.
      expect(find.text('Pull 1'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit routine'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Routine name'),
        'Monday pull',
      );
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('Save name'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.text('Name saved'), findsOneWidget);
      expect(
        FitStorage.loadRoutines().firstWhere((r) => r.id == 'routine_x').name,
        'Monday pull',
      );
    });

    testWidgets('opening a routine shows drag handles and Edit; order saves', (
      tester,
    ) async {
      await FitStorage.saveRoutine(
        WorkoutRoutine(
          id: 'routine_pull',
          name: 'Pull 1',
          exerciseIds: const [
            'lat_pulldown_mag_wide',
            'seated_cable_row_mag_close',
            'cable_face_pull_rope',
          ],
          weekdays: const [DateTime.monday],
          preferredHour: 18,
          preferredMinute: 0,
          createdAt: DateTime(2026, 12, 1),
        ),
      );
      await pumpWithKeyboard(tester, const WorkoutsScreen());
      await tester.tap(find.text('Pull 1'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('The timer starts when you press Start.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Edit routine'), findsOneWidget);
      expect(find.text('Drag the handle to change the order.'), findsOneWidget);
      // Drag the first exercise below the second.
      final handle = find.byType(ReorderableDragStartListener).first;
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 16));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      final saved = FitStorage.loadRoutines().firstWhere(
        (r) => r.id == 'routine_pull',
      );
      expect(saved.exerciseIds.first, 'seated_cable_row_mag_close');
      expect(
        saved.exerciseIds.indexOf('lat_pulldown_mag_wide'),
        greaterThan(0),
      );
      expect(saved.exerciseIds, hasLength(3));
      // Edit opens the routine editor.
      await tester.tap(find.byTooltip('Edit routine'));
      await tester.pumpAndSettle();
      expect(find.text('Edit routine'), findsWidgets);
      expect(find.text('Save changes'), findsOneWidget);
    });

    testWidgets('build a meal search', (tester) async {
      final kb = await pumpWithKeyboard(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showMealBuilderSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await typeWithKeyboard(
        tester,
        kb,
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              (w.decoration?.hintText ?? '').startsWith('Search foods'),
        ),
      );
    });
  });

  testWidgets('the food sheet keeps day and meal chips on one swipeable line', (
    tester,
  ) async {
    const egg = FoodItem(
      id: 'egg',
      name: 'Eggs, whole, hard-boiled',
      category: 'Protein',
      servingLabel: '2 large eggs (100 g)',
      servingGrams: 100,
      calories: 155,
      proteinG: 13,
      carbsG: 1,
      fatG: 11,
      note: 'USDA FDC: bioavailable protein plus choline, riboflavin, and lutein.',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          disableAnimations: true,
          padding: EdgeInsets.only(top: 24, bottom: 16),
        ),
        child: ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Consumer(
              builder: (context, ref, _) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => showLogFoodSheet(context, ref, egg, () {}),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // Day and meal choices are one swipeable line each.
    expect(find.text('Snacks', skipOffstage: false), findsOneWidget);
    final today = tester.getRect(find.text('Today'));
    final dinner = tester.getRect(find.text('Dinner'));
    expect((today.center.dy - dinner.center.dy).abs(), greaterThan(30));
    expect(
      tester.getRect(find.text('Breakfast')).center.dy,
      closeTo(
        tester.getRect(find.text('Snacks', skipOffstage: false)).center.dy,
        1,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  group('Ask Fit One knows more', () {
    late List<FoodItem> foods;
    setUpAll(() {
      foods = (jsonDecode(
        File('assets/data/foods.json').readAsStringSync(),
      ) as List).cast<Map>().map(FoodItem.fromMap).toList();
    });

    CoachData data({List<WorkoutSession> sessions = const []}) => CoachData(
      name: 'Noufal',
      now: DateTime(2026, 12, 22, 18),
      goal: GoalType.lose,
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
      weightKg: 80,
      goalWeightKg: 75,
      foods: foods,
      exercises: library,
      sessions: sessions,
      heightCm: 172,
      bmr: 1750,
      tdee: 2400,
      paceKgPerWeek: -0.5,
      yesterdayKcal: 1800,
      yesterdayProtein: 120,
      yesterdaySteps: 9000,
      yesterdayWaterMl: 2500,
    );

    test('log water from a sentence', () {
      expect(CoachEngine.waterToLog('add 500 ml water'), 500);
      expect(CoachEngine.waterToLog('drank 2 glasses'), 500);
      expect(CoachEngine.waterToLog('log 1 litre of water'), 1000);
      expect(CoachEngine.waterToLog('how much water'), isNull);
      final r = CoachEngine.answer('add 500 ml water', data());
      expect(r.actions.single.kind, CoachActionKind.logWater);
      expect(r.actions.single.amountMl, 500);
    });

    test('food lookup with numbers and a Log button', () {
      final r = CoachEngine.answer('calories in puttu', data());
      expect(r.title, contains('Puttu'));
      expect(r.stats.map((s) => s.label), containsAll(['kcal', 'Protein']));
      expect(r.actions.single.kind, CoachActionKind.logFood);
      expect(CoachEngine.answer('is porotta healthy', data()).title, isNotNull);
      expect(
        CoachEngine.answer('calories in porotta', data()).title,
        'Malabar Parotta',
      );
    });

    test('exercise how-to from the library', () {
      final r = CoachEngine.answer('how to do a lat pulldown', data());
      expect(r.title, contains('Pulldown'));
      expect(r.text, startsWith('1. '));
      expect(r.stats.first.label, 'Muscle');
    });

    test('facts, body numbers, goal, yesterday, week, help', () {
      expect(CoachEngine.answer('is creatine safe', data()).title, 'Creatine');
      expect(
        CoachEngine.answer('how much protein should I eat', data()).title,
        'How much protein',
      );
      final body = CoachEngine.answer('what is my bmi', data());
      expect(body.stats.first.value, '27.0');
      expect(body.text, contains('South Asians'));
      final goal = CoachEngine.answer('how long to reach my goal', data());
      expect(goal.text, contains('about 10 weeks'));
      expect(
        CoachEngine.answer('how was yesterday', data()).text,
        contains('1,800 kcal'),
      );
      expect(CoachEngine.answer('protein?', data()).text, contains('g to go'));
      expect(CoachEngine.answer('help', data()).title, 'What I can do');
    });

    test('greets back and makes small talk', () {
      final hi = CoachEngine.answer('hi', data());
      expect(hi.text, startsWith('Good evening, Noufal! 👋'));
      expect(hi.topic, CoachTopic.greeting);
      expect(CoachEngine.answer('Hello!', data()).topic, CoachTopic.greeting);
      expect(
        CoachEngine.answer('good morning', data()).topic,
        CoachTopic.greeting,
      );
      expect(
        CoachEngine.answer('how are you', data()).text,
        contains('charged'),
      );
      expect(CoachEngine.answer('bye', data()).text, contains('See you'));
      expect(CoachEngine.answer('ok', data()).topic, CoachTopic.smallTalk);
      expect(CoachEngine.answer('who are you', data()).title, "Hi, I'm Kai 👋");
      expect(
        CoachEngine.answer('what can you do', data()).title,
        'What I can do',
      );
      // "which" contains "hi" but is not a greeting.
      expect(
        CoachEngine.answer('which muscle should I train', data()).topic,
        CoachTopic.trainToday,
      );
    });

    test('follow-ups use the previous answer', () {
      final puttu = CoachEngine.answer('calories in puttu', data());
      expect(puttu.foodId, isNotNull);
      final other = CoachEngine.answer(
        'what about porotta',
        data(),
        previous: puttu,
      );
      expect(other.title, 'Malabar Parotta');
      final healthy = CoachEngine.answer(
        'is it healthy',
        data(),
        previous: other,
      );
      expect(healthy.title, 'Malabar Parotta');
      final log = CoachEngine.answer('log it', data(), previous: other);
      expect(log.actions.single.kind, CoachActionKind.logFood);
      final steps = CoachEngine.answer('steps to go', data());
      expect(
        CoachEngine.answer('and yesterday?', data(), previous: steps).title,
        'Yesterday',
      );
      final summary = CoachEngine.answer('summary', data());
      expect(
        CoachEngine.answer('tell me more', data(), previous: summary).topic,
        CoachTopic.improve,
      );
      final pull = CoachEngine.answer('how to do a lat pulldown', data());
      expect(
        CoachEngine.answer(
          'what about face pull',
          data(),
          previous: pull,
        ).title,
        contains('Face Pull'),
      );
    });

    test('what to train picks the muscle trained least this week', () {
      final chest = library.firstWhere(
        (e) => e.muscleGroup == MuscleGroup.chest,
      );
      final session = WorkoutSession(
        id: 's',
        routineId: 'r',
        routineName: 'Push',
        startedAt: DateTime(2026, 12, 21, 18),
        finishedAt: DateTime(2026, 12, 21, 19),
        setLogs: [
          for (var i = 0; i < 6; i++)
            WorkoutSetLog(
              exerciseId: chest.id,
              setIndex: i,
              reps: 10,
              weightKg: 40,
              completed: true,
            ),
        ],
      );
      final r = CoachEngine.answer(
        'what should I train today',
        data(sessions: [session]),
      );
      expect(r.title, isNot(contains('chest')));
      expect(r.actions.single.kind, CoachActionKind.openWorkouts);
      final best = CoachEngine.answer(
        'my personal records',
        data(sessions: [session]),
      );
      expect(best.text, contains('40 kg'));
    });

    testWidgets('the chat opens with topics and answers a tap', (tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 1400),
            disableAnimations: true,
          ),
          child: ProviderScope(
            overrides: [
              shippedExercisesProvider.overrideWith((ref) async => library),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const Scaffold(body: CoachSheet()),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pumpAndSettle();
      expect(find.text('Kai'), findsOneWidget);
      expect(find.textContaining('👋'), findsOneWidget);
      expect(find.text('Workout'), findsOneWidget);
      expect(find.text('Try asking'), findsOneWidget);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Try asking'), findsNothing);
      expect(find.textContaining('Here is your day so far'), findsOneWidget);
      expect(find.byTooltip('New chat'), findsOneWidget);
    });
  });

  testWidgets('the robot lifts a barbell, and stays still with motion off', (
    tester,
  ) async {
    Future<void> pump(bool reduce) => tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Center(child: AnimatedRobotIcon(size: 48)),
          ),
        ),
      ),
    );
    await pump(true);
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump();
    expect(tester.widget<RobotIcon>(find.byType(RobotIcon)).lift, isNull);
    await pump(false);
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      tester.widget<RobotIcon>(find.byType(RobotIcon)).lift,
      greaterThan(0.5),
    );
    await tester.pump(const Duration(milliseconds: 3000));
    expect(tester.widget<RobotIcon>(find.byType(RobotIcon)).lift, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('exercise pictures are still images', (tester) async {
    final ex = library.firstWhere((e) => e.imageAssetPaths.isNotEmpty);
    String shown() =>
        ((tester.widget<Image>(find.byType(Image)).image as ResizeImage)
                    .imageProvider
                as AssetImage)
            .assetName;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: ExerciseThumb(exercise: ex)),
        ),
      ),
    );
    expect(shown(), ex.imageAssetPaths.first);
    await tester.pump(const Duration(seconds: 3));
    expect(shown(), ex.imageAssetPaths.first);
  });
}
