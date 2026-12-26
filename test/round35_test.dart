import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/activity_provider.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/coach_hello.dart';
import 'package:fit_one/core/utils/custom_split.dart';
import 'package:fit_one/core/utils/workout_analytics.dart';
import 'package:fit_one/core/widgets/macro_intake.dart';
import 'package:fit_one/features/coach/coach_sheet.dart';
import 'package:fit_one/features/today/today_screen.dart';
import 'package:fit_one/features/workouts/custom_split_page.dart';
import 'package:fit_one/features/workouts/weekly_plan_editor_sheet.dart';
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

  Future<ProviderContainer> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 1000),
          disableAnimations: true,
        ),
        child: ProviderScope(
          child: MaterialApp(theme: AppTheme.dark(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump(const Duration(milliseconds: 100));
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  group('Custom split', () {
    test('each focus gets a starter list; rest and custom start empty', () {
      for (final f in SplitFocus.values) {
        final list = CustomSplit.exercisesFor(f);
        if (f == SplitFocus.rest || f == SplitFocus.custom) {
          expect(list, isEmpty);
        } else {
          expect(list.length, greaterThanOrEqualTo(3), reason: f.label);
        }
      }
      // Every exercise id exists in the library.
      final ids = File('assets/data/exercises.json').readAsStringSync();
      for (final f in SplitFocus.values) {
        for (final p in CustomSplit.exercisesFor(f)) {
          expect(ids, contains('"${p.exerciseId}"'), reason: p.exerciseId);
        }
      }
    });

    test('labels map back to a focus; summary counts days', () {
      expect(CustomSplit.focusFor('Push', isRestDay: false), SplitFocus.push);
      expect(
        CustomSplit.focusFor('leg day', isRestDay: false),
        SplitFocus.legs,
      );
      expect(
        CustomSplit.focusFor('Full body', isRestDay: false),
        SplitFocus.fullBody,
      );
      expect(
        CustomSplit.focusFor('Glutes and abs', isRestDay: false),
        SplitFocus.custom,
      );
      expect(CustomSplit.focusFor('Push', isRestDay: true), SplitFocus.rest);
      final days = [
        for (var d = 1; d <= 7; d++)
          CustomSplitDay(
            weekday: d,
            focus: d.isOdd ? SplitFocus.upper : SplitFocus.rest,
          ),
      ];
      expect(CustomSplit.summary(days), '4 training days, 3 rest days');
    });

    test('saving keeps a day\'s own exercises when its label stays', () {
      const mine = [
        PlannedExercise(
          exerciseId: 'pushups',
          targetSets: 5,
          targetRepsMin: 20,
          targetRepsMax: 30,
          restSeconds: 30,
        ),
      ];
      final days = [
        const CustomSplitDay(
          weekday: 1,
          focus: SplitFocus.push,
          existing: mine,
        ),
        const CustomSplitDay(
          weekday: 2,
          focus: SplitFocus.legs,
          existing: mine,
        ),
        const CustomSplitDay(
          weekday: 3,
          focus: SplitFocus.custom,
          name: 'Glutes',
        ),
        for (var d = 4; d <= 7; d++)
          CustomSplitDay(weekday: d, focus: SplitFocus.rest),
      ];
      final plan = CustomSplit.build(
        days,
        previousLabels: const {1: 'Push', 2: 'Pull'},
      );
      List<String> ids(List<PlannedExercise> l) => [
        for (final p in l) p.exerciseId,
      ];
      expect(plan.days[0].plannedExercises, mine, reason: 'Push stayed Push');
      expect(
        ids(plan.days[1].plannedExercises),
        ids(CustomSplit.exercisesFor(SplitFocus.legs)),
        reason: 'Pull became Legs',
      );
      expect(plan.days[2].dayLabel, 'Glutes');
      expect(plan.days[3].isRestDay, isTrue);
      expect(plan.days[3].dayLabel, 'Rest day');
    });

    testWidgets('build your own split from the starter sheet and save it', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late WidgetRef widgetRef;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 1800),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: Consumer(
                  builder: (context, ref, _) {
                    widgetRef = ref;
                    return TextButton(
                      onPressed: () =>
                          showStarterSplitPickerSheet(context, ref),
                      child: const Text('open'),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Build your own split'), findsOneWidget);
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.byType(CustomSplitPage), findsOneWidget);
      expect(find.text('Monday'), findsOneWidget);
      expect(find.text('Sunday'), findsOneWidget);

      Finder chip(String day, String label) => find.descendant(
        of: find.ancestor(of: find.text(day), matching: find.byType(Card)),
        matching: find.widgetWithText(ChoiceChip, label),
      );
      await tester.tap(chip('Monday', 'Push'));
      await tester.pump();
      await tester.tap(chip('Tuesday', 'Pull'));
      await tester.pump();
      // Custom is at the end of Wednesday's swipeable line.
      await tester.dragUntilVisible(
        chip('Wednesday', 'Custom'),
        find.descendant(
          of: find.ancestor(
            of: find.text('Wednesday'),
            matching: find.byType(Card),
          ),
          matching: find.byType(Scrollable),
        ),
        const Offset(-200, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(chip('Wednesday', 'Custom'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'Day name'),
        'Glutes',
      );
      await tester.pump();
      expect(find.textContaining('training day'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.text('Save split'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      // The page closes; the message bar is still counting down.
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final week = widgetRef.read(weeklyDayPlansProvider);
      expect(week[0].displayLabel, 'Push');
      expect(week[0].effectivePlannedExercises, isNotEmpty);
      expect(week[1].displayLabel, 'Pull');
      expect(week[2].displayLabel, 'Glutes');
      expect(find.textContaining('Custom split saved'), findsOneWidget);
      expect(WorkoutAnalytics.weekdayNames.length, 7);
    });
  });

  group('Robot hello', () {
    test('Kai greets with its name, then nudges from today\'s numbers', () {
      final tips = CoachHello.tips(
        name: 'Noufal Najeem',
        hour: 19,
        kcalLeft: 841,
        proteinLeft: 117,
        anyFoodLogged: true,
        waterMl: 1350,
        waterGoalMl: 3450,
        steps: 5238,
        stepGoal: 10000,
        todayPlan: 'Legs',
      );
      final lines = tips.map((t) => t.text).toList();
      expect(lines.first, "Good evening, Noufal! I'm Kai 🌙");
      expect(lines, contains('841 kcal left today'));
      expect(lines, contains('117 g protein to go. Need ideas? 🥚'));
      expect(lines, contains('Drink a glass of water 💧 1,350 of 3,450 ml'));
      expect(lines, contains('5,238 steps. 4,762 to go 💪'));
      expect(lines, contains('Today is Legs day 💪 Ready?'));
      expect(lines, contains('Check your daily summary 📋'));
      // Each nudge asks the chat something when tapped.
      expect(
        tips.firstWhere((t) => t.text.startsWith('117 g')).ask,
        'High protein foods',
      );
      final morning = CoachHello.tips(
        name: '',
        hour: 8,
        kcalLeft: 2000,
        proteinLeft: 150,
        anyFoodLogged: false,
        waterMl: 4000,
        waterGoalMl: 3000,
        steps: 12000,
        stepGoal: 10000,
        sleepMinutes: 412,
      ).map((t) => t.text).toList();
      expect(morning.first, "Good morning! I'm Kai ☀️");
      expect(morning, contains("Log your breakfast 🍳 I'll do the maths"));
      expect(morning.any((l) => l.startsWith('Drink')), isFalse);
      expect(morning, contains('Step goal done! 12,000 steps 🎉'));
      expect(morning, contains('You slept 6 h 52 min 😴'));
    });

    testWidgets(
      'on a title bar, Kai speaks left of the robot (like Today), then goes quiet',
      (tester) async {
        CoachButton.autoHello = true;
        CoachButton.resetHello();
        addTearDown(() {
          CoachButton.autoHello = false;
          CoachButton.resetHello();
        });
        await pump(
          tester,
          Scaffold(
            appBar: AppBar(
              title: const Text('Workouts'),
              actions: const [CoachButton()],
            ),
          ),
        );
        expect(find.textContaining('Noufal'), findsNothing);
        await tester.pump(const Duration(milliseconds: 1300));
        // The bubble's line: "I'm Kai" by day, a good-night line after
        // 11 PM.
        final bubble = find.byWidgetPredicate(
          (w) => w is Text && w.maxLines == 2 && w.data != 'Workouts',
        );
        expect(bubble, findsOneWidget);
        if (!CoachBedtime.isLate(DateTime.now().hour)) {
          expect(find.textContaining("I'm Kai"), findsOneWidget);
        }
        // Beside the robot, on its left, at the same height.
        final robot = tester.getRect(find.byTooltip('Ask Kai'));
        final hello = tester.getRect(bubble);
        expect(hello.right, lessThan(robot.left));
        expect((hello.center.dy - robot.center.dy).abs(), lessThan(14));
        await tester.pump(const Duration(seconds: 6));
        await tester.pump();
        expect(bubble, findsNothing);
        // Not again straight away on the same page.
        await pump(
          tester,
          Scaffold(appBar: AppBar(actions: const [CoachButton()])),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(find.textContaining('Noufal'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  testWidgets('the Walk ring fills by steps against the step goal', (
    tester,
  ) async {
    final container = await pump(
      tester,
      const Scaffold(body: TodayScreen(isWide: false)),
    );
    final ring = tester.widget<StatRing>(
      find.byWidgetPredicate((w) => w is StatRing && w.label == 'Walk'),
    );
    final steps = container.read(activityProvider).todaySteps;
    final goal = container.read(userProfileProvider).dailyStepGoal;
    expect(ring.progress, steps / goal);
    expect(ring.unit, 'km');
    expect(ring.caption, matches(RegExp(r'^of \d+\.\d km$')));
  });

  test('the notification chime ships on Android and iOS', () {
    final android = File('android/app/src/main/res/raw/fitone_chime.wav');
    final ios = File('ios/Runner/fitone_chime.wav');
    expect(android.existsSync(), isTrue);
    expect(ios.existsSync(), isTrue);
    expect(android.readAsBytesSync().sublist(0, 4), 'RIFF'.codeUnits);
    expect(
      File('android/app/src/main/res/raw/keep.xml').readAsStringSync(),
      contains('@raw/fitone_chime'),
    );
    expect(
      File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync(),
      contains('fitone_chime.wav in Resources'),
    );
    final service = File('lib/core/services/notification_service.dart')
        .readAsStringSync();
    expect(
      RegExp('sound: _chime').allMatches(service).length,
      greaterThanOrEqualTo(10),
    );
  });
}
