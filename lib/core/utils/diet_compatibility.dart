
import '../models/diet_models.dart';
import '../models/fitness_models.dart';
import 'diet_planner.dart';

enum DietFit {
  fits('Fits your diet'),
  sometimes('Fits now and then'),
  notForYou('Not for your diet');

  const DietFit(this.label);
  final String label;
}

/// The answer to "can I eat this on my diet?", with plain reasons.
class DietCheck {
  const DietCheck({
    required this.fit,
    required this.reasons,
    this.goodPoints = const [],
    this.slots = const [],
  });

  final DietFit fit;

  /// Why it does not fit, or what to watch. Empty when it simply fits.
  final List<String> reasons;

  /// What is good about it (protein, fibre...).
  final List<String> goodPoints;

  /// Diet meals it can be added to (only for foods in the diet list).
  final List<DietSlot> slots;
}

/// Checks one food against the person's diet choices, health notes and
/// daily target. Foods in the diet list use their planning data; any other
/// food (Kerala restaurant dishes, packaged or custom foods) is judged from
/// its name and nutrition.
abstract final class DietCompatibility {
  static const _meat = [
    'chicken',
    'kozhi',
    'beef',
    'pothu',
    'mutton',
    'aadu',
    'lamb',
    'goat',
    'pork',
    'pandi',
    'duck',
    'mandi',
    'alfaham',
    'shawarma',
    'kabsa',
    'tandoori',
    'turkey',
    'meat',
    'erachi',
    'keema',
    'liver',
  ];
  static const _seafood = [
    'fish',
    'meen',
    'prawn',
    'chemmeen',
    'konchu',
    'shrimp',
    'crab',
    'njandu',
    'squid',
    'koonthal',
    'kanava',
    'mussel',
    'kallumakkaya',
    'kakka',
    'sardine',
    'mathi',
    'mackerel',
    'ayala',
    'karimeen',
    'tuna',
    'salmon',
    'seer',
    'neymeen',
    'anchovy',
    'netholi',
  ];
  static const _egg = ['egg', 'mutta', 'omelette', 'omelet'];
  static const _dairy = [
    'milk',
    'paal',
    'curd',
    'thairu',
    'yogurt',
    'yoghurt',
    'paneer',
    'cheese',
    'ghee',
    'nei',
    'butter',
    'lassi',
    'moru',
    'buttermilk',
    'payasam',
    'kheer',
    'cream',
    'ice cream',
    'kulfi',
    'shake',
    'falooda',
    'whey',
    'casein',
    'kefir',
    'skyr',
    'horlicks',
    'boost',
    'chaya',
    'coffee with milk',
    'badam milk',
  ];
  static const _nuts = [
    'nut',
    'almond',
    'badam',
    'cashew',
    'kaju',
    'peanut',
    'groundnut',
    'kappalandi',
    'pista',
    'walnut',
  ];
  static const _gluten = [
    'wheat',
    'gothambu',
    'chapati',
    'parotta',
    'porotta',
    'barotta',
    'roti',
    'bread',
    'naan',
    'atta',
    'maida',
    'rava',
    'upma',
    'semiya',
    'vermicelli',
    'noodle',
    'pasta',
    'puff',
    'samosa',
    'poori',
    'puri',
    'biscuit',
    'cake',
    'bun',
    'pizza',
    'burger',
    'shawarma',
    'kothu',
  ];
  static const _soy = ['soy', 'soya', 'tofu', 'edamame'];
  static const _salty = [
    'pickle',
    'achar',
    'papad',
    'pappadam',
    'salted',
    'dried fish',
    'unakka meen',
    'chips',
    'mixture',
    'namkeen',
    'soy sauce',
  ];
  static const _fried = [
    'fry',
    'fried',
    'varuthathu',
    'pori',
    'vada',
    'bonda',
    'chips',
    'samosa',
    'cutlet',
    'puff',
    'pakora',
    'bajji',
    '65',
    'broasted',
    'kfc',
    'parotta',
    'porotta',
    'poori',
    'puri',
    'murukku',
    'mixture',
    'unniyappam',
    'achappam',
    'jalebi',
    'halwa',
  ];
  static const _sweet = [
    'payasam',
    'pradhaman',
    'halwa',
    'jalebi',
    'gulab',
    'laddu',
    'sweet',
    'cake',
    'ice cream',
    'falooda',
    'shake',
    'jaggery',
    'sharkara',
    'chocolate',
    'honey',
    'syrup',
    'juice',
    'sarbath',
    'soda',
    'cola',
    'sugar',
  ];

  /// True when a word in [name] starts with one of [words] (so "fish"
  /// matches "fish curry" but "nut" does not match "coconut").
  static bool _has(String name, List<String> words) {
    final n = name
        .toLowerCase()
        // Not animal foods despite the words in them.
        .replaceAll('eggplant', 'brinjal')
        .replaceAll('peanut butter', 'peanut spread')
        .replaceAll('coconut milk', 'coconut extract')
        .replaceAll('almond milk', 'almond drink')
        .replaceAll('soy milk', 'soy drink')
        .replaceAll('oat milk', 'oat drink')
        .replaceAll('black tea', 'tea')
        .replaceAll('kattan chaya', 'tea');
    return words.any(
      (w) => RegExp('(^|[^a-z])${RegExp.escape(w)}').hasMatch(n),
    );
  }

