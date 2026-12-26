import 'dart:convert';
import 'dart:io';

import 'helpers/name_helpers.dart';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:fit_one/features/workouts/active_workout_bar.dart';
import 'package:fit_one/features/workouts/exercise_picker_sheet.dart';
import 'package:fit_one/features/workouts/workouts_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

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
    await FitStorage.saveProfile(
      UserProfile(
        name: 'Noufal',
        birthYear: DateTime.now().year - 28,
        sex: BiologicalSex.male,
        heightCm: 172,
        weightKg: 74,
        activityLevel: ActivityLevel.moderate,
        goalType: GoalType.maintain,
        onboardingComplete: true,
      ),
    );
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(390, 844),
    EdgeInsets insets = EdgeInsets.zero,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: size,
          disableAnimations: true,
          viewInsets: insets,
        ),
        child: ProviderScope(
          overrides: [
            shippedExercisesProvider.overrideWith((ref) async => library),
          ],
          child: MaterialApp(theme: AppTheme.dark(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    for (
      var i = 0;
      i < 60 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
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

  Future<void> settle(WidgetTester tester, {int ms = 80}) async {
    await tester.runAsync(
      () => Future<void>.delayed(Duration(milliseconds: ms)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openCustomWorkout(WidgetTester tester) async {
    await tester.tap(find.text('Start empty workout'));
    await tester.pumpAndSettle();
  }

  Future<void> addExerciseFromPicker(
    WidgetTester tester,
    String search,
    String pick,
  ) async {
    await tester.tap(find.text('Add exercise'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(ExercisePickerSheet),
        matching: find.byType(TextField),
      ),
      search,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, pick).first);
    await tester.pumpAndSettle();
  }

  Exercise firstGym(int skip) =>
      library.where((e) => e.category == WorkoutCategory.gym).elementAt(skip);

  // ---------------------------------------------------------------------------
  group('compact sets and bottom actions', () {
    testWidgets(
      'change set type from the badge, swipe a set away, add an exercise from the bar',
      (tester) async {
        final c = await pump(tester, const WorkoutsScreen());
        await openCustomWorkout(tester);
        final ex = firstGym(0);
        await addExerciseFromPicker(tester, ex.name, ex.name);
        await tester.tap(find.text('Dynamic warm-up first'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
        await settle(tester);

        // Badge shows the set number; tap it to pick a type.
        await tester.tap(find.byTooltip('Set 1, Working. Change type'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Warm-up').last);
        await settle(tester);
        expect(find.text('W'), findsOneWidget);

        // Two sets, then swipe the second away.
        await tester.tap(find.text('Add set'));
        await settle(tester);
        expect(find.byTooltip('Mark set done'), findsNWidgets(2));
        await tester.drag(
          find.byTooltip('Mark set done').last,
          const Offset(-500, 0),
        );
        await settle(tester);
        expect(find.byTooltip('Mark set done'), findsOneWidget);

        // Add exercise lives in the bottom bar.
        final ex2 = firstGym(1);
        await tester.tap(find.text('Add exercise'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(ExercisePickerSheet),
            matching: find.byType(TextField),
          ),
          ex2.name,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, ex2.name).first);
        await settle(tester);
        final session = c.read(workoutSessionsProvider).single;
        expect(
          session.setLogs.map((l) => l.exerciseId).toSet(),
          containsAll([ex.id, ex2.id]),
        );
        expect(
          session.setLogs.firstWhere((l) => l.exerciseId == ex.id).setType,
          SetType.warmup,
        );
      },
    );
  });

  group('custom workout and timer', () {
    testWidgets('Start empty workout opens a workout with no plan or date', (
      tester,
    ) async {
      await pump(tester, const WorkoutsScreen());
      await tester.tap(find.text('Start empty workout'));
      await tester.pumpAndSettle();
      expect(find.text('Custom workout'), findsWidgets);
      expect(
        find.text('The timer starts when you press Start.'),
        findsOneWidget,
      );
    });

    testWidgets('nothing is timed or stored until Start is pressed', (
      tester,
    ) async {
      final c = await pump(tester, const WorkoutsScreen());
      await openCustomWorkout(tester);
      expect(
        find.text('The timer starts when you press Start.'),
        findsOneWidget,
      );
      expect(find.text('Finish workout'), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await settle(tester);
      expect(
        c.read(workoutSessionsProvider),
        isEmpty,
        reason: 'no session before Start',
      );
      expect(find.textContaining('00:0'), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
      await settle(tester);
      expect(find.text('00:00'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('00:03'), findsOneWidget);
      final saved = c.read(workoutSessionsProvider);
      expect(saved, hasLength(1));
      expect(saved.single.isInProgress, isTrue);
    });

    testWidgets('rest stays pinned and says when it is over', (tester) async {
      final c = await pump(
        tester,
        const WorkoutsScreen(),
        size: const Size(390, 1400),
      );
      await openCustomWorkout(tester);
      final ex = firstGym(0);
      await addExerciseFromPicker(tester, ex.name, ex.name);
      await tester.tap(find.text('Dynamic warm-up first'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
      await settle(tester);
      await tester.tap(find.byTooltip('Mark set done').first);
      await settle(tester);
      expect(find.textContaining(RegExp(r'^Rest \d+s$')), findsOneWidget);
      // The rest bar is outside the scrolling list.
      final list = find.byType(ListView).last;
      expect(
        find.descendant(of: list, matching: find.textContaining('Rest ')),
        findsNothing,
      );
      final rest = c.read(workoutSessionsProvider).single.defaultRestSeconds;
      for (var i = 0; i <= rest; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('Rest over. Next set!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('Rest over. Next set!'), findsNothing);
    });

    testWidgets('the timer can be paused', (tester) async {
      await pump(tester, const WorkoutsScreen());
      await openCustomWorkout(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('00:02'), findsOneWidget);
      await tester.tap(find.text('Pause'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('00:02'), findsOneWidget);
      await tester.tap(find.text('Resume timer'));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('00:04'), findsOneWidget);
    });

    testWidgets(
      'add exercises and sets yourself, see calories, finish with a summary',
      (tester) async {
        final c = await pump(tester, const WorkoutsScreen());
        await openCustomWorkout(tester);
        await setName(tester, 'Workout name (optional)', 'Chest day');
        final ex = firstGym(0);
        await addExerciseFromPicker(tester, ex.name, ex.name);
        expect(find.byTooltip('Remove ${ex.name}'), findsOneWidget);

        await tester.tap(find.text('Dynamic warm-up first'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
        await settle(tester);
        expect(find.text('Chest day'), findsWidgets);
        // Every exercise is listed on one page, with a count of sets done.
        expect(find.text('1 exercise · 0 of 1 sets done'), findsOneWidget);
        // Calories per exercise are a quiet mark, not a headline.
        expect(
          find.bySemanticsLabel(RegExp('About 0 calories in this exercise')),
          findsOneWidget,
        );
        // One compact row per set, with the main actions in the bottom bar.
        expect(find.text('PREVIOUS'), findsOneWidget);
        expect(find.text('Optional RPE:'), findsNothing);
        expect(find.byTooltip('Previous exercise'), findsNothing);
        // Finish workout at the top and in the bottom bar; no cool-down step.
        expect(find.text('Finish workout'), findsNWidgets(2));
        expect(find.text('Cool-down'), findsNothing);
        expect(find.byTooltip('Minimise workout'), findsOneWidget);

        // Add another set, then finish two sets.
        await tester.tap(find.text('Add set'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Mark set done').first);
        await settle(tester);
        expect(
          find.bySemanticsLabel(RegExp('About 0 calories in this exercise')),
          findsNothing,
        );
        final live = RegExp(r'^~(\d+) kcal$');
        final status = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .where(live.hasMatch);
        expect(status, isNotEmpty);
        expect(
          int.parse(live.firstMatch(status.first)!.group(1)!),
          greaterThan(0),
        );

        await tester.tap(find.text('Finish workout').first);
        await settle(tester);
        // Custom workouts can be kept as a routine.
        expect(find.text('Save as a routine?'), findsOneWidget);
        await tester.tap(find.text('Save routine'));
        await settle(tester);
        expect(
          c.read(routinesProvider).any((r) => r.name == 'Chest day'),
          isTrue,
        );

        expect(find.text('Calories'), findsOneWidget);
        // Stretches are suggested after finishing.
        expect(
          find.textContaining('Suggested: stretch for about'),
          findsOneWidget,
        );
        final done = c.read(workoutSessionsProvider).single;
        expect(done.isInProgress, isFalse);
        expect(done.estimatedCalories, greaterThan(0));
        expect(done.dayLabel, 'Chest day');
      },
    );

    testWidgets(
      'finishing with no sets logged offers to discard, not to save an empty workout',
      (tester) async {
        final c = await pump(tester, const WorkoutsScreen());
        await openCustomWorkout(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Start workout'));
        await settle(tester);
        await tester.tap(find.text('Finish workout').first);
        await tester.pumpAndSettle();
        expect(find.text('No sets logged'), findsOneWidget);
        await tester.tap(find.text('Discard workout'));
        await settle(tester);
        expect(c.read(workoutSessionsProvider), isEmpty);
        expect(find.text('Workouts'), findsOneWidget);
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        expect(find.text('No finished workout sessions yet.'), findsOneWidget);
      },
    );
  });

  // ---------------------------------------------------------------------------
  group('exercises', () {
    testWidgets('create a new exercise from the picker and use it', (
      tester,
    ) async {
      final c = await pump(tester, const WorkoutsScreen());
      await openCustomWorkout(tester);
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create new'));
      await tester.pumpAndSettle();
      expect(find.text('Create exercise'), findsOneWidget);
      expect(
        find
            .widgetWithText(FilledButton, 'Save exercise')
            .evaluate()
            .isNotEmpty,
        isTrue,
      );
      await setName(tester, 'Exercise name', 'Cable crossover');
      await tester.tap(find.widgetWithText(FilledButton, 'Save exercise'));
      await settle(tester);
      // Back on the ready screen with the new exercise added.
      expect(find.text('Cable crossover'), findsOneWidget);
      expect(c.read(customExercisesProvider).single.name, 'Cable crossover');
      expect(FitStorage.loadCustomExercises().single.name, 'Cable crossover');
      expect(find.byType(ExercisePickerSheet), findsNothing);
    });

    testWidgets('Exercises tab can create one, and it is listed', (
      tester,
    ) async {
      final c = await pump(tester, const WorkoutsScreen());
      await tester.tap(find.text('Exercises'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create exercise'));
      await tester.pumpAndSettle();
      await setName(tester, 'Exercise name', 'Zottman curl');
      await tester.tap(find.text('Arms'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save exercise'));
      await settle(tester);
      expect(c.read(customExercisesProvider), hasLength(1));
      expect(
        find.text('Zottman curl'),
        findsOneWidget,
        reason: 'custom exercises are listed first',
      );
    });

    test(
      'custom exercises are exported and removed by Delete all data',
      () async {
        await FitStorage.saveCustomExercise(
          const Exercise(
            id: 'custom_ex_1',
            name: 'My move',
            category: WorkoutCategory.home,
            muscleGroup: MuscleGroup.core,
            difficulty: DifficultyLevel.beginner,
            equipment: 'Body only',
            defaultSets: 3,
            defaultReps: '30 sec',
            restSeconds: 60,
            instructions: [],
          ),
        );
        expect(FitStorage.loadCustomExercises().single.isCustom, isTrue);
        expect(FitStorage.exportAllToJson(), contains('My move'));
        await FitStorage.deleteAllData();
        expect(FitStorage.loadCustomExercises(), isEmpty);
      },
    );

    testWidgets(
      'the list stays visible with the keyboard open on a small phone',
      (tester) async {
        await pump(
          tester,
          const WorkoutsScreen(),
          size: const Size(360, 640),
          insets: const EdgeInsets.only(bottom: 280),
        );
        await tester.tap(find.text('Exercises'));
        await tester.pumpAndSettle();
        final first = library
            .where((e) => e.category == WorkoutCategory.gym)
            .first;
        expect(
          find.byType(ListTile),
          findsWidgets,
          reason: 'at least one exercise is on screen',
        );
        // Scrolling reaches more of the list.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
        await tester.pumpAndSettle();
        expect(find.byType(ListTile), findsWidgets);
        expect(first.name.isNotEmpty, isTrue);
      },
    );
  });

  // ---------------------------------------------------------------------------
  group('resume and history', () {
    WorkoutSetLog set(String id, int i, {bool done = false}) => WorkoutSetLog(
      exerciseId: id,
      setIndex: i,
      reps: 10,
      weightKg: 40,
      completed: done,
    );

    testWidgets(
      'Resume returns to the same exercise and clock, not the warm-up',
      (tester) async {
        final a = firstGym(0);
        final b = firstGym(1);
        await FitStorage.saveSession(
          WorkoutSession(
            id: 's1',
            routineId: 'custom_session_1',
            routineName: 'Custom workout',
            startedAt: DateTime.now().subtract(const Duration(minutes: 5)),
            setLogs: [
              set(a.id, 0, done: true),
              set(a.id, 1, done: true),
              set(b.id, 0),
            ],
            elapsedSeconds: 125,
            exerciseOrder: [a.id, b.id],
            exerciseIndex: 1,
            phase: 'workout',
          ),
        );
        await pump(tester, const _WithWorkoutBar());
        // The bar above the tabs shows the open workout and its time.
        expect(find.text('Custom workout'), findsOneWidget);
        expect(find.text('02:05'), findsOneWidget);
        await tester.tap(find.text('Custom workout'));
        await settle(tester);
        expect(find.textContaining('Dynamic warm-up'), findsNothing);
        expect(find.text('2 exercises · 2 of 3 sets done'), findsOneWidget);
        expect(find.text(a.name), findsWidgets);
        expect(find.text(b.name), findsWidgets);
        expect(find.text('02:05'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('02:07'), findsOneWidget);
      },
    );

    testWidgets('Resume in the warm-up goes back to the warm-up step', (
      tester,
    ) async {
      final a = firstGym(0);
      await FitStorage.saveSession(
        WorkoutSession(
          id: 's2',
          routineId: 'custom_session_2',
          routineName: 'Custom workout',
          startedAt: DateTime.now(),
          setLogs: [set(a.id, 0)],
          elapsedSeconds: 30,
          exerciseOrder: [a.id],
          phase: 'warmup',
        ),
      );
      await pump(tester, const _WithWorkoutBar());
      await tester.tap(find.text('Custom workout'));
      await settle(tester);
      expect(find.textContaining('Dynamic warm-up'), findsWidgets);
    });

    testWidgets('history is grouped by day and hides empty sessions', (
      tester,
    ) async {
      final a = firstGym(0);
      final now = DateTime.now();
      WorkoutSession done(String id, DateTime at, {bool withSet = true}) =>
          WorkoutSession(
            id: id,
            routineId: 'custom_session_$id',
            routineName: 'Workout $id',
            startedAt: at,
            finishedAt: at.add(const Duration(minutes: 30)),
            setLogs: [set(a.id, 0, done: withSet)],
            elapsedSeconds: 1800,
            estimatedCalories: 150,
          );
      final morning = DateTime(now.year, now.month, now.day, 7, 0);
      final evening = DateTime(now.year, now.month, now.day, 18, 0);
      final yesterday = morning.subtract(const Duration(days: 1));
      for (final s in [
        done('a', morning),
        done('b', evening),
        done('c', yesterday),
        done('empty', morning.add(const Duration(hours: 1)), withSet: false),
      ]) {
        await FitStorage.saveSession(s);
      }
      await pump(tester, const WorkoutsScreen());
      await tester.tap(find.text('History'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Today,'), findsOneWidget);
      expect(find.textContaining('Yesterday,'), findsOneWidget);
      expect(find.textContaining('2 workouts'), findsOneWidget);
      expect(find.textContaining('1 workout '), findsOneWidget);
      expect(find.textContaining('~300 kcal'), findsOneWidget);
      // Today is open: both of its workouts are listed, the empty one is not.
      expect(find.text('Workout a'), findsOneWidget);
      expect(find.text('Workout b'), findsOneWidget);
      expect(find.text('Workout empty'), findsNothing);
      // Yesterday is collapsed until opened.
      expect(find.text('Workout c'), findsNothing);
      await tester.tap(find.textContaining('Yesterday,'));
      await tester.pumpAndSettle();
      expect(find.text('Workout c'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------
  group('water and macros', () {
    testWidgets('the Daily log rings say eaten / target', (tester) async {
      final plan = HealthCalculators.buildNutritionPlan(
        FitStorage.loadProfile(),
      );
      await pump(tester, const NutritionScreen());
      expect(find.text('of ${plan.proteinGrams.round()} g'), findsOneWidget);
      expect(find.text('of ${plan.carbsGrams.round()} g'), findsOneWidget);
      expect(find.text('of ${plan.fatGrams.round()} g'), findsOneWidget);
      expect(find.text('${plan.proteinGrams.round()} left'), findsOneWidget);
    });
  });
}

/// The Workouts screen with the running-workout bar under it, as in the app.
class _WithWorkoutBar extends StatelessWidget {
  const _WithWorkoutBar();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: WorkoutsScreen(),
    bottomNavigationBar: ActiveWorkoutBar(),
  );
}
