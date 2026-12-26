import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/cycle_provider.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/features/workouts/move_guide.dart';
import 'package:fit_one/features/workouts/session_player_screen.dart';
import 'package:fit_one/core/utils/workout_log_order.dart';
import 'package:fit_one/features/workouts/active_workout_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Round 41: the workout screen (warm-up header on one line, no demo in
/// the set log). Its own file: a started workout leaves app-wide state.
void main() {
  late CycleRelief relief;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    relief = CycleRelief.fromMap(
      jsonDecode(File('assets/data/cycle_relief.json').readAsStringSync())
          as Map,
    );
  });

  setUp(() async {
    await FitStorage.resetForTests();
    await FitStorage.saveProfile(
      UserProfile.initial().copyWith(
        name: 'Anu',
        sex: BiologicalSex.female,
        onboardingComplete: true,
      ),
    );
    await FitStorage.savePermissionsPrompted();
  });

  List<Exercise> library() => (jsonDecode(
    File('assets/data/exercises.json').readAsStringSync(),
  ) as List).whereType<Map>().map(Exercise.fromMap).toList();

  /// Pumps frames and lets real async work (assets, Hive) finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget home, {
    double w = 390,
    double h = 1400,
  }) async {
    tester.view.physicalSize = Size(w, h);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: Size(w, h), disableAnimations: true),
        child: ProviderScope(
          overrides: [cycleReliefProvider.overrideWith((ref) async => relief)],
          child: MaterialApp(theme: AppTheme.light(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await settle(tester);
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  group('workout screen', () {
    WorkoutSession session(List<Exercise> list) => WorkoutSession(
      id: 's',
      routineId: 'r',
      routineName: 'Push',
      dayLabel: 'Push',
      startedAt: DateTime.now(),
      setLogs: [
        for (final e in list)
          WorkoutSetLog(
            exerciseId: e.id,
            setIndex: 0,
            reps: 10,
            completed: false,
          ),
      ],
      elapsedSeconds: 0,
      estimatedCalories: 0,
    );

    List<Exercise> push() {
      final all = library();
      return [
        for (final n in ['Incline Dumbbell Press', 'Dumbbell Flyes'])
          all.firstWhere((e) => e.name == n),
      ];
    }

    testWidgets('Skip warm-up sits on the same line as Dynamic warm-up', (
      tester,
    ) async {
      final list = push();
      final c = await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SessionPlayerScreen(
                    session: session(list),
                    exercises: list,
                    includeWarmup: true,
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        w: 360,
      );
      // The warm-up moves come from the full exercise list.
      await tester.runAsync(() => c.read(bundledExercisesProvider.future));
      await tester.tap(find.text('open'));
      await settle(tester);
      await tester.tap(find.text('Start workout'));
      await settle(tester);
      final title = find.text('Dynamic warm-up');
      final skip = find.text('Skip warm-up');
      expect(title, findsOneWidget);
      expect(skip, findsOneWidget);
      expect(
        (tester.getCenter(title).dy - tester.getCenter(skip).dy).abs(),
        lessThan(16),
      );
      expect(tester.getCenter(skip).dx, greaterThan(180));
      expect(find.textContaining(' of '), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    });

    testWidgets('the set log has no demo; "1 set" reads right', (tester) async {
      final list = push();
      await pump(
        tester,
        SessionPlayerScreen(
          session: session(list),
          exercises: list,
          includeWarmup: false,
        ),
      );
      await tester.tap(find.text('Start workout'));
      await settle(tester);
      expect(find.byType(MotionDemo), findsNothing);
      await tester.tap(find.byTooltip('Close Dumbbell Flyes'));
      await settle(tester);
      expect(find.text('0 of 1 set'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    });
  });

  test('log order: to-do first as planned, finished last in finish order', () {
    final all = library();
    final ex = [
      for (final n in [
        'Incline Dumbbell Press',
        'Dumbbell Flyes',
        'Side Lateral Raise',
      ])
        all.firstWhere((e) => e.name == n),
    ];
    WorkoutSetLog log(Exercise e, int i, {DateTime? at}) => WorkoutSetLog(
      exerciseId: e.id,
      setIndex: i,
      reps: 10,
      completed: at != null,
      completedAt: at,
    );
    final t = DateTime(2026, 12, 24, 18);
    // Nothing done: planned order.
    expect(workoutLogOrder(ex, [for (final e in ex) log(e, 0)]), ex);
    // Third finished first, then the first: both go last, in that order.
    final order = workoutLogOrder(ex, [
      log(ex[0], 0, at: t.add(const Duration(minutes: 10))),
      log(ex[1], 0),
      log(ex[2], 0, at: t),
    ]);
    expect(order.map((e) => e.name), [
      'Dumbbell Flyes',
      'Side Lateral Raise',
      'Incline Dumbbell Press',
    ]);
    // Half done stays with the to-do ones.
    expect(
      workoutLogOrder(ex, [
        log(ex[0], 0, at: t),
        log(ex[0], 1),
        log(ex[1], 0),
        log(ex[2], 0),
      ]),
      ex,
    );
  });

  test('bar clock matches the workout screen', () {
    expect(workoutTimer(54), '00:54');
    expect(workoutTimer(3181), '53:01');
    expect(workoutTimer(3909), '1:05:09');
  });
}
