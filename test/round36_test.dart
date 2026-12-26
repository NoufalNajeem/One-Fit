import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/widgets/undo_snack_bar.dart';
import 'package:fit_one/features/coach/coach_sheet.dart';
import 'package:fit_one/features/today/today_screen.dart';
import 'package:fit_one/features/workouts/exercise_progress_sheet.dart';
import 'package:fit_one/features/workouts/move_guide.dart';
import 'package:fit_one/features/workouts/session_player_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fit_one/core/utils/coach_wellbeing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.resetForTests();
    await FitStorage.saveProfile(
      UserProfile.initial().copyWith(
        name: 'Noufal Najeem',
        weightKg: 74.5,
        heightCm: 170,
        onboardingComplete: true,
      ),
    );
  });

  testWidgets('every message bar counts down 3, 2, 1 and goes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                fitSnackBar(
                  content: const Text('Food logged'),
                  action: SnackBarAction(label: 'Undo', onPressed: () {}),
                ),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Food logged'), findsOneWidget);
    expect(find.byType(UndoCountdown), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Food logged'), findsNothing);
  });

  testWidgets(
    'Kai talks on its own line above the greeting, changing every few seconds',
    (tester) async {
      kaiAutoTalk = true;
      CoachButton.resetHello();
      addTearDown(() => kaiAutoTalk = false);
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 900),
            disableAnimations: true,
          ),
          child: ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const Scaffold(body: TodayScreen(isWide: false)),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump(const Duration(milliseconds: 100));
      final first = find.descendant(
        of: find.byType(KaiTicker),
        matching: find.byType(Text),
      );
      final firstText = tester.widget<Text>(first).data!;
      // From 11 PM to 4 AM Kai only says good night (no introduction).
      if (!CoachBedtime.isLate(DateTime.now().hour)) {
        expect(firstText, contains("I'm Kai"));
      }
      // Above the greeting, and not covering it.
      final greeting = find.textContaining(
        RegExp(r'^Good (morning|afternoon|evening|night), Noufal$'),
      );
      final bubble = tester.getRect(first);
      expect(bubble.bottom, lessThanOrEqualTo(tester.getRect(greeting).top));
      // A new line after a few seconds.
      await tester.pump(KaiTicker.every);
      await tester.pump();
      final next = tester.widget<Text>(first).data!;
      expect(next, isNot(firstText));
      // No overlay bubble on Today: the ticker is the one voice.
      expect(find.text(firstText), findsNothing);
    },
  );

  List<Exercise> library() => (jsonDecode(
    File('assets/data/exercises.json').readAsStringSync(),
  ) as List).whereType<Map>().map(Exercise.fromMap).toList();

  Future<void> pumpApp(
    WidgetTester tester,
    Widget home, {
    double h = 1400,
  }) async {
    tester.view.physicalSize = Size(390, h);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: Size(390, h), disableAnimations: true),
        child: ProviderScope(
          child: MaterialApp(theme: AppTheme.light(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();
  }

  testWidgets(
    'every exercise is open; finished ones close and move to the bottom',
    (tester) async {
      final all = library();
      final list = [
        for (final n in [
          'Incline Dumbbell Press',
          'Dumbbell Flyes',
          'Side Lateral Raise',
        ])
          all.firstWhere((e) => e.name == n),
      ];
      final session = WorkoutSession(
        id: 's',
        routineId: 'r',
        routineName: 'Push',
        dayLabel: 'Push',
        startedAt: DateTime.now(),
        setLogs: [
          for (final e in list)
            for (var i = 0; i < 2; i++)
              WorkoutSetLog(
                exerciseId: e.id,
                setIndex: i,
                reps: 10,
                completed: false,
              ),
        ],
        elapsedSeconds: 0,
        estimatedCalories: 0,
      );
      await pumpApp(
        tester,
        SessionPlayerScreen(
          session: session,
          exercises: list,
          includeWarmup: false,
        ),
      );
      await tester.tap(find.text('Start workout'));
      await tester.pumpAndSettle();
      expect(find.text('Finish workout'), findsNWidgets(2));
      // All three open: 2 set rows each.
      expect(find.byTooltip('Mark set done'), findsNWidgets(6));
      // Closing one shows its summary line; tapping it opens it again.
      await tester.tap(find.byTooltip('Close Side Lateral Raise'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Mark set done'), findsNWidgets(4));
      expect(find.text('0 of 2 sets'), findsOneWidget);
      await tester.tap(find.text('Side Lateral Raise'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Mark set done'), findsNWidgets(6));
      // Finishing the first exercise closes it and moves it to the bottom.
      final first = list.first.name;
      await tester.tap(find.byTooltip('Mark set done').at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Mark set done').at(0));
      await tester.pumpAndSettle();
      expect(find.text('Done, 2 sets'), findsOneWidget);
      expect(find.byTooltip('Mark set done'), findsNWidgets(4));
      expect(
        tester.getTopLeft(find.text(first)).dy,
        greaterThan(tester.getTopLeft(find.text('Side Lateral Raise')).dy),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('stretch list opens a stretch with demo, hold timer and steps', (
    tester,
  ) async {
    final all = library();
    final s = [
      for (final id in ['cd_chest_stretch', 'cd_childs_pose'])
        all.firstWhere((e) => e.id == id),
    ];
    await pumpApp(tester, StretchListPage(stretches: s));
    expect(find.text('2 stretches, about 1 min'), findsOneWidget);
    await tester.tap(find.text(s.first.name));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.byType(MotionDemo), findsOneWidget);
    expect(find.text('Start position'), findsOneWidget);
    // Reduced motion: the button steps to the end position.
    await tester.tap(find.byTooltip('Next position'));
    await tester.pump();
    expect(find.text('End position'), findsOneWidget);
    expect(find.text('Hold timer'), findsOneWidget);
    await tester.tap(find.text('Start hold'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('28 s'), findsOneWidget);
    await tester.tap(find.text('Next stretch'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 2'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.byTooltip('Close stretching'), findsOneWidget);
  });

  testWidgets('stretching can be skipped, and closed from any stretch', (
    tester,
  ) async {
    final all = library();
    final s = [
      for (final id in ['cd_chest_stretch', 'cd_childs_pose'])
        all.firstWhere((e) => e.id == id),
    ];
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => StretchListPage.open(context, s),
            child: const Text('summary'),
          ),
        ),
      ),
    );
    // Skip from the list.
    await tester.tap(find.text('summary'));
    await tester.pumpAndSettle();
    expect(find.text('Skip stretching'), findsOneWidget);
    await tester.tap(find.text('Skip stretching'));
    await tester.pumpAndSettle();
    expect(find.byType(StretchListPage), findsNothing);
    // Close from a stretch: back to where it started, past the list.
    await tester.tap(find.text('summary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start stretching'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Close stretching'));
    await tester.pumpAndSettle();
    expect(find.byType(StretchListPage), findsNothing);
    expect(find.byType(MoveDetailPage), findsNothing);
    expect(find.text('summary'), findsOneWidget);
    // Skip stretching from a stretch works the same way.
    await tester.tap(find.text('summary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start stretching'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip stretching'));
    await tester.pumpAndSettle();
    expect(find.byType(MoveDetailPage), findsNothing);
    expect(find.byType(StretchListPage), findsNothing);
    expect(find.text('summary'), findsOneWidget);
  });

  group('Move demos', () {
    tearDown(() => MotionDemo.shown.value = true);
    const paths = [
      'assets/exercises/cd_chest_stretch_0.webp',
      'assets/exercises/cd_chest_stretch_1.webp',
    ];

    Future<void> pumpDemos(WidgetTester tester, {required bool still}) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: Column(
                children: [
                  MotionDemo(paths: paths, maxHeight: 150),
                  MotionDemo(paths: paths, maxHeight: 150),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump();
    }

    testWidgets(
      'close hides every demo and is remembered; Show demo brings them back',
      (tester) async {
        await pumpDemos(tester, still: true);
        expect(find.byTooltip('Hide demo'), findsNWidgets(2));
        await tester.tap(find.byTooltip('Hide demo').first);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        expect(find.text('Demo hidden'), findsNWidgets(2));
        expect(FitStorage.loadMoveDemosOn(), isFalse);
        await tester.tap(find.text('Show demo').first);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        expect(find.byTooltip('Hide demo'), findsNWidgets(2));
        expect(FitStorage.loadMoveDemosOn(), isTrue);
      },
    );

    testWidgets('a demo plays three times, then pauses by itself', (
      tester,
    ) async {
      await pumpDemos(tester, still: false);
      expect(find.byTooltip('Pause demo'), findsNWidgets(2));
      // One step: the end position.
      await tester.pump(MotionDemo.frameTime);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('End position'), findsNWidgets(2));
      // After three plays it stops on the start position.
      for (var i = 0; i < MotionDemo.plays * 2; i++) {
        await tester.pump(MotionDemo.frameTime);
      }
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byTooltip('Play demo'), findsNWidgets(2));
      expect(find.text('Start position'), findsNWidgets(2));
      // Play watches again; pause stops.
      await tester.tap(find.byTooltip('Play demo').first);
      await tester.pump();
      expect(find.byTooltip('Pause demo'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause demo'));
      await tester.pump();
      expect(find.byTooltip('Play demo'), findsNWidgets(2));
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('exercise details use the same demo, with play and close', (
    tester,
  ) async {
    final ex = library().firstWhere((e) => e.name == 'Bodyweight Squat');
    expect(ex.imageAssetPaths.length, 2, reason: 'a two-photo move');
    await pumpApp(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showExerciseDetailAndProgress(context, ex),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(MotionDemo), findsOneWidget);
    expect(find.byTooltip('Hide demo'), findsOneWidget);
    expect(find.byTooltip('Next position'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide demo'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    expect(find.text('Show demo'), findsOneWidget);
    MotionDemo.shown.value = true;
  });
}
