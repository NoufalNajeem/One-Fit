import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/calories_burned.dart';
import 'activity_provider.dart';
import 'fit_providers.dart';

/// Calories burned today: walking plus finished workouts. Recomputed when
/// steps, weight, workouts or the date change.
final todayBurnedCaloriesProvider = Provider<BurnedCalories>((ref) {
  ref.watch(currentDateKeyProvider);
  final steps = ref.watch(activityProvider.select((a) => a.todaySteps));
  final weightKg = ref.watch(userProfileProvider.select((p) => p.weightKg));
  final sessions = ref.watch(workoutSessionsProvider);
  return BurnedCalories.forDay(
    day: DateTime.now(),
    steps: steps,
    weightKg: weightKg,
    sessions: sessions,
  );
});
