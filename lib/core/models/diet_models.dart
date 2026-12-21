import 'fitness_models.dart';

/// What a person eats. Each level includes the ones before it.
enum DietPattern {
  vegan('Vegan', 'Plant foods only'),
  veg('Vegetarian', 'Plants and dairy'),
  egg('Eggetarian', 'Plants, dairy and eggs'),
  nonveg('Non-vegetarian', 'Plants, dairy, eggs, fish and meat');

  const DietPattern(this.label, this.subtitle);
  final String label;
  final String subtitle;

  /// True if a food that needs [required] fits this pattern.
  bool allows(DietPattern required) => required.index <= index;
}

/// Foods the person cannot or will not eat.
enum DietAvoid {
  dairy('Milk and dairy', 'dairy'),
  nuts('Nuts and peanuts', 'nuts'),
  gluten('Wheat and gluten', 'gluten'),
  soy('Soy', 'soy'),
  seafood('Fish and seafood', 'seafood'),
  egg('Eggs', 'egg'),
  beef('Beef', 'beef'),
  pork('Pork', 'pork');

  const DietAvoid(this.label, this.tag);
  final String label;

  /// Matches the `allergens` tags in diet_catalog.json.
  final String tag;
}

enum GateLevel { ok, caution, restricted, blocked }

/// Health situations that change what the app is willing to plan.
enum HealthFlag {
  diabetes('Diabetes or high blood sugar', GateLevel.caution),
  bloodPressure('High blood pressure', GateLevel.caution),
  heart('Heart disease or high cholesterol', GateLevel.caution),
  thyroid('Thyroid condition', GateLevel.caution),
  pregnantOrNursing('Pregnant or breastfeeding', GateLevel.restricted),
  kidney('Kidney disease', GateLevel.blocked),
  eatingDisorder('Eating disorder, now or in the past', GateLevel.blocked);

  const HealthFlag(this.label, this.level);
  final String label;
  final GateLevel level;
}

enum DietRole { carb, protein, veg, fruit, dairy, fat, snack, treat, drink }

/// Where a meal sits in the day.
enum DietSlot {
  breakfast('Breakfast', 'breakfast', '7:00 to 9:00', MealSlot.breakfast),
  midMorning('Mid-morning snack', 'snack', '10:30 to 11:30', MealSlot.snack),
  lunch('Lunch', 'lunch', '12:30 to 14:00', MealSlot.lunch),
  evening('Evening snack', 'snack', '16:00 to 17:30', MealSlot.snack),
  dinner('Dinner', 'dinner', '19:00 to 21:00', MealSlot.dinner),
  bedtime('Bedtime snack', 'snack', '21:30 to 22:30', MealSlot.snack);

  const DietSlot(this.label, this.mealType, this.timeHint, this.logSlot);
  final String label;

  /// Matches the `meals` values in diet_catalog.json.
  final String mealType;
  final String timeHint;

  /// The Daily log meal this is recorded under.
  final MealSlot logSlot;

  bool get isSnack => mealType == 'snack';
}

/// Planning metadata for one food (nutrition lives in the food itself).
class DietCatalogEntry {
  const DietCatalogEntry({
    required this.id,
    required this.role,
    required this.meals,
    required this.pattern,
    required this.allergens,
    required this.max,
    this.limit = false,
    this.common = false,
  });

  final String id;
  final DietRole role;
  final List<String> meals;
  final DietPattern pattern;
  final List<String> allergens;
  final double max;

  /// Fried, sweet or processed: never picked automatically.
  final bool limit;

  /// An everyday food, picked before less usual ones.
  final bool common;

  factory DietCatalogEntry.fromMap(Map<dynamic, dynamic> m) {
    return DietCatalogEntry(
      id: m['id'] as String,
      role: DietRole.values.firstWhere(
        (r) => r.name == m['role'],
        orElse: () => DietRole.snack,
      ),
      meals: List<String>.from(m['meals'] as List? ?? const []),
      pattern: DietPattern.values.firstWhere(
        (p) => p.name == m['pattern'],
        orElse: () => DietPattern.vegan,
      ),
      allergens: List<String>.from(m['allergens'] as List? ?? const []),
      max: (m['max'] as num?)?.toDouble() ?? 2,
      limit: m['tag'] == 'limit',
      common: (m['common'] as bool?) ?? false,
    );
  }
}

/// A food together with its planning metadata.
class DietFood {
  const DietFood({required this.food, required this.entry});

  final FoodItem food;
  final DietCatalogEntry entry;

  String get id => food.id;
  DietRole get role => entry.role;
}

class DietPreferences {
  const DietPreferences({
    this.mealsPerDay = 4,
    this.pattern = DietPattern.nonveg,
    this.avoid = const {},
    this.favouriteIds = const [],
    this.healthFlags = const {},
    this.acknowledgedDisclaimer = false,
  });

