import '../models/diet_models.dart';
import '../models/fitness_models.dart';

/// A protein food almost anyone can buy and cook: eggs, chicken, soya,
/// paneer, curd and yogurt, milk, whey, beef, fish, chickpeas, peanuts.
class EverydayProtein {
  const EverydayProtein(
    this.foodId,
    this.label,
    this.group, {
    required this.needs,
    this.avoid,
  });

  final String foodId;

  /// How Kai names it ("Boiled eggs", not "Eggs, whole, hard-boiled").
  final String label;

  /// One pick per group, so suggestions are varied (not three dairy foods).
  final String group;

  /// The least a diet must allow to eat it.
  final DietPattern needs;

  /// The "foods I avoid" choice that rules it out.
  final DietAvoid? avoid;
}

abstract final class EverydayProteins {
  static const all = [
    EverydayProtein(
      'egg_whole_boiled',
      'Boiled eggs',
      'egg',
      needs: DietPattern.egg,
      avoid: DietAvoid.egg,
    ),
    EverydayProtein(
      'egg_whites_cooked',
      'Egg whites',
      'egg',
      needs: DietPattern.egg,
      avoid: DietAvoid.egg,
    ),
    EverydayProtein(
      'chicken_breast_grilled',
      'Grilled chicken breast',
      'chicken',
      needs: DietPattern.nonveg,
    ),
    EverydayProtein(
      'soya_chunks_dry',
      'Soya chunks',
      'soy',
      needs: DietPattern.vegan,
      avoid: DietAvoid.soy,
    ),
    EverydayProtein(
      'tofu_firm',
      'Tofu',
      'soy',
      needs: DietPattern.vegan,
      avoid: DietAvoid.soy,
    ),
    EverydayProtein(
      'paneer_fresh',
      'Paneer',
      'dairy',
      needs: DietPattern.veg,
      avoid: DietAvoid.dairy,
    ),
    EverydayProtein(
      'greek_yogurt_nonfat',
      'Greek yogurt',
      'dairy',
      needs: DietPattern.veg,
      avoid: DietAvoid.dairy,
    ),
    EverydayProtein(
      'kerala_curd_cup',
      'Curd (thairu)',
      'dairy',
      needs: DietPattern.veg,
      avoid: DietAvoid.dairy,
    ),
    EverydayProtein(
      'milk_2pct',
      'Milk',
      'dairy',
      needs: DietPattern.veg,
      avoid: DietAvoid.dairy,
    ),
    EverydayProtein(
      'whey_protein_isolate',
      'Whey protein',
      'whey',
      needs: DietPattern.veg,
      avoid: DietAvoid.dairy,
    ),
    EverydayProtein(
      'beef_sirloin_lean',
      'Lean beef',
      'meat',
      needs: DietPattern.nonveg,
      avoid: DietAvoid.beef,
    ),
    EverydayProtein(
      'kerala_meen_curry',
      'Fish curry',
      'fish',
      needs: DietPattern.nonveg,
      avoid: DietAvoid.seafood,
    ),
    EverydayProtein(
      'sardines_canned',
      'Sardines',
      'fish',
      needs: DietPattern.nonveg,
      avoid: DietAvoid.seafood,
    ),
    EverydayProtein(
      'kerala_kadala_curry',
      'Kadala (chickpea) curry',
      'legume',
      needs: DietPattern.vegan,
    ),
    EverydayProtein(
      'peanuts_dry_roasted',
      'Peanuts',
      'nuts',
      needs: DietPattern.vegan,
      avoid: DietAvoid.nuts,
    ),
  ];

  static final Map<String, EverydayProtein> _byId = {
    for (final p in all) p.foodId: p,
  };

  /// Kai's name for [foodId], or null when it is not an everyday protein.
  static String? labelFor(String foodId) => _byId[foodId]?.label;

  /// How good a pick [f] is for [goal]. Losing: most protein per calorie.
  /// Gain weight: calorie-dense with protein. Gain muscle: plenty of
  /// protein without too many calories. Maintain: protein per calorie.
  static double score(FoodItem f, GoalType goal) {
    if (f.calories <= 0) return 0;
    final perKcal = f.proteinG / f.calories;
    return switch (goal) {
      GoalType.lose || GoalType.fatLoss => perKcal,
      GoalType.weightGain => f.calories / 100 + f.proteinG / 10,
      GoalType.gain => perKcal + f.proteinG / 400,
      GoalType.maintain => perKcal + f.proteinG / 800,
    };
  }

  /// Up to [count] everyday protein foods for now: allowed by the diet,
  /// within [kcalLeft], best for [goal] first, one per group. Pure, so
  /// tested.
  static List<FoodItem> pick({
    required List<FoodItem> foods,
    required GoalType goal,
    required double kcalLeft,
    DietPattern pattern = DietPattern.nonveg,
    Set<DietAvoid> avoid = const {},
    int count = 4,
  }) {
    final byId = {for (final f in foods) f.id: f};
    final options = <(FoodItem, EverydayProtein)>[
      for (final p in all)
        if (byId[p.foodId] case final f?)
          if (pattern.allows(p.needs) &&
              (p.avoid == null || !avoid.contains(p.avoid)) &&
              (kcalLeft <= 0 || f.calories <= kcalLeft))
            (f, p),
    ]..sort((a, b) => score(b.$1, goal).compareTo(score(a.$1, goal)));
    final groups = <String>{};
    return [
      for (final (f, p) in options)
        if (groups.add(p.group)) f,
    ].take(count).toList();
  }
}
