import 'dart:async';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/activity_provider.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.deleteAllData();
  });

  test(
    'Fresh storage has zero fake user metrics and template routines only',
    () {
      expect(FitStorage.loadAllStepSnapshots(), isEmpty);
      expect(FitStorage.loadWeightEntries(), isEmpty);
      expect(FitStorage.loadAllFoodLogs(), isEmpty);
      expect(FitStorage.loadAllWaterLogs(), isEmpty);

      final routines = FitStorage.loadRoutines();
      expect(routines, isNotEmpty);
      expect(routines.every((r) => r.isTemplate), isTrue);
    },
  );

  test(
    'UserProfile derives age from birthYear and migrates legacy age map',
    () {
      final legacy = UserProfile.fromMap({
        'name': 'Sam',
        'age': 31,
        'gender': 'female',
      }, currentYear: 2026);
      expect(legacy.birthYear, 1995);
      expect(legacy.ageAtYear(2026), 31);
      expect(legacy.ageAtYear(2027), 32);
      expect(legacy.sex, BiologicalSex.female);
    },
  );

  test(
    'Day rollover resets today water, food logs, and step snapshots',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const yesterday = '2026-12-18';
      const today = '2026-12-19';
      container
          .read(currentDateKeyProvider.notifier)
          .setDateKeyForTest(yesterday);

      final yesterdayDt = DateTime(2026, 12, 18, 14, 0);
      await container
          .read(waterLogProvider.notifier)
          .addWater(500, timestamp: yesterdayDt);
      await container
          .read(foodLogProvider.notifier)
          .logFood(
            food: const FoodItem(
              id: 'oats',
              name: 'Rolled oats',
              category: 'Grains',
              servingLabel: '40 g',
              servingGrams: 40,
              calories: 150,
              proteinG: 5,
              carbsG: 27,
              fatG: 3,
              note: 'Whole grain oats',
            ),
            mealSlot: MealSlot.breakfast,
            timestamp: yesterdayDt,
          );
      await container
          .read(stepHistoryProvider.notifier)
          .upsertSnapshot(
            StepSnapshot(
              dateKey: yesterday,
              steps: 8500,
              activeMinutes: 42,
              updatedAt: yesterdayDt,
            ),
          );

      expect(container.read(todayWaterMlProvider), 500);
      expect(container.read(todayNutritionTotalsProvider).calories, 150);
      expect(container.read(todayStepSnapshotProvider).steps, 8500);

      // Roll over past midnight to today
      container.read(currentDateKeyProvider.notifier).setDateKeyForTest(today);

      expect(container.read(todayWaterMlProvider), 0);
      expect(container.read(todayNutritionTotalsProvider).calories, 0);
      expect(container.read(todayStepSnapshotProvider).steps, 0);
    },
  );

  test('Persisted celebration marker survives storage reloads', () async {
    expect(FitStorage.loadCelebratedDate('steps'), isNull);
    await FitStorage.markCelebrated('steps', '2026-12-19');
    expect(FitStorage.loadCelebratedDate('steps'), '2026-12-19');
  });

  test(
    'WorkoutRoutine formats relative schedule dynamically without stale text',
    () {
      final routine = WorkoutRoutine(
        id: 'r1',
        name: 'Push',
        exerciseIds: const ['pushups'],
        weekdays: const [DateTime.saturday],
        preferredHour: 18,
        preferredMinute: 0,
        createdAt: DateTime(2026, 12, 19),
      );
      // 2026-12-19 is a Saturday
      expect(
        routine.formatNextSchedule(DateTime(2026, 12, 19, 10, 0)),
        startsWith('Today,'),
      );
      // 2026-12-18 is a Friday -> Tomorrow
      expect(
        routine.formatNextSchedule(DateTime(2026, 12, 18, 10, 0)),
        startsWith('Tomorrow,'),
      );
    },
  );

  test('ActivityNotifier keeps sensor stream alive and flushes steps across midnight rollover', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    const yesterday = '2026-12-18';
    const today = '2026-12-19';
    container
        .read(currentDateKeyProvider.notifier)
        .setDateKeyForTest(yesterday);

    final controller = StreamController<int>.broadcast();
    addTearDown(controller.close);

    final notifier = container.read(activityProvider.notifier);
    notifier.startMonitoring(stepStreamOverride: controller.stream);
    expect(notifier.isMonitoringActive, isTrue);
    expect(controller.hasListener, isTrue);

    // Emit raw cumulative steps on day 1 (baseline 1000, +350 steps -> 350 steps).
    controller.add(1000);
    controller.add(1350);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(activityProvider).todaySteps, 350);

    // Simulate midnight rollover: yesterday's in-memory steps must flush and
    // sensor stream must remain subscribed without calling startMonitoring again.
    container.read(currentDateKeyProvider.notifier).setDateKeyForTest(today);
    await Future<void>.delayed(Duration.zero);

    expect(notifier.isMonitoringActive, isTrue);
    expect(controller.hasListener, isTrue);
    expect(FitStorage.loadStepSnapshot(yesterday)?.steps, 350);
    expect(container.read(activityProvider).dateKey, today);
    expect(container.read(activityProvider).todaySteps, 0);

    // New pedometer tick after midnight counts only today's delta (+120).
    controller.add(1470);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(activityProvider).todaySteps, 120);
  });

  test('Combo logging and oil-level adjustment create all component entries accurately', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    const puttu = FoodItem(
      id: 'kerala_rice_puttu',
      name: 'Rice Puttu',
      category: 'Kerala',
      servingLabel: '1 cylinder piece (150 g)',
      servingGrams: 150,
      calories: 237,
      proteinG: 4.2,
      carbsG: 46,
      fatG: 4,
      note: 'IFCT home recipe',
      approximate: true,
      cuisine: 'kerala',
    );
    const kadala = FoodItem(
      id: 'kerala_kadala_curry',
      name: 'Kadala Curry (Black Chickpea)',
      category: 'Kerala',
      servingLabel: '1 cup (180 g)',
      servingGrams: 180,
      calories: 216,
      proteinG: 9.8,
      carbsG: 28,
      fatG: 7.2,
      note: 'IFCT home recipe',
      approximate: true,
      supportsOilLevel: true,
      cuisine: 'kerala',
    );

    final notifier = container.read(foodLogProvider.notifier);
    final entries = [
      for (final f in const [puttu, kadala])
        await notifier.logFood(
          food: f,
          mealSlot: MealSlot.breakfast,
          oilLevel: OilLevel.rich,
        ),
    ];

    expect(entries.length, 2);
    expect(container.read(foodLogProvider).length, 2);
    // Kadala Curry gets +40 kcal for Rich (2 tsp) oil; Puttu does not support oil level.
    final totals = container.read(todayNutritionTotalsProvider);
    expect(totals.calories, closeTo(237 + 216 + 40, 0.1));
    expect(totals.fatG, closeTo(4.0 + 7.2 + 4.5, 0.1));
  });
}
