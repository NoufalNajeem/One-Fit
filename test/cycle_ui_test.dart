import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/cycle_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/cycle_provider.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/cycle_calculator.dart';
import 'package:fit_one/core/utils/cycle_reminders.dart';
import 'package:fit_one/features/cycle/cycle_screen.dart';
import 'package:fit_one/features/cycle/exercise_video_sheet.dart';
import 'package:fit_one/features/cycle/pose_figure.dart';
import 'package:fit_one/features/cycle/relief_hub_screen.dart';
import 'package:fit_one/features/cycle/today_cycle_card.dart';
import 'package:fit_one/features/profile/settings_cards.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late CycleRelief relief;
  late List<FoodItem> foods;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    relief = CycleRelief.fromMap(
      jsonDecode(File('assets/data/cycle_relief.json').readAsStringSync())
          as Map,
    );
    foods = (jsonDecode(
      File('assets/data/foods.json').readAsStringSync(),
    ) as List).cast<Map>().map(FoodItem.fromMap).toList();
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
  });

  DateTime today() => CycleCalculator.dateOnly(DateTime.now());

  List<Override> overrides() => [
    cycleReliefProvider.overrideWith((ref) async => relief),
    bundledFoodsProvider.overrideWith((ref) async => foods),
  ];

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget home, {
    double h = 1600,
  }) async {
    tester.view.physicalSize = Size(390, h);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: Size(390, h), disableAnimations: true),
        child: ProviderScope(
          overrides: overrides(),
          child: MaterialApp(theme: AppTheme.light(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  Future<void> setUpCycle(
    ProviderContainer c, {
    required int daysAgo,
    int length = 28,
  }) async {
    await c
        .read(cycleProvider.notifier)
        .completeSetup(
          lastStart: CycleCalculator.addDays(today(), -daysAgo),
          cycleLength: length,
          periodLength: 5,
          irregular: false,
          notifyBefore: true,
          notifyExpected: true,
          discreet: true,
        );
  }

  group('data', () {
    test('every relief food links to a real food or has its own numbers', () {
      final ids = {for (final f in foods) f.id};
      for (final f in relief.foods) {
        if (f.foodId != null) expect(ids, contains(f.foodId), reason: f.name);
        expect(f.kcal, greaterThanOrEqualTo(0));
        expect(f.nutrients, isNotEmpty);
      }
      expect(
        relief.foods.where((f) => f.kerala).length,
        greaterThanOrEqualTo(5),
      );
    });

    test('every move has a pose, steps, breathing and a comfort note', () {
      expect(relief.exercises.length, 7);
      for (final e in relief.exercises) {
        expect(PoseLibrary.frames.keys, contains(e.poseId), reason: e.name);
        expect(e.steps.length, greaterThanOrEqualTo(3));
        expect(e.inhaleSeconds, greaterThan(0));
        expect(e.comfortNote, isNotEmpty);
      }
      expect(
        relief.phases.map((p) => p.phase).toSet(),
        CyclePhase.values.toSet(),
      );
      expect(relief.seeDoctor, isNotEmpty);
    });

    test(
      'breathing follows the move: inhale then exhale, pose in then out',
      () {
        final e = relief.exercises.firstWhere((x) => x.id == 'childs_pose');
        var b = breathAt(e, 0);
        expect((b.inhale, b.secondsLeft, b.pose), (true, 4, 0.0));
        b = breathAt(e, 4000);
        expect(b.inhale, isFalse);
        expect(b.pose, 1.0);
        b = breathAt(e, 7000);
        expect(b.secondsLeft, 3);
        expect(breathAt(e, 10000).inhale, isTrue, reason: 'next breath');
      },
    );
  });

  group('reminders', () {
    final status = CycleCalculator.status(
      settings: const CycleSettings(enabled: true),
      periods: [CyclePeriodRange(start: DateTime(2026, 12, 1))],
      today: DateTime(2026, 12, 10),
    );

    test('3 days before and on the day, at 9 AM, discreet by default', () {
      final plan = CycleReminders.plan(
        settings: const CycleSettings(enabled: true),
        status: status,
        now: DateTime(2026, 12, 10, 12),
      );
      expect(plan.map((r) => r.when), [
        DateTime(2026, 12, 26, 9),
        DateTime(2026, 12, 29, 9),
      ]);
      expect(plan.every((r) => r.title == 'Fit One check-in'), isTrue);
      expect(plan.any((r) => r.body.contains('eriod')), isFalse);
    });

    test(
      'explicit text when discreet is off; past or switched-off ones skipped',
      () {
        final plan = CycleReminders.plan(
          settings: const CycleSettings(
            enabled: true,
            discreet: false,
            notifyExpected: false,
          ),
          status: status,
          now: DateTime(2026, 12, 10),
        );
        expect(plan.single.title, 'Period expected in about 3 days');
        expect(
          CycleReminders.plan(
            settings: const CycleSettings(enabled: true),
            status: status,
            now: DateTime(2026, 12, 27),
          ).single.id,
          CycleReminders.expectedId,
        );
        expect(
          CycleReminders.plan(
            settings: const CycleSettings(),
            status: status,
            now: DateTime(2026, 12, 1),
          ),
          isEmpty,
        );
      },
    );
  });

  group('state', () {
    test(
      'setup, logging, spotting vs flow, not yet, export and delete-all',
      () async {
        final c = ProviderContainer(overrides: overrides());
        addTearDown(c.dispose);
        await setUpCycle(c, daysAgo: 10);
        var st = c.read(cycleStatusProvider)!;
        expect(st.day, 11);
        expect(c.read(cycleProvider).settings.enabled, isTrue);
        final n = c.read(cycleProvider.notifier);
        // Spotting today: still day 11.
        await n.logDay(
          CycleDailyLog(
            dateKey: FitStorage.dateKey(today()),
            flow: FlowLevel.spotting,
            symptoms: const {CycleSymptom.cramps},
          ),
        );
        expect(c.read(cycleStatusProvider)!.day, 11);
        expect(c.read(cycleProvider).logs.length, 1);
        // Heavy flow today: Day 1.
        await n.startPeriod(today());
        st = c.read(cycleStatusProvider)!;
        expect(st.day, 1);
        expect(st.onPeriod, isTrue);
        expect(c.read(cycleProvider).logs.values.single.symptoms, {
          CycleSymptom.cramps,
        });
        await n.endPeriod(today());
        expect(c.read(cycleProvider).periods.last.end, today());
        await n.notYet(today());
        expect(
          c.read(cycleProvider).settings.notYetDate,
          FitStorage.dateKey(today()),
        );
        // Stored, exported, and wiped by delete-all.
        expect(FitStorage.loadCyclePeriods().length, 2);
        final export = jsonDecode(FitStorage.exportAllToJson()) as Map;
        expect((export['cycle'] as Map)['periods'], hasLength(2));
        await c.read(userProfileProvider.notifier).deleteAllData();
        expect(FitStorage.loadCyclePeriods(), isEmpty);
        expect(c.read(cycleProvider).hasData, isFalse);
      },
    );
  });

  group('screens', () {
    testWidgets('no data: a setup prompt', (tester) async {
      await pump(tester, const CycleScreen());
      expect(find.text('Track your cycle'), findsOneWidget);
      await tester.tap(find.text('Set up in 30 seconds'));
      await tester.pumpAndSettle();
      expect(find.text('Last period started'), findsOneWidget);
      expect(find.text('Discreet notifications'), findsOneWidget);
      await tester.ensureVisible(find.text('Save'));
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });
      await tester.pumpAndSettle();
      expect(find.text('Cycle day'), findsOneWidget);
    });

    testWidgets('ring, headline, calendar, today card and history', (
      tester,
    ) async {
      final c = await pump(tester, const CycleScreen());
      await tester.runAsync(() => setUpCycle(c, daysAgo: 10));
      await tester.pumpAndSettle();
      expect(find.text('11'), findsWidgets);
      expect(find.text('Period in 18 days'), findsOneWidget);
      expect(find.text('This week'), findsOneWidget);
      expect(find.textContaining('phase'), findsWidgets);
      expect(find.text('Training'), findsOneWidget);
      expect(find.text('Pain relief hub'), findsOneWidget);
      expect(find.text('Period history'), findsOneWidget);
      // Month view.
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Next month'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('due: asks if it started; Not yet hides it; Yes starts Day 1', (
      tester,
    ) async {
      final c = await pump(tester, const CycleScreen());
      await tester.runAsync(() => setUpCycle(c, daysAgo: 29));
      await tester.pumpAndSettle();
      expect(find.text('1 day late. Period may start soon'), findsOneWidget);
      expect(find.text('Has your period started?'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text('Not yet'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pumpAndSettle();
      expect(find.text('Has your period started?'), findsNothing);
      await tester.runAsync(
        () => c.read(cycleProvider.notifier).startPeriod(today()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Period day 1'), findsOneWidget);
      expect(find.text('My period ended today'), findsOneWidget);
    });

    testWidgets('the log sheet: flow on a new day starts Day 1', (
      tester,
    ) async {
      final c = await pump(tester, const CycleScreen());
      await tester.runAsync(() => setUpCycle(c, daysAgo: 20));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log today'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Spotting does not start a new cycle'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Medium'));
      await tester.pump();
      expect(
        find.text('This starts a new period: today becomes Day 1.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilterChip, 'Cramps'));
      await tester.pump();
      await tester.ensureVisible(find.text('Save'));
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });
      await tester.pumpAndSettle();
      expect(c.read(cycleStatusProvider)!.day, 1);
      expect(c.read(cycleProvider).logs.values.single.symptoms, {
        CycleSymptom.cramps,
      });
      // Cramps today: the training tip goes gentle.
      expect(find.textContaining('Go gentle today'), findsOneWidget);
    });

    testWidgets(
      'relief hub: + Log adds to the food log; play opens the guided move',
      (tester) async {
        final c = await pump(tester, const ReliefHubScreen());
        await tester.runAsync(() => c.read(bundledFoodsProvider.future));
        await tester.pump();
        expect(find.text('Warm ginger or jeera water'), findsOneWidget);
        await tester.runAsync(() async {
          await tester.tap(find.bySemanticsLabel('Log Banana'));
          await Future<void>.delayed(const Duration(milliseconds: 40));
        });
        await tester.pump();
        expect(c.read(foodLogProvider).single.foodId, 'banana_medium');
        expect(find.textContaining('Logged Banana'), findsOneWidget);
        ScaffoldMessenger.of(tester.element(find.byType(ReliefHubScreen)))
            .clearSnackBars();
        await tester.tap(find.text('Exercises'));
        await tester.pumpAndSettle();
        expect(find.byType(PoseFigure), findsWidgets);
        await tester.tap(find.byTooltip("Play Child's pose (Balasana)"));
        // The player keeps time while it plays: bounded pumps, not settle.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(ExerciseVideoPage), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byTooltip('Close'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Tips'));
        await tester.pumpAndSettle();
        expect(find.text('Warm compress'), findsOneWidget);
        expect(find.text('When to see a doctor'), findsOneWidget);
      },
    );

    testWidgets(
      'guided move: breathing, countdown, pause, scrub, restart, next',
      (tester) async {
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showExerciseVideo(context, relief.exercises, 0),
              child: const Text('go'),
            ),
          ),
        );
        await tester.tap(find.text('go'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text("Child's pose (Balasana)"), findsOneWidget);
        expect(find.textContaining(RegExp(r'^Inhale \d+s$')), findsOneWidget);
        // After the 4 s inhale: exhale, and the clock has moved.
        for (var i = 0; i < 9; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(find.textContaining(RegExp(r'^Exhale \d+s$')), findsOneWidget);
        expect(find.text('0:56'), findsOneWidget);
        // Pause holds the clock.
        await tester.tap(find.byTooltip('Pause'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('Paused'), findsOneWidget);
        expect(find.text('0:56'), findsOneWidget);
        // Scrub to the end: done.
        await tester.drag(find.byType(Slider), const Offset(1000, 0));
        await tester.pump();
        expect(find.text('0:00'), findsOneWidget);
        await tester.tap(find.byTooltip('Restart'));
        await tester.pump();
        expect(find.text('1:00'), findsOneWidget);
        await tester.tap(find.byTooltip('Next exercise'));
        await tester.pump();
        expect(find.text('Cat-cow mobility'), findsOneWidget);
        expect(find.text('2 of 7'), findsOneWidget);
        await tester.tap(find.byTooltip('Previous exercise'));
        await tester.pump();
        expect(find.text('1 of 7'), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pump(const Duration(seconds: 1));
      },
    );

    testWidgets(
      'Today: a gentle offer for women, the status card once set up',
      (tester) async {
        final c = await pump(
          tester,
          const Scaffold(body: TodayCycleCard()),
          h: 600,
        );
        expect(find.text('Track your cycle?'), findsOneWidget);
        await tester.runAsync(() => setUpCycle(c, daysAgo: 3));
        await tester.pumpAndSettle();
        expect(find.text('Cycle day 4, menstrual'), findsOneWidget);
        expect(find.text('Period day 4'), findsOneWidget);
      },
    );

    testWidgets('Today: Not now hides the offer, and men are not offered it', (
      tester,
    ) async {
      final c = await pump(
        tester,
        const Scaffold(body: TodayCycleCard()),
        h: 600,
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('Not now'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
      expect(find.text('Track your cycle?'), findsNothing);
      expect(c.read(cycleProvider).settings.promptDismissed, isTrue);
      // Not offered to men (they can still turn it on in Profile).
      await tester.runAsync(() async {
        final n = c.read(cycleProvider.notifier);
        await n.updateSettings(
          c.read(cycleProvider).settings.copyWith(promptDismissed: false),
        );
        final p = c.read(userProfileProvider);
        await c
            .read(userProfileProvider.notifier)
            .updateProfile(p.copyWith(sex: BiologicalSex.male));
      });
      await tester.pump();
      expect(find.text('Track your cycle?'), findsNothing);
    });

    testWidgets('Profile: turn on, reminders and discreet switches', (
      tester,
    ) async {
      final c = await pump(
        tester,
        const Scaffold(body: SingleChildScrollView(child: CycleSettingsCard())),
        h: 900,
      );
      expect(find.text('Reminder 3 days before'), findsNothing);
      await tester.runAsync(() => setUpCycle(c, daysAgo: 5));
      await tester.pumpAndSettle();
      expect(find.text('Open cycle tracker'), findsOneWidget);
      expect(
        find.text('Lock screen shows only "Fit One check-in"'),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('Discreet notifications'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
      expect(c.read(cycleProvider).settings.discreet, isFalse);
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(SwitchListTile, 'Cycle tracking'));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
      expect(c.read(cycleProvider).settings.enabled, isFalse);
      expect(
        c.read(cycleProvider).hasData,
        isTrue,
        reason: 'hiding keeps the data',
      );
    });
  });
}
