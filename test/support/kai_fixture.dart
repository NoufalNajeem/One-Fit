import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/coach_engine.dart';

/// A realistic week for Kai's question tests: Thursday 24 Dec 2026, 1 PM.
/// Meals today and earlier in the week, three workouts with sets and
/// weights, heart-rate readings, sleep and weigh-ins.
class KaiFixture {
  KaiFixture() {
    foods = (jsonDecode(
      File('assets/data/foods.json').readAsStringSync(),
    ) as List).cast<Map>().map(FoodItem.fromMap).toList();
    exercises = (jsonDecode(
      File('assets/data/exercises.json').readAsStringSync(),
    ) as List).whereType<Map>().map(Exercise.fromMap).toList();
  }

  late final List<FoodItem> foods;
  late final List<Exercise> exercises;
  final now = DateTime(2026, 12, 24, 13);

  FoodItem food(String id) => foods.firstWhere((f) => f.id == id);
  String ex(String name) => exercises.firstWhere((e) => e.name == name).id;

  FoodLogEntry log(String foodId, MealSlot meal, double servings, DateTime at) {
    final f = food(foodId);
    return FoodLogEntry(
      id: '${foodId}_${at.millisecondsSinceEpoch}',
      foodId: f.id,
      foodName: f.name,
      servingLabel: f.servingLabel,
      mealSlot: meal,
      servings: servings,
      calories: f.calories * servings,
      proteinG: f.proteinG * servings,
      carbsG: f.carbsG * servings,
      fatG: f.fatG * servings,
      loggedAt: at,
    );
  }

  WorkoutSession session(
    String id,
    String label,
    DateTime at,
    int minutes,
    List<(String, int, double, int)> sets,
  ) => WorkoutSession(
    id: id,
    routineId: 'week_day_${at.weekday}',
    routineName: label,
    dayLabel: label,
    startedAt: at,
    finishedAt: at.add(Duration(minutes: minutes)),
    setLogs: [
      for (final (name, count, kg, reps) in sets)
        for (var i = 0; i < count; i++)
          WorkoutSetLog(
            exerciseId: ex(name),
            setIndex: i,
            reps: reps,
            weightKg: kg,
            completed: true,
          ),
    ],
    elapsedSeconds: minutes * 60,
    estimatedCalories: minutes * 6,
  );

  CoachData data() {
    final today = [
      log(
        'egg_whole_boiled',
        MealSlot.breakfast,
        1.5,
        DateTime(2026, 12, 24, 8, 40),
      ),
      log(
        'kerala_nendran_banana',
        MealSlot.breakfast,
        1,
        DateTime(2026, 12, 24, 8, 42),
      ),
      log(
        'kerala_white_rice',
        MealSlot.lunch,
        1,
        DateTime(2026, 12, 24, 12, 30),
      ),
      log(
        'kerala_meen_curry',
        MealSlot.lunch,
        1,
        DateTime(2026, 12, 24, 12, 31),
      ),
    ];
    final yesterday = [
      log(
        'egg_whites_cooked',
        MealSlot.breakfast,
        1,
        DateTime(2026, 12, 23, 9),
      ),
      log(
        'kerala_vegetable_biryani',
        MealSlot.lunch,
        1,
        DateTime(2026, 12, 23, 14),
      ),
      log(
        'egg_whole_boiled',
        MealSlot.dinner,
        1,
        DateTime(2026, 12, 23, 20, 15),
      ),
    ];
    final twoDays = [
      log(
        'kerala_malabar_parotta',
        MealSlot.dinner,
        2,
        DateTime(2026, 12, 22, 21),
      ),
    ];
    double sum(double Function(FoodLogEntry) f) =>
        today.fold(0, (a, l) => a + f(l));
    final sessions = [
      session('s1', 'Push', DateTime(2026, 12, 18, 18), 55, [
        ('Barbell Bench Press - Medium Grip', 4, 60, 8),
        ('Incline Dumbbell Press', 3, 20, 10),
        ('Triceps Pushdown', 3, 25, 12),
      ]),
      session('s2', 'Legs', DateTime(2026, 12, 21, 7, 30), 62, [
        ('Barbell Squat', 4, 70, 6),
        ('Romanian Deadlift', 3, 60, 8),
        ('Standing Calf Raises', 3, 40, 15),
      ]),
      session('s3', 'Pull', DateTime(2026, 12, 23, 18, 10), 48, [
        ('Wide-Grip Lat Pulldown', 4, 50, 10),
        ('Bent Over Barbell Row', 3, 50, 8),
        ('Barbell Curl', 3, 25, 10),
      ]),
    ];
    final hr = <(DateTime, int)>[
      (DateTime(2026, 12, 24, 3, 10), 56),
      (DateTime(2026, 12, 24, 7, 0), 64),
      (DateTime(2026, 12, 24, 9, 30), 82),
      (DateTime(2026, 12, 24, 11, 15), 121),
      (DateTime(2026, 12, 24, 12, 50), 74),
    ];
    return CoachData(
      name: 'Noufal',
      now: now,
      goal: GoalType.lose,
      kcalTarget: 2116,
      proteinTarget: 152,
      carbsTarget: 245,
      fatTarget: 59,
      kcalEaten: sum((l) => l.calories),
      proteinEaten: sum((l) => l.proteinG),
      carbsEaten: sum((l) => l.carbsG),
      fatEaten: sum((l) => l.fatG),
      foodLogs: today,
      waterMl: 1350,
      waterGoalMl: 2800,
      steps: 5238,
      stepGoal: 10000,
      stepSource: 'phone',
      activeMinutes: 52,
      burnedKcal: 223,
      latestHeartRate: 74,
      latestHeartRateAt: DateTime(2026, 12, 24, 12, 50),
      maxHeartRate: 121,
      minHeartRate: 56,
      restingHeartRate: 60,
      sleepMinutes: 412,
      workoutsToday: 0,
      workoutsThisWeek: 3,
      weightKg: 74.5,
      goalWeightKg: 69.5,
      foods: foods,
      exercises: exercises,
      sessions: sessions,
      todayPlanName: 'Legs',
      todayPlanCount: 5,
      heightCm: 170,
      ageYears: 25,
      bmr: 1700,
      tdee: 2400,
      paceKgPerWeek: -0.5,
      yesterdayKcal: 980,
      yesterdayProtein: 52,
      yesterdaySteps: 8100,
      yesterdayWaterMl: 2300,
      recentLogs: {
        '2026-12-24': today,
        '2026-12-23': yesterday,
        '2026-12-22': twoDays,
        '2026-12-21': const [],
        '2026-12-20': const [],
        '2026-12-19': const [],
        '2026-12-18': const [],
      },
      weights: [
        WeightEntry(
          dateKey: '2026-11-26',
          weightKg: 76.4,
          recordedAt: DateTime(2026, 11, 26, 7),
        ),
        WeightEntry(
          dateKey: '2026-12-10',
          weightKg: 75.3,
          recordedAt: DateTime(2026, 12, 10, 7),
        ),
        WeightEntry(
          dateKey: '2026-12-24',
          weightKg: 74.5,
          recordedAt: DateTime(2026, 12, 24, 7),
        ),
      ],
      heartRateSeries: hr,
    );
  }
}