  /// 3 to 6.
  final int mealsPerDay;
  final DietPattern pattern;
  final Set<DietAvoid> avoid;
  final List<String> favouriteIds;
  final Set<HealthFlag> healthFlags;
  final bool acknowledgedDisclaimer;

  DietPreferences copyWith({
    int? mealsPerDay,
    DietPattern? pattern,
    Set<DietAvoid>? avoid,
    List<String>? favouriteIds,
    Set<HealthFlag>? healthFlags,
    bool? acknowledgedDisclaimer,
  }) => DietPreferences(
    mealsPerDay: mealsPerDay ?? this.mealsPerDay,
    pattern: pattern ?? this.pattern,
    avoid: avoid ?? this.avoid,
    favouriteIds: favouriteIds ?? this.favouriteIds,
    healthFlags: healthFlags ?? this.healthFlags,
    acknowledgedDisclaimer:
        acknowledgedDisclaimer ?? this.acknowledgedDisclaimer,
  );

  Map<String, dynamic> toMap() => {
    'mealsPerDay': mealsPerDay,
    'pattern': pattern.name,
    'avoid': avoid.map((a) => a.name).toList(),
    'favouriteIds': favouriteIds,
    'healthFlags': healthFlags.map((h) => h.name).toList(),
    'acknowledgedDisclaimer': acknowledgedDisclaimer,
  };

  factory DietPreferences.fromMap(Map<dynamic, dynamic> m) {
    return DietPreferences(
      mealsPerDay: ((m['mealsPerDay'] as num?)?.toInt() ?? 4).clamp(3, 6),
      pattern: DietPattern.values.firstWhere(
        (p) => p.name == m['pattern'],
        orElse: () => DietPattern.nonveg,
      ),
      avoid: {
        for (final n in (m['avoid'] as List? ?? const []))
          ...DietAvoid.values.where((a) => a.name == n),
      },
      favouriteIds: List<String>.from(m['favouriteIds'] as List? ?? const []),
      healthFlags: {
        for (final n in (m['healthFlags'] as List? ?? const []))
          ...HealthFlag.values.where((h) => h.name == n),
      },
      acknowledgedDisclaimer: (m['acknowledgedDisclaimer'] as bool?) ?? false,
    );
  }
}

class PlannedFood {
  const PlannedFood({required this.foodId, required this.servings});

  final String foodId;
  final double servings;

  PlannedFood copyWith({double? servings}) =>
      PlannedFood(foodId: foodId, servings: servings ?? this.servings);

  Map<String, dynamic> toMap() => {'foodId': foodId, 'servings': servings};

  factory PlannedFood.fromMap(Map<dynamic, dynamic> m) => PlannedFood(
    foodId: m['foodId'] as String,
    servings: (m['servings'] as num).toDouble(),
  );
}

class PlannedMeal {
  const PlannedMeal({required this.slot, required this.items});

  final DietSlot slot;
  final List<PlannedFood> items;

  PlannedMeal copyWith({List<PlannedFood>? items}) =>
      PlannedMeal(slot: slot, items: items ?? this.items);

  Map<String, dynamic> toMap() => {
    'slot': slot.name,
    'items': items.map((i) => i.toMap()).toList(),
  };

  factory PlannedMeal.fromMap(Map<dynamic, dynamic> m) => PlannedMeal(
    slot: DietSlot.values.firstWhere((s) => s.name == m['slot']),
    items: [
      for (final i in (m['items'] as List? ?? const []))
        PlannedFood.fromMap(i as Map),
    ],
  );
}

class DietPlan {
  const DietPlan({
    required this.preferences,
    required this.meals,
    required this.createdAt,
    this.variant = 0,
  });

  final DietPreferences preferences;
  final List<PlannedMeal> meals;
  final DateTime createdAt;

  /// Changes the food rotation when the plan is rebuilt or shuffled.
  final int variant;

  DietPlan copyWith({
    DietPreferences? preferences,
    List<PlannedMeal>? meals,
    int? variant,
  }) => DietPlan(
    preferences: preferences ?? this.preferences,
    meals: meals ?? this.meals,
    createdAt: createdAt,
    variant: variant ?? this.variant,
  );

  Map<String, dynamic> toMap() => {
    'preferences': preferences.toMap(),
    'meals': meals.map((m) => m.toMap()).toList(),
    'createdAt': createdAt.toIso8601String(),
    'variant': variant,
  };

  factory DietPlan.fromMap(Map<dynamic, dynamic> m) => DietPlan(
    preferences: DietPreferences.fromMap(m['preferences'] as Map),
    meals: [
      for (final x in (m['meals'] as List? ?? const []))
        PlannedMeal.fromMap(x as Map),
    ],
    createdAt: DateTime.parse(m['createdAt'] as String),
    variant: (m['variant'] as num?)?.toInt() ?? 0,
  );
}
