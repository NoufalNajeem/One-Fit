import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/energy_balance.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/features/today/daily_summary.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Round 44: calorie balance (maintenance, burned, eaten, deficit or
/// surplus) by day, week and month.
void main() {
  final profile = UserProfile.initial().copyWith(
    name: 'Noufal',
    sex: BiologicalSex.male,
    birthYear: 2000,
    weightKg: 74.5,
    heightCm: 170,
    goalType: GoalType.fatLoss,
    goalPace: GoalPace.moderate,
    activityLevel: ActivityLevel.moderate,
    onboardingComplete: true,
  );

  FoodLogEntry food(DateTime at, double kcal) => FoodLogEntry(
    id: 'f${at.millisecondsSinceEpoch}$kcal',
    foodId: 'x',
    foodName: 'Meal',
    servingLabel: '1',
    mealSlot: MealSlot.lunch,
    servings: 1,
    calories: kcal,
    proteinG: 20,
    carbsG: 50,
    fatG: 10,
    loggedAt: at,
  );

  WorkoutSession workout(DateTime at, int kcal) => WorkoutSession(
    id: 'w${at.millisecondsSinceEpoch}',
    routineId: 'r',
    routineName: 'Push',
    startedAt: at,
    finishedAt: at.add(const Duration(hours: 1)),
    setLogs: [
      WorkoutSetLog(exerciseId: 'e', setIndex: 0, reps: 10, completed: true),
    ],
    estimatedCalories: kcal,
  );

  double bmr(double w) => HealthCalculators.calculateBmr(
    weightKg: w,
    heightCm: 170,
    age: profile.ageOn(DateTime(2026, 12, 20)),
    sex: BiologicalSex.male,
  );

  group('one day', () {
    final day = DateTime(2026, 12, 20);

    test('base, walking, workouts, eaten and the balance', () {
      final d = EnergyBalance.day(
        day: day,
        profile: profile,
        steps: 8000,
        foods: [food(day.add(const Duration(hours: 13)), 1800)],
        sessions: [workout(day.add(const Duration(hours: 18)), 250)],
      );
      expect(d.baseKcal, closeTo(bmr(74.5) * 1.2, 0.01));
      expect(d.restingKcal, closeTo(bmr(74.5), 0.01));
      expect(d.walkingKcal, (8000 * 0.04 * 74.5 / 70).round());
      expect(d.workoutKcal, 250);
      expect(d.eatenKcal, 1800);
      expect(d.foodLogged, isTrue);
      expect(d.burnedKcal, d.baseKcal + d.walkingKcal + 250);
      expect(d.balanceKcal, closeTo(1800 - d.burnedKcal, 0.01));
      expect(d.balanceKcal, lessThan(0));
      // The parts of the deficit add up to it.
      expect(
        d.deficitFromFood + d.walkingKcal + d.workoutKcal,
        closeTo(-d.balanceKcal, 0.01),
      );
      expect(EnergyBalance.word(d.balanceKcal), 'Deficit');
    });

    test('another day\'s food and workouts do not count', () {
      final d = EnergyBalance.day(
        day: day,
        profile: profile,
        steps: 0,
        foods: [food(day.subtract(const Duration(hours: 2)), 900)],
        sessions: [workout(day.add(const Duration(days: 1)), 300)],
      );
      expect(d.foodLogged, isFalse);
      expect(d.eatenKcal, 0);
      expect(d.workoutKcal, 0);
    });

    test('that day\'s weigh-in sets the resting burn', () {
      final d = EnergyBalance.day(
        day: day,
        profile: profile,
        steps: 0,
        foods: const [],
        sessions: const [],
        weights: [
          WeightEntry(dateKey: '2026-12-10', weightKg: 78, recordedAt: day),
          WeightEntry(dateKey: '2026-12-25', weightKg: 70, recordedAt: day),
        ],
      );
      expect(d.restingKcal, closeTo(bmr(78), 0.01));
    });

    test('today counts the base burn only up to now', () {
      final now = DateTime(2026, 12, 20, 12);
      final d = EnergyBalance.day(
        day: day,
        profile: profile,
        steps: 4000,
        foods: [food(DateTime(2026, 12, 20, 9), 500)],
        sessions: const [],
        now: now,
      );
      expect(d.partial, isTrue);
      expect(d.dayFraction, closeTo(0.5, 0.001));
      expect(d.baseKcal, closeTo(bmr(74.5) * 1.2 * 0.5, 0.5));
      expect(
        d.endOfDayBalanceKcal,
        closeTo(500 - (bmr(74.5) * 1.2 + d.walkingKcal), 0.5),
      );
      expect(EnergyBalance.dayFractionAt(day, DateTime(2026, 12, 21, 1)), 1);
      expect(EnergyBalance.dayFractionAt(day, DateTime(2026, 12, 19, 23)), 0);
    });
  });

  group('weeks and months', () {
    test('Monday to Sunday; calendar months; never past today', () {
      final (ws, we) = EnergyBalance.weekOf(DateTime(2026, 12, 24)); // Thu
      expect(ws, DateTime(2026, 12, 21));
      expect(we, DateTime(2026, 12, 27));
      final (ms, me) = EnergyBalance.monthOf(DateTime(2027, 2, 10));
      expect(ms, DateTime(2027, 2, 1));
      expect(me, DateTime(2027, 2, 28));
      final days = EnergyBalance.daysBetween(ws, we, DateTime(2026, 12, 24, 9));
      expect(days.length, 4);
      expect(days.last, DateTime(2026, 12, 24));
    });

    test('days without food are left out of totals and the average', () {
      final start = DateTime(2026, 12, 14);
      final days = [
        for (var i = 0; i < 7; i++)
          EnergyBalance.day(
            day: DateTime(2026, 12, 14 + i),
            profile: profile,
            steps: 6000,
            foods: i == 3
                ? const []
                : [food(DateTime(2026, 12, 14 + i, 13), 1700)],
            sessions: const [],
          ),
      ];
      final p = EnergyPeriod(
        start: start,
        end: DateTime(2026, 12, 20),
        days: days,
      );
      expect(p.trackedDays, 6);
      expect(p.eatenKcal, 1700 * 6);
      final oneDay = days.first.balanceKcal;
      expect(p.balanceKcal, closeTo(oneDay * 6, 0.1));
      expect(p.averageBalanceKcal, closeTo(oneDay, 0.1));
      expect(p.kgEquivalent, closeTo(p.balanceKcal / 7700, 1e-9));
      expect(
        p.deficitFromFood + p.walkingKcal + p.workoutKcal,
        closeTo(-p.balanceKcal, 0.1),
      );
    });

    test('the plan, on track, weigh-ins and the chart scale', () {
      expect(EnergyBalance.plannedDaily(profile), -500);
      expect(
        EnergyBalance.plannedDaily(
          profile.copyWith(
            goalType: GoalType.weightGain,
            goalPace: GoalPace.steady,
          ),
        ),
        750,
      );
      expect(
        EnergyBalance.plannedDaily(
          profile.copyWith(goalType: GoalType.maintain),
        ),
        0,
      );
      expect(EnergyBalance.onTrack(-300, -500), isTrue);
      expect(EnergyBalance.onTrack(200, -500), isFalse);
      expect(EnergyBalance.onTrack(100, 0), isTrue);
      expect(EnergyBalance.onTrack(400, 0), isFalse);
      expect(EnergyBalance.onTrack(300, 250), isTrue);
      final w = [
        WeightEntry(
          dateKey: '2026-12-01',
          weightKg: 76,
          recordedAt: DateTime(2026),
        ),
        WeightEntry(
          dateKey: '2026-12-15',
          weightKg: 75.2,
          recordedAt: DateTime(2026),
        ),
        WeightEntry(
          dateKey: '2026-12-29',
          weightKg: 74.6,
          recordedAt: DateTime(2026),
        ),
      ];
      expect(
        EnergyBalance.weightChange(
          DateTime(2026, 12, 1),
          DateTime(2026, 12, 31),
          w,
        ),
        closeTo(-1.4, 1e-9),
      );
      expect(
        EnergyBalance.weightChange(
          DateTime(2026, 12, 10),
          DateTime(2026, 12, 20),
          w,
        ),
        isNull,
      );
      expect(EnergyBalance.chartLimit([-80, 40]), 100);
      expect(EnergyBalance.chartLimit([-640, 120]), 750);
      expect(EnergyBalance.chartLimit([-1300]), 1500);
      expect(EnergyBalance.signed(-1234.4, (n) => '$n'), '-1234 kcal');
      expect(EnergyBalance.signed(80, (n) => '$n'), '+80 kcal');
    });
  });

  group('Daily summary screen', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      GoogleFonts.config.allowRuntimeFetching = false;
      await FitStorage.init(inMemoryForTests: true);
    });

    Future<void> seed() async {
      await FitStorage.resetForTests();
      await FitStorage.saveProfile(profile);
      final now = DateTime.now();
      for (var i = 1; i <= 5; i++) {
        final d = DateTime(now.year, now.month, now.day - i, 13);
        await FitStorage.addFoodLog(food(d, 1600));
        await FitStorage.saveStepSnapshot(
          StepSnapshot(
            dateKey: FitStorage.dateKey(d),
            steps: 7000,
            activeMinutes: 40,
            updatedAt: d,
          ),
        );
      }
    }

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 2400),
            disableAnimations: true,
          ),
          child: ProviderScope(
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const DailySummaryScreen(),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 80));
      }
    }

    testWidgets('day, week and month show the balance', (tester) async {
      await tester.runAsync(seed);
      await pump(tester);
      // Today: nothing eaten yet.
      expect(find.text('Calorie balance'), findsOneWidget);
      expect(find.textContaining('Log your food today'), findsOneWidget);
      // Yesterday: a deficit.
      await tester.tap(find.byType(InkWell).at(1));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Deficit'), findsWidgets);
      expect(find.text('Where the deficit comes from'), findsOneWidget);
      // Week and month add up the days with food.
      await tester.tap(find.text('Month'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('This month'), findsOneWidget);
      expect(find.text('Day by day'), findsOneWidget);
      expect(find.textContaining('days with food logged'), findsOneWidget);
      await tester.tap(find.text('Week'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('This week'), findsOneWidget);
      await tester.tap(find.byTooltip('Earlier week'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Last week'), findsOneWidget);
      expect(find.text('How this is worked out'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