  /// The least strict diet that can eat [food] (by name, for foods outside
  /// the diet list).
  static DietPattern inferPattern(FoodItem food) {
    final n = '${food.name} ${food.aliases.join(' ')}';
    if (_has(n, _meat) || _has(n, _seafood)) return DietPattern.nonveg;
    if (_has(n, _egg)) return DietPattern.egg;
    if (_has(n, _dairy)) return DietPattern.veg;
    return DietPattern.vegan;
  }

  /// Allergen tags (matching [DietAvoid.tag]) guessed from the name.
  static Set<String> inferAllergens(FoodItem food) {
    final n = '${food.name} ${food.aliases.join(' ')}';
    return {
      if (_has(n, _dairy)) 'dairy',
      if (_has(n, _nuts)) 'nuts',
      if (_has(n, _gluten)) 'gluten',
      if (_has(n, _soy)) 'soy',
      if (_has(n, _seafood)) 'seafood',
      if (_has(n, _egg)) 'egg',
      if (_has(n, const ['beef', 'pothu'])) 'beef',
      if (_has(n, const ['pork', 'pandi'])) 'pork',
    };
  }

  static String _patternWord(DietPattern needs) => switch (needs) {
    DietPattern.nonveg => 'meat or fish',
    DietPattern.egg => 'egg',
    DietPattern.veg => 'dairy',
    DietPattern.vegan => 'plant foods',
  };

  static DietCheck check({
    required FoodItem food,
    required DietPreferences prefs,
    required DietTargets targets,
    DietCatalogEntry? entry,
  }) {
    final hard = <String>[];
    final soft = <String>[];
    final good = <String>[];

    // 1. What the person eats.
    final needs = entry?.pattern ?? inferPattern(food);
    if (!prefs.pattern.allows(needs)) {
      hard.add(
        'Has ${_patternWord(needs)}; your diet is ${prefs.pattern.label.toLowerCase()}.',
      );
    }

    // 2. Foods they avoid.
    final allergens = entry != null
        ? entry.allergens.toSet()
        : inferAllergens(food);
    for (final a in prefs.avoid) {
      if (allergens.contains(a.tag)) {
        hard.add('Contains ${a.label.toLowerCase()}, which you avoid.');
      }
    }

    // 3. Fried, sweet or processed.
    final name = '${food.name} ${food.aliases.join(' ')}';
    final fried = entry?.limit == true || _has(name, _fried);
    final sweet = _has(name, _sweet);
    if (entry?.limit == true) {
      soft.add('Fried, sweet or processed: fine now and then, not daily.');
    } else if (fried) {
      soft.add(
        'Fried: keep it occasional, or choose a steamed or curry version.',
      );
    } else if (sweet && food.carbsG >= 20) {
      soft.add('Sweet: a small portion now and then.');
    }

    // 4. Health notes.
    final flags = prefs.healthFlags;
    if (flags.contains(HealthFlag.diabetes) &&
        (sweet || (food.carbsG >= 45 && food.fiberG < 4))) {
      soft.add(
        'Diabetes: high in quick carbs; keep the portion small, with protein and vegetables.',
      );
    }
    if (flags.contains(HealthFlag.heart) && (fried || food.fatG >= 18)) {
      soft.add('Heart or cholesterol: high in fat; have it rarely.');
    }
    if (flags.contains(HealthFlag.bloodPressure) && _has(name, _salty)) {
      soft.add('Blood pressure: salty; go easy on it.');
    }

    // 5. Size against the day.
    if (targets.kcal > 0 && food.calories > targets.kcal * 0.4) {
      final pct = (food.calories / targets.kcal * 100).round();
      soft.add(
        'One serving is $pct% of your day\'s calories; half a serving fits better.',
      );
    }

    // What is good.
    if (food.proteinG >= 15) {
      good.add('Good protein (${food.proteinG.round()} g).');
    } else if (food.proteinQuality == ProteinQuality.complete &&
        food.proteinG >= 6) {
      good.add('Complete protein.');
    }
    if (food.fiberG >= 5) good.add('High in fibre (${food.fiberG.round()} g).');
    if (food.calories <= 80 && food.calories > 0 && hard.isEmpty) {
      good.add('Light: easy to fit in.');
    }

    final fit = hard.isNotEmpty
        ? DietFit.notForYou
        : soft.isNotEmpty
        ? DietFit.sometimes
        : DietFit.fits;

    final slots = <DietSlot>[];
    if (entry != null && hard.isEmpty) {
      for (final s in DietSlot.values) {
        if (entry.meals.contains(s.mealType)) slots.add(s);
      }
    }
    return DietCheck(
      fit: fit,
      reasons: [...hard, ...soft],
      goodPoints: good,
      slots: slots,
    );
  }
}
