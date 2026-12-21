import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/utils/workout_analytics.dart';
import 'package:flutter_test/flutter_test.dart';

WorkoutRoutine _plan(int weekday, String label, {bool rest = false}) =>
    WorkoutRoutine(
      id: 'day_$weekday',
      name: label,
      dayLabel: label,
      isRestDay: rest,
      exerciseIds: const [],
      weekdays: [weekday],
      preferredHour: 18,
      preferredMinute: 0,
      createdAt: DateTime(2026),
    );

void main() {
  // Mon..Sun
  final plans = [
    _plan(1, 'Chest + Pull'),
    _plan(2, 'Push'),
    _plan(3, 'Legs + Abs'),
    _plan(4, 'Rest day', rest: true),
    _plan(5, 'Pull'),
    _plan(6, 'Legs'),
    _plan(7, 'Rest day', rest: true),
  ];

  test('before summary hour: next workout is the day after today', () {
    // Mon 19 Oct 2026 10:00, summary at 19:00 -> fires today (Mon), next = Tue
    expect(
      WorkoutAnalytics.nextWorkoutSummaryLabel(
        plans: plans,
        now: DateTime(2026, 10, 19, 10),
        summaryHour: 19,
      ),
      'Tomorrow: Push',
    );
  });

  test('after summary hour: fires tomorrow, next is the day after that', () {
    // Mon 20:00, summary already passed -> fires Tue, next = Wed
    expect(
      WorkoutAnalytics.nextWorkoutSummaryLabel(
        plans: plans,
        now: DateTime(2026, 10, 19, 20),
        summaryHour: 19,
      ),
      'Tomorrow: Legs + Abs',
    );
  });

  test('rest day and Sunday wrap-around', () {
    // Wed fires Wed, next = Thu rest
    expect(
      WorkoutAnalytics.nextWorkoutSummaryLabel(
        plans: plans,
        now: DateTime(2026, 10, 21, 9),
        summaryHour: 19,
      ),
      'Tomorrow: Rest day',
    );
    // Sun fires Sun, next = Mon
    expect(
      WorkoutAnalytics.nextWorkoutSummaryLabel(
        plans: plans,
        now: DateTime(2026, 10, 25, 9),
        summaryHour: 19,
      ),
      'Tomorrow: Chest + Pull',
    );
  });

  test('falls back when plan list is incomplete', () {
    expect(
      WorkoutAnalytics.nextWorkoutSummaryLabel(
        plans: const [],
        now: DateTime(2026, 10, 19, 9),
        summaryHour: 19,
      ),
      'your next workout',
    );
  });
}
