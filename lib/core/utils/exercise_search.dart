import '../models/fitness_models.dart';

/// Exercise search that puts the best name matches first: the exact name,
/// then names starting with what was typed, then names with a word
/// starting with it, then names holding every typed word, and only then
/// muscle or equipment matches. Pure, so it is unit-tested.
abstract final class ExerciseSearch {
  /// [all] filtered to what matches [query], best match first. An empty
  /// query keeps every exercise in its order.
  static List<Exercise> filter(List<Exercise> all, String query) {
    final q = _norm(query);
    if (q.isEmpty) return all;
    final scored = <(int, int, Exercise)>[];
    for (var i = 0; i < all.length; i++) {
      final s = score(all[i], q);
      if (s > 0) scored.add((s, i, all[i]));
    }
    scored.sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : a.$2 - b.$2);
    return [for (final s in scored) s.$3];
  }

  /// 0 = no match; higher = better. [query] may be raw text.
  static int score(Exercise e, String query) {
    final q = _norm(query);
    if (q.isEmpty) return 1;
    final name = _norm(e.name);
    final words = name.split(' ');
    final qWords = q.split(' ');
    if (name == q) return 100;
    if (name.startsWith(q)) return 90;
    if (' $name'.contains(' $q')) return 80;
    bool prefixOfWord(String w) => words.any((n) => n.startsWith(w));
    if (qWords.every(prefixOfWord)) return 70;
    if (name.contains(q)) return 50;
    final muscle = _norm(e.muscleGroup.label);
    final equipment = _norm(e.equipment);
    if (muscle == q || equipment == q) return 40;
    if (muscle.startsWith(q) || equipment.startsWith(q)) return 30;
    final all = '$name $muscle $equipment'.split(' ');
    if (qWords.every((w) => all.any((n) => n.startsWith(w)))) return 20;
    return 0;
  }

  static String _norm(String s) {
    var t = ' ${s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ')} '
        .replaceAll(RegExp(r'\s+'), ' ');
    // Common gym spellings, so "dumbell", "z bar", "tricep" or "pull down"
    // find the same exercises.
    // Twice, so neighbouring words ("rows curls") are both caught.
    for (var pass = 0; pass < 2; pass++) {
      _same.forEach((from, to) => t = t.replaceAll(' $from ', ' $to '));
    }
    return t.trim();
  }

  static const _same = {
    'dumbell': 'dumbbell',
    'dumbells': 'dumbbell',
    'dumbbells': 'dumbbell',
    'db': 'dumbbell',
    'e z': 'ez',
    'z bar': 'ez bar',
    'zbar': 'ez bar',
    'ezbar': 'ez bar',
    'curl bar': 'ez bar',
    'triceps': 'tricep',
    'biceps': 'bicep',
    'flyes': 'fly',
    'flies': 'fly',
    'flye': 'fly',
    'pull down': 'pulldown',
    'pulldowns': 'pulldown',
    'push down': 'pushdown',
    'pushdowns': 'pushdown',
    'pull ups': 'pullup',
    'pull up': 'pullup',
    'pullups': 'pullup',
    'push ups': 'pushup',
    'push up': 'pushup',
    'pushups': 'pushup',
    'rows': 'row',
    'curls': 'curl',
    'presses': 'press',
    'raises': 'raise',
    'extensions': 'extension',
  };
}
