/// Works out how a serving is counted ("2 eggs", "1 cup", "1 scoop") so the
/// food log can offer a number control next to the weight in grams.
class FoodUnit {
  const FoodUnit({
    required this.perServing,
    required this.unit,
    required this.step,
  });

  /// How many [unit]s one serving holds (2 for "2 eggs (100 g)").
  final double perServing;

  /// Plural-neutral unit text as written ("eggs", "cup", "scoop").
  final String unit;

  /// Size of one tap of the number control, in units.
  final double step;
}

abstract final class FoodQuantity {
  static const _measures = {
    'cup',
    'cups',
    'bowl',
    'bowls',
    'ladle',
    'ladles',
    'glass',
    'glasses',
    'plate',
    'plates',
    'handful',
    'handfuls',
    'tbsp',
    'tsp',
    'jar',
    'can',
  };
  static const _notUnits = {'g', 'kg', 'ml', 'l', 'oz'};

  // "2 eggs", "2 large eggs", "1 piece": size words before the unit are skipped.
  static final _lead = RegExp(
    r'(\d+(?:\.\d+)?)\s*(?:(?:large|medium|small|whole)\s+)*([A-Za-z][A-Za-z\-]*)',
  );

  /// Finds the first "number unit" pair in the label's parentheses or start
  /// that is not a plain weight or volume. Null if the food is weighed.
  static FoodUnit? parseUnit(String servingLabel) {
    final candidates = <String>[];
    final paren = RegExp(r'\(([^)]*)\)').allMatches(servingLabel);
    candidates.add(servingLabel.replaceAll(RegExp(r'\([^)]*\)'), ' '));
    for (final m in paren) {
      candidates.add(m.group(1)!);
    }
    for (final text in candidates) {
      for (final m in _lead.allMatches(text)) {
        final n = double.tryParse(m.group(1)!);
        final unit = m.group(2)!.toLowerCase();
        if (n == null || n <= 0 || _notUnits.contains(unit)) continue;
        // "large", "medium" etc. describe size, not a unit.
        if ({'large', 'medium', 'small', 'whole'}.contains(unit)) continue;
        final measure = _measures.contains(unit);
        return FoodUnit(
          perServing: n,
          unit: m.group(2)!,
          step: measure ? 0.5 : 1,
        );
      }
    }
    return null;
  }

  /// Servings for a typed weight; null when the weight is not usable.
  static double? servingsForGrams(double grams, double servingGrams) {
    if (grams <= 0 || servingGrams <= 0) return null;
    return (grams / servingGrams).clamp(0.05, 50.0).toDouble();
  }

  /// Compact number text: 1 -> "1", 1.5 -> "1.5", 0.7333 -> "0.73".
  static String trim(double v) {
    final s = v.toStringAsFixed(2);
    return s.replaceFirst(RegExp(r'\.?0+$'), '');
  }
}
