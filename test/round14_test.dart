import 'dart:async';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/activity_provider.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/services/notification_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/day_summary.dart';
import 'package:fit_one/core/widgets/macro_intake.dart';
import 'package:fit_one/core/widgets/progress_ring.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:fit_one/features/profile/profile_screen.dart';
import 'package:fit_one/features/today/daily_summary.dart';
import 'package:fit_one/features/today/today_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

WorkoutSession _session(DateTime day) => WorkoutSession(
  id: 's_${day.microsecondsSinceEpoch}',
  routineId: 'r',
  routineName: 'Push day',
  startedAt: day,
  finishedAt: day.add(const Duration(minutes: 40)),
  elapsedSeconds: 40 * 60,
  estimatedCalories: 310,
  setLogs: [
    for (var i = 0; i < 3; i++)
      WorkoutSetLog(
        exerciseId: 'x',
        setIndex: i,
        reps: 10,
        weightKg: 20,
        completed: true,
      ),
  ],
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  group('alerts', () {
    // Round 35: reminders play Fit One's chime on new (v4) channels.
    test('reminders use the chime channels', () {
      expect(NotificationService.waterChannelId, endsWith('_v4'));
      expect(NotificationService.idleChannelId, endsWith('_v4'));
      expect(
        NotificationService.waterChannelId,
        isNot(NotificationService.idleChannelId),
      );
      // The old per-reminder sounds stay gone; one chime is used.
      expect(
        File('android/app/src/main/res/raw/water_drop.wav').existsSync(),
        isFalse,
      );
      expect(
        File('android/app/src/main/res/raw/fitone_chime.wav').existsSync(),
        isTrue,
      );
    });

    test(
      'scheduling is a safe no-op where there are no notifications',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        await NotificationService.instance.showIdleAlert(45);
        await NotificationService.instance.syncWaterReminders(
          intervalMinutes: 60,
          consumedMl: 0,
          goalMl: 2500,
          wakingStartHour: 8,
          wakingEndHour: 21,
          enabled: true,
        );
      },
    );
  });

  test(
    'walking does not rebuild the app on every accelerometer sample',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final accel = StreamController<AccelerometerEvent>.broadcast();
      addTearDown(accel.close);
      var updates = 0;
      container.listen(activityProvider, (_, _) => updates++);
      container
          .read(activityProvider.notifier)
          .startMonitoring(accelStreamOverride: accel.stream);

      // 200 strong samples within a moment.
      for (var i = 0; i < 200; i++) {
        accel.add(AccelerometerEvent(0, 0, 25, DateTime.now()));
      }
      await Future<void>.delayed(Duration.zero);
      expect(updates, lessThanOrEqualTo(1));
    },
  );

  group('DaySummary', () {
    final profile = UserProfile.initial().copyWith(weightKg: 70, heightCm: 170);
    FoodLogEntry food(DateTime at, double kcal) => FoodLogEntry(
      id: 'f${at.microsecondsSinceEpoch}',
      foodId: 'x',
      foodName: 'x',
      servingLabel: '1',
      mealSlot: MealSlot.lunch,
      servings: 1,
      calories: kcal,
      proteinG: 10,
      carbsG: 20,
      fatG: 5,
      loggedAt: at,
    );

    test(
      'only counts the chosen day and keeps the last weigh-in before it',
      () {
        final day = DateTime(2026, 5, 4, 20);
        final s = DaySummary.compute(
          day: day,
          steps: 5000,
          activeMinutes: 40,
          foods: [
            food(DateTime(2026, 5, 4, 8), 300),
            food(DateTime(2026, 5, 4, 13), 500),
            food(DateTime(2026, 5, 3, 13), 900),
          ],
          water: [
            WaterLogEntry(
              id: 'a',
              amountMl: 250,
              loggedAt: DateTime(2026, 5, 4, 9),
            ),
            WaterLogEntry(
              id: 'b',
              amountMl: 500,
              loggedAt: DateTime(2026, 5, 5, 9),
            ),
          ],
          sessions: [
            _session(DateTime(2026, 5, 4, 7)),
            _session(DateTime(2026, 5, 3, 7)),
          ],
          weights: [
            WeightEntry(
              dateKey: '2026-05-01',
              weightKg: 75,
              recordedAt: DateTime(2026, 5, 1),
            ),
            WeightEntry(
              dateKey: '2026-05-04',
              weightKg: 74,
              recordedAt: DateTime(2026, 5, 4),
            ),
            WeightEntry(
              dateKey: '2026-05-09',
              weightKg: 70,
              recordedAt: DateTime(2026, 5, 9),
            ),
          ],
          profile: profile,
        );
        expect(s.caloriesEaten, 800);
        expect(s.meals, 2);
        expect(s.proteinG, 20);
        expect(s.waterMl, 250);
        expect(s.sessions.length, 1);
        expect(s.burned.workoutKcal, 310);
        expect(s.burned.stepsKcal, 200); // 5000 steps * 0.04 * 70/70
        expect(s.weightKg, 74);
        expect(s.hasAnything, isTrue);
      },
    );

    test('an empty day has nothing', () {
      final s = DaySummary.compute(
        day: DateTime(2026, 5, 4),
        steps: 0,
        activeMinutes: 0,
        foods: const [],
        water: const [],
        sessions: const [],
        weights: const [],
        profile: profile,
      );
      expect(s.hasAnything, isFalse);
      expect(s.weightKg, isNull);
    });

    test(
      'lastDays is today plus six days, newest first, across a month end',
      () {
        final days = DaySummary.lastDays(DateTime(2026, 3, 2, 15));
        expect(days.length, 7);
        expect(days.first, DateTime(2026, 3, 2));
        expect(days.last, DateTime(2026, 2, 24));
      },
    );
  });

  group('screens', () {
    setUp(() async {
      await FitStorage.saveProfile(
        UserProfile.initial().copyWith(
          name: 'Noufal',
          weightKg: 74,
          heightCm: 172,
          onboardingComplete: true,
        ),
      );
    });

    Future<ProviderContainer> pump(
      WidgetTester tester,
      Widget home, {
      Size size = const Size(390, 900),
      double textScale = 1.0,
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
            textScaler: TextScaler.linear(textScale),
          ),
          child: ProviderScope(
            child: MaterialApp(theme: AppTheme.dark(), home: home),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pump(const Duration(milliseconds: 100));
      return ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
    }

    testWidgets('Today has one Daily summary section under the rings', (
      tester,
    ) async {
      await pump(tester, const Scaffold(body: TodayScreen(isWide: false)));
      // No tab switch at the top any more.
      expect(find.byType(SegmentedButton<bool>), findsNothing);
      final card = find.byType(DailySummaryCard);
      expect(card, findsOneWidget);
      final rings = tester.getBottomLeft(find.byType(StatRing).first).dy;
      expect(tester.getTopLeft(card).dy, greaterThan(rings));
      expect(find.text('Daily summary'), findsOneWidget);
    });

    testWidgets('Daily summary opens with today and the last 6 days to pick', (
      tester,
    ) async {
      final c = await pump(
        tester,
        const Scaffold(body: TodayScreen(isWide: false)),
      );
      await c
          .read(workoutSessionsProvider.notifier)
          .saveSession(_session(DateTime.now()));
      await tester.pump(const Duration(milliseconds: 100));

      await tester.tap(find.text('Daily summary'));
      await tester.pumpAndSettle();
      expect(find.byType(DailySummaryScreen), findsOneWidget);

      // Seven days: Today plus six weekday names.
      expect(find.text('Today'), findsOneWidget);
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1);
      expect(find.text(DateFormat.E().format(yesterday)), findsOneWidget);

      for (final t in [
        'Activity',
        'Calories',
        'Protein, carbs and fat',
        'Water',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      for (final t in ['Steps', 'Active burn', 'Protein', 'Carbs', 'Fat']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      // Eaten and Burned show in the calorie balance and the Calories card.
      expect(find.text('Calorie balance'), findsOneWidget);
      expect(find.text('Eaten'), findsWidgets);
      expect(find.text('Burned'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Push day'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.textContaining('3 sets'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('picking an earlier day shows what was logged that day', (
      tester,
    ) async {
      final now = DateTime.now();
      final twoDaysAgo = DateTime(now.year, now.month, now.day - 2, 13);
      // Saved earlier, as the app would have: a meal, water and steps.
      await FitStorage.addFoodLog(
        FoodLogEntry(
          id: 'old1',
          foodId: 'x',
          foodName: 'Puttu',
          servingLabel: '1',
          mealSlot: MealSlot.lunch,
          servings: 1,
          calories: 333,
          proteinG: 9,
          carbsG: 60,
          fatG: 5,
          loggedAt: twoDaysAgo,
        ),
      );
      await FitStorage.addWaterLog(
        WaterLogEntry(id: 'w1', amountMl: 750, loggedAt: twoDaysAgo),
      );
      await FitStorage.saveStepSnapshot(
        StepSnapshot(
          dateKey: FitStorage.dateKey(twoDaysAgo),
          steps: 8123,
          activeMinutes: 61,
          updatedAt: twoDaysAgo,
        ),
      );
      await pump(tester, const Scaffold(body: DailySummaryScreen()));

      // Today has none of it (exact text: today's base burn so far can
      // read like "1,333 kcal").
      expect(find.text('333 kcal'), findsNothing);

      await tester.tap(find.text(DateFormat.E().format(twoDaysAgo)));
      await tester.pumpAndSettle();
      expect(find.text('333 kcal'), findsWidgets);
      // The calorie balance comes first; the day's details below it.
      await tester.scrollUntilVisible(
        find.textContaining('8,123'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('8,123'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('750 ml'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('750 ml'), findsOneWidget);
      expect(find.text('Nothing was logged on this day.'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Day'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );

      // A day with nothing says so.
      final empty = DateTime(now.year, now.month, now.day - 5);
      await tester.tap(find.text(DateFormat.E().format(empty)));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No food was logged on this day, so there is no balance to show.',
        ),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Nothing was logged on this day.'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Nothing was logged on this day.'), findsOneWidget);
    });

    testWidgets('Daily summary fits a small phone with large text', (
      tester,
    ) async {
      await pump(
        tester,
        const Scaffold(body: DailySummaryScreen()),
        size: const Size(320, 700),
        textScale: 1.6,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Nutrition: no box, meal-aware Add food, protein card last', (
      tester,
    ) async {
      await pump(tester, const Scaffold(body: NutritionScreen()));
      final meal = MealSlot.forHour(DateTime.now().hour).label.toLowerCase();

      // "Add food" with the meal for this time of day under it.
      expect(find.text('Add food'), findsOneWidget);
      expect(find.text('Log $meal'), findsWidgets);
      // The calories and macro section is not in a card.
      expect(
        find.ancestor(of: find.text('Add food'), matching: find.byType(Card)),
        findsNothing,
      );
      expect(find.textContaining('kcal left'), findsOneWidget);

      // The old protein goal block is gone from the top...
      expect(find.textContaining('Protein goal:'), findsNothing);
      expect(find.text('Why this number'), findsNothing);
      expect(find.text('Close the gap:'), findsNothing);

      // ...and the "protein to go" card is the last thing in the list.
      final list = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.textContaining('protein to go'),
        300,
        scrollable: list,
      );
      expect(find.textContaining('protein to go'), findsOneWidget);
      expect(find.textContaining('Why '), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Nutrition rings are as big as the Today rings', (
      tester,
    ) async {
      await pump(tester, const Scaffold(body: TodayScreen(isWide: false)));
      final todayRing = tester.getSize(
        find
            .descendant(
              of: find.byType(StatRing),
              matching: find.byType(ProgressRing),
            )
            .first,
      );
      await pump(tester, const Scaffold(body: NutritionScreen()));
      final rings = find.descendant(
        of: find.byType(MacroRingsRow),
        matching: find.byType(ProgressRing),
      );
      expect(rings, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        expect(tester.getSize(rings.at(i)), todayRing);
      }
      expect(find.text('Protein'), findsOneWidget);
      expect(find.textContaining(' left'), findsWidgets);
    });

    testWidgets('Nutrition: log header under the rings, meals fold away', (
      tester,
    ) async {
      final c = await pump(
        tester,
        const Scaffold(body: NutritionScreen()),
        size: const Size(390, 1500),
      );
      const egg = FoodItem(
        id: 'egg1',
        name: 'Egg whites, cooked',
        category: 'Eggs',
        servingLabel: '1',
        servingGrams: 100,
        calories: 86,
        proteinG: 18,
        carbsG: 1,
        fatG: 0,
        note: '',
        proteinQuality: ProteinQuality.complete,
      );
      await tester.runAsync(
        () => c
            .read(foodLogProvider.notifier)
            .logFood(food: egg, mealSlot: MealSlot.lunch),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // Folded: one clean line with the count, not the food.
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('1 item'), findsOneWidget);
      expect(find.textContaining('Egg whites'), findsNothing);
      expect(find.byIcon(LucideIcons.chevronDown), findsOneWidget);

      // Open it.
      await tester.tap(find.text('Lunch'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Egg whites'), findsOneWidget);
      expect(find.byIcon(LucideIcons.chevronUp), findsOneWidget);

      // Fold it again.
      await tester.tap(find.text('Lunch'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Egg whites'), findsNothing);

      // Order (round 37): rings, "Log what you eat today", meals, then
      // protein to go second from the end, then "Complete protein".
      double top(Finder f) => tester.getTopLeft(f.first).dy;
      final rings = top(find.byType(MacroRingsRow));
      final logHere = top(find.text('Log what you eat today'));
      final breakfast = top(find.text('Breakfast'));
      final snacks = top(find.text('Snacks'));
      final toGo = top(find.textContaining('protein to go'));
      final complete = top(find.textContaining('Complete protein today'));
      expect(rings, lessThan(logHere));
      expect(logHere, lessThan(breakfast));
      expect(snacks, lessThan(toGo));
      expect(toGo, lessThan(complete));
    });

    testWidgets('Nutrition fits 320 dp with large text', (tester) async {
      await pump(
        tester,
        const Scaffold(body: NutritionScreen()),
        size: const Size(320, 700),
        textScale: 1.6,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Profile Guide tab explains the app and the settings', (
      tester,
    ) async {
      await pump(tester, const ProfileScreen());
      await tester.tap(find.text('Guide'));
      await tester.pumpAndSettle();
      expect(find.text('Using Fit One'), findsOneWidget);
      expect(find.text('What each setting does'), findsOneWidget);

      await tester.tap(find.text('Today: your day at a glance'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Daily summary'), findsWidgets);

      await tester.scrollUntilVisible(
        find.text('Learn & guides'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Learn & guides'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Settings no longer has Learn & guides or a second edit row', (
      tester,
    ) async {
      await pump(tester, const ProfileScreen());
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Edit your details'), findsNothing);
      expect(find.text('Learn & guides'), findsNothing);
      expect(find.text('Display and units'), findsOneWidget);
    });
  });
}
