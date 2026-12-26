import '../models/fitness_models.dart';

/// The order of exercises in the live workout log: the ones still to do
/// first (in the planned order), then the finished ones at the bottom, in
/// the order they were finished. Pure, so tested.
List<Exercise> workoutLogOrder(
  List<Exercise> exercises,
  List<WorkoutSetLog> logs,
) {
  final todo = <Exercise>[];
  final done = <(Exercise, DateTime)>[];
  for (final e in exercises) {
    final sets = logs.where((s) => s.exerciseId == e.id).toList();
    if (sets.isEmpty || sets.any((s) => !s.completed)) {
      todo.add(e);
      continue;
    }
    var last = DateTime.fromMillisecondsSinceEpoch(0);
    for (final s in sets) {
      final at = s.completedAt;
      if (at != null && at.isAfter(last)) last = at;
    }
    done.add((e, last));
  }
  // Stable: equal times keep the planned order.
  final ordered = [for (var i = 0; i < done.length; i++) (i, done[i])]
    ..sort((a, b) {
      final c = a.$2.$2.compareTo(b.$2.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [...todo, for (final (_, (e, _)) in ordered) e];
}
