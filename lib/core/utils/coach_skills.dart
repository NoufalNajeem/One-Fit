import 'dart:math' as math;

import '../models/diet_models.dart';
import '../models/fitness_models.dart';
import '../storage/fit_storage.dart';
import 'coach_engine.dart';
import 'coach_records.dart';
import 'diet_compatibility.dart';
import 'everyday_protein.dart';
import 'exercise_search.dart';
import 'food_search.dart';

/// Number and name formatting shared by the coach's answers.
abstract final class CoachFormat {
  static String n(num v) {
    final r = v.round();
    final s = r.abs().toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return '${r < 0 ? '-' : ''}$out';
  }

  /// One decimal, without a trailing ".0".
  static String d1(num v) {
    final s = v.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  /// "Eggs, whole, hard-boiled (100 g)" -> "Eggs".
  static String short(String name) =>
      name.split(',').first.split(' (').first.trim();
}

/// Cleans a question before it is understood: lower case, Manglish intent
/// words in English, and common typos of the words the coach listens for.
/// Food names are left alone (the food search has its own Manglish).
abstract final class CoachLanguage {
  static const _manglish = <String, String>{
    'ethra': 'how much',
    'etra': 'how much',
    'enthra': 'how much',
    'kazhichu': 'ate',
    'kazhicchu': 'ate',
    'kazhichath': 'ate',
    'kudichu': 'drank',
    'kudicchu': 'drank',
    'innale': 'yesterday',
    'innu': 'today',
    'ippo': 'now',
    'bhaaram': 'weight',
    'bharam': 'weight',
    'urakkam': 'sleep',
    'urangi': 'slept',
    'nadannu': 'walked',
    'vellam': 'water',
    'vyayamam': 'workout',
    'kalori': 'calories',
    'kalories': 'calories',
    'masamura': 'period',
    'peroid': 'period',
    'peroids': 'periods',
    'preiod': 'period',
    'preiods': 'periods',
    'perid': 'period',
    'periad': 'period',
    'menses': 'period',
    'mensus': 'period',
    'mensis': 'period',
    'cramp': 'cramps',
    'ovulate': 'ovulation',
  };

  static const _vocabulary = [
    'calories',
    'protein',
    'carbs',
    'water',
    'steps',
    'sleep',
    'weight',
    'workout',
    'exercise',
    'exercises',
    'breakfast',
    'lunch',
    'dinner',
    'snacks',
    'yesterday',
    'today',
    'summary',
    'improve',
    'suggest',
    'healthy',
    'compare',
    'alternative',
    'substitute',
    'muscles',
    'biceps',
    'triceps',
    'shoulders',
    'chest',
    'glutes',
    'hamstrings',
    'calves',
    'forearms',
    'dumbbell',
    'dumbbells',
    'barbell',
    'kettlebell',
    'burned',
    'running',
    'walking',
    'cycling',
    'swimming',
    'skipping',
    'badminton',
    'football',
    'cricket',
    'convert',
    'pounds',
    'record',
    'progress',
    'vegetarian',
    'minutes',
    'remaining',
  ];

  static String normalize(String question) {
    var q = question
        .toLowerCase()
        .replaceAll(RegExp(r'[’‘`]'), "'")
        .replaceAll(RegExp(r'[!]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (q.endsWith('.')) q = q.substring(0, q.length - 1).trim();
    final words = q.split(' ');
    for (var i = 0; i < words.length; i++) {
      final raw = words[i];
      final core = raw.replaceAll(RegExp(r'[?,]'), '');
      final tail = raw.substring(core.length.clamp(0, raw.length));
      final mapped = _manglish[core] ?? _fixTypo(core);
      if (mapped != core) words[i] = '$mapped$tail';
    }
    return words.join(' ');
  }

  /// The vocabulary word [w] is a typo of, or [w] itself.
  /// Real words that sit one letter away from a vocabulary word.
  static const _keep = {
    'weigh',
    'weighs',
    'sleepy',
    'chests',
    'lunges',
    'steak',
  };

  static String _fixTypo(String w) {
    if (w.length < 5 || _vocabulary.contains(w) || _keep.contains(w)) return w;
    final limit = w.length >= 8 ? 2 : 1;
    String? best;
    var bestD = limit + 1;
    for (final v in _vocabulary) {
      if ((v.length - w.length).abs() > limit) continue;
      final d = distance(w, v);
      if (d < bestD) {
        best = v;
        bestD = d;
      }
    }
    return best ?? w;
  }

  /// Edit distance where swapping two neighbours counts as one edit.
  static int distance(String a, String b) {
    final rows = List.generate(
      a.length + 1,
      (_) => List.filled(b.length + 1, 0),
    );
    for (var i = 0; i <= a.length; i++) {
      rows[i][0] = i;
    }
    for (var j = 0; j <= b.length; j++) {
      rows[0][j] = j;
    }
    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        var v = math.min(
          math.min(rows[i - 1][j] + 1, rows[i][j - 1] + 1),
          rows[i - 1][j - 1] + cost,
        );
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
          v = math.min(v, rows[i - 2][j - 2] + 1);
        }
        rows[i][j] = v;
      }
    }
    return rows[a.length][b.length];
  }
}

/// An amount said with a food: "2", "half", "150 g", "1.5 cups".
class CoachAmount {
  const CoachAmount(this.value, this.unit, this.rest);

  final double value;

  /// g, ml, kg, or null for pieces / servings / cups.
  final String? unit;

  /// The food words without the amount.
  final String rest;

  static const _words = {
    'a': 1.0,
    'an': 1.0,
    'one': 1.0,
    'two': 2.0,
    'three': 3.0,
    'four': 4.0,
    'five': 5.0,
    'six': 6.0,
    'seven': 7.0,
    'eight': 8.0,
    'nine': 9.0,
    'ten': 10.0,
    'half': 0.5,
    'quarter': 0.25,
  };

  static const _unit =
      r'(g|gm|gms|grams?|kg|kgs|ml|pieces?|pcs?|nos?|servings?|cups?|bowls?|'
      r'plates?|slices?|glass(?:es)?|katoris?|scoops?|tbsp|tsp)';

  static double? _num(String s) => double.tryParse(s) ?? _words[s];

  static String? _cleanUnit(String? u) {
    if (u == null) return null;
    if (RegExp(r'^(g|gm|gms|grams?)$').hasMatch(u)) return 'g';
    if (RegExp(r'^kgs?$').hasMatch(u)) return 'kg';
    if (u == 'ml') return 'ml';
    return null;
  }

  /// Splits "2 chapati", "150g chicken breast", "chapati 2", "half cup rice".
  static CoachAmount? parse(String text) {
    final t = text.trim();
    final lead = RegExp(
      '^(\\d+(?:\\.\\d+)?|a|an|one|two|three|four|five|six|seven|eight|nine|ten|half|quarter)'
      '\\s*(?:$_unit\\b)?\\s*(?:of\\s+)?(.+)\$',
    ).firstMatch(t);
    if (lead != null) {
      final word = lead.group(1)!;
      final rest = lead.group(3)!.trim();
      // "a" / "an" need a space after them ("apple" is not "a pple").
      final spaced = double.tryParse(word) != null || t.startsWith('$word ');
      final v = _num(word);
      if (v != null && v > 0 && spaced && rest.length >= 2) {
        return CoachAmount(v, _cleanUnit(lead.group(2)), rest);
      }
    }
    final tail = RegExp('^(.+?)\\s+(\\d+(?:\\.\\d+)?)\\s*(?:$_unit\\b)?\$')
        .firstMatch(t);
    if (tail != null) {
      final v = double.parse(tail.group(2)!);
      if (v > 0) {
        return CoachAmount(v, _cleanUnit(tail.group(3)), tail.group(1)!.trim());
      }
    }
    return null;
  }

  /// How many of the food's servings this amount is.
  double servingsOf(FoodItem f) {
    final grams = switch (unit) {
      'g' || 'ml' => value,
      'kg' => value * 1000,
      _ => null,
    };
    if (grams != null) {
      return f.servingGrams > 0 ? grams / f.servingGrams : 1;
    }
    // "3 eggs" when one serving is "2 large eggs (100 g)".
    final count = piecesPerServing(f.servingLabel);
    return count != null && count > 0 ? value / count : value;
  }

  /// The number of pieces in a serving label, e.g. 2 for "2 large eggs"
  /// or 4 for "132 g (4 whites)"; null for "1 cup (180 g)" or "100 g".
  static double? piecesPerServing(String label) {
    for (final m in RegExp(
      r'(\d+(?:\.\d+)?)\s+(?:large |medium |small |whole |big )?([a-z]+)',
    ).allMatches(label.toLowerCase())) {
      final word = m.group(2)!;
      if (RegExp(
        r'^(g|gm|grams?|ml|kg|cups?|tbsp|tsp|bowls?|plates?|glass(es)?|oz|servings?|scoops?|katoris?|ladles?)$',
      ).hasMatch(word)) {
        continue;
      }
      return double.parse(m.group(1)!);
    }
    return null;
  }
}

/// The coach's skills beyond today's numbers: logging from a sentence,
/// amounts, comparing and finding foods, meal ideas, food history,
/// calculators, exercise finder and history, and weight trend.
/// Each returns null when the question is not for it.
abstract final class CoachSkills {
  static String n(num v) => CoachFormat.n(v);

  static MealSlot mealFor(DateTime t) => MealSlot.forHour(t.hour);

  static MealSlot? _mealIn(String q) {
    if (RegExp(r'\bbreakfast\b').hasMatch(q)) return MealSlot.breakfast;
    if (RegExp(r'\blunch\b').hasMatch(q)) return MealSlot.lunch;
    if (RegExp(r'\bdinner|supper\b').hasMatch(q)) return MealSlot.dinner;
    if (RegExp(r'\bsnacks?\b').hasMatch(q)) return MealSlot.snack;
    return null;
  }

  static final _dishWords = RegExp(
    r'\b(biryani|roast|curry|fry|fried|puff|bowl|cakes?|sausage|kothu|stew|pathiri|'
    r'plant|salad|soup|sandwich|wrap|burger|pizza|rolls?|noodles|masala|varuthathu|ularthiyathu|'
    r'65|tikka|tandoori|kebab|lollipop|chilli|manchurian|shawarma|alfaham|kabsa|mandi|kuzhimandi|'
    r'sukka|pidi|cutlet|fried rice|kothu)\b',
  );
  static final _plainWords = RegExp(
    r'\b(rice|white|plain|whole|boiled|cooked|fresh|grilled|roasted|steamed|breast)\b',
  );

  /// Best food for [name]: the food search, then a nudge towards the plain
  /// food ("rice" is cooked rice, not rice flatbread; "egg" is eggs, not
  /// egg biryani) unless a dish was named.
  static FoodItem? findFood(String name, CoachData d) {
    final q = name.trim().replaceAll(RegExp(r'^(the|some|my)\s+'), '');
    if (q.length < 2 || d.foods.isEmpty) return null;
    final hits = searchFoods(foods: d.foods, query: q).take(40).toList();
    if (hits.isEmpty) return null;
    final single = q.endsWith('s') ? q.substring(0, q.length - 1) : q;
    double score(int i, FoodItem f) {
      final core = f.name
          .toLowerCase()
          .split(',')
          .first
          .split(' (')
          .first
          .trim();
      final words = core.split(RegExp(r'[^a-z]+'));
      // The search order still counts, a little.
      var v = i * 0.25;
      if (core == q || core == single || core == '${single}s') {
        v -= 20;
      } else if (core.startsWith('$q ') ||
          core.startsWith('$single ') ||
          words.first == single) {
        v -= 8;
      } else if (words.contains(q) || words.contains(single)) {
        v -= 4;
      } else if (RegExp('\\b${RegExp.escape(single)}')
          .hasMatch(f.name.toLowerCase())) {
        v -= 5;
      }
      if (f.cuisine == 'kerala') v -= 1.5;
      if (RegExp(r' (with|and|&) ').hasMatch(core) && !q.contains(' ')) v += 4;
      if (_dishWords.hasMatch(core) && !_dishWords.hasMatch(q)) v += 6;
      final outside = f.name.toLowerCase().replaceAll(RegExp(r'\(.*?\)'), '');
      v -= 1.5 * _plainWords.allMatches(outside).length;
      return v;
    }

    var best = hits.first.food;
    var bestScore = double.infinity;
    for (final (i, h) in hits.indexed) {
      final v = score(i, h.food);
      if (v < bestScore) {
        best = h.food;
        bestScore = v;
      }
    }
    return best;
  }

  static final _nonVeg = RegExp(
    r'\b(chicken|mutton|beef|pothu|pork|fish|meen|prawns?|shrimp|crab|lobster|squid|koonthal|tuna|salmon|cod|'
    r'haddock|tilapia|halibut|snapper|mahi|sardines?|mathi|mackerel|ayala|anchov\w*|netholi|karimeen|catfish|'
    r'trout|turkey|duck|lamb|goat|bacon|ham|sausage|venison|bison|steak|veal|quail|rabbit|jerky|kakka|clams?|mussels?|oysters?|meat|keema|liver|alfaham|shawarma)\b',
  );
  static final _eggWord = RegExp(r'\b(eggs?|omelett?e?|mutta)\b');

  /// The least strict diet that can eat [f], also catching fish and meats
  /// the diet list does not name.
  static DietPattern dietOf(FoodItem f) {
    final name = '${f.name} ${f.aliases.join(' ')}'.toLowerCase();
    if (f.category == 'Seafood' || _nonVeg.hasMatch(name)) {
      return DietPattern.nonveg;
    }
    if (_eggWord.hasMatch(name)) return DietPattern.egg;
    return DietCompatibility.inferPattern(f);
  }

  /// Well-known lifts first, so lists start with what people do in a gym.
  static const _popular = [
    'barbell bench press - medium grip',
    'dumbbell bench press',
    'incline dumbbell press',
    'pushups',
    'push-up wide',
    'incline push-up',
    'decline push-up',
    'dips - chest version',
    'cable crossover',
    'dumbbell flyes',
    'machine bench press',
    'pec deck fly (machine)',
    'barbell incline bench press - medium grip',
    'pullups',
    'chin-up',
    'wide-grip lat pulldown',
    'seated cable rows',
    'bent over barbell row',
    'one-arm dumbbell row',
    'inverted row',
    'barbell deadlift',
    'face pull',
    'superman',
    't-bar row with handle',
    'barbell squat',
    'goblet squat',
    'bodyweight squat',
    'leg press',
    'dumbbell lunges',
    'bodyweight walking lunge',
    'split squats',
    'leg extensions',
    'hack squat',
    'romanian deadlift',
    'lying leg curls',
    'seated leg curl',
    'good morning',
    'barbell hip thrust',
    'barbell glute bridge',
    'single leg glute bridge',
    'butt lift (bridge)',
    'glute kickback',
    'dumbbell step ups',
    'standing calf raises',
    'seated calf raise',
    'calf raise on a dumbbell',
    'dumbbell shoulder press',
    'barbell shoulder press',
    'standing military press',
    'side lateral raise',
    'arnold dumbbell press',
    'upright barbell row',
    'cable rear delt fly',
    'handstand push-ups',
    'barbell curl',
    'dumbbell bicep curl',
    'hammer curls',
    'preacher curl',
    'ez-bar curl',
    'incline dumbbell curl',
    'concentration curls',
    'triceps pushdown',
    'dips - triceps version',
    'bench dips',
    'ez-bar skullcrusher',
    'overhead triceps',
    'close-grip barbell bench press',
    'tricep dumbbell kickback',
    'lying triceps press',
    'barbell shrug',
    'dumbbell shrug',
    'plank',
    'crunches',
    'hanging leg raise',
    'russian twist',
    'mountain climbers',
    'reverse crunch',
    'cable crunch',
    'flat bench lying leg raise',
    'one-arm kettlebell swings',
    'kettlebell one-legged deadlift',
    'palms-up barbell wrist curl over a bench',
    'cable wrist curl',
  ];

  static final _oddKit = RegExp(
    r'\b(chains?|bands?|sled|smith|leverage|ring|suspended|physioball)\b',
  );

  /// Lower is more familiar: the popular list, then short plain names.
  static double familiarity(Exercise e) {
    final name = e.name.toLowerCase();
    final i = _popular.indexOf(name);
    if (i >= 0) return i.toDouble();
    var v = 200.0 + name.split(RegExp(r'\s+')).length * 3;
    if (_oddKit.hasMatch(name) || e.equipment == 'Other') v += 40;
    return v;
  }

  /// Best exercise for [name]: the search, then the most familiar of the
  /// close matches ("bench press" is the barbell bench press).
  static Exercise? findExercise(String name, CoachData d) {
    final q = name.trim().toLowerCase();
    if (q.length < 3 || d.exercises.isEmpty) return null;
    // The plural and the singular ("squats", "squat") both count.
    final singular = q.replaceAll(RegExp(r'(?<=[a-z])s\b'), '');
    final hits = <Exercise>{
      for (final query in {q, singular})
        ...ExerciseSearch.filter(
          d.exercises,
          query,
        ).where((e) => ExerciseSearch.score(e, query) >= 50).take(60),
    }.toList();
    if (hits.isEmpty) return null;
    final words = q.split(RegExp(r'\s+')).where((w) => w.length > 2).toList();
    double score(Exercise e) {
      final n = e.name.toLowerCase();
      if (n == q) return -1000;
      final all = words.every(
        (w) => n.contains(w.replaceAll(RegExp(r'e?s$'), '')),
      );
      return familiarity(e) + (all ? 0 : 500);
    }

    hits.sort((a, b) => score(a).compareTo(score(b)));
    return hits.first;
  }

  // ---------------------------------------------------------------- logging

  static final _logRe = RegExp(
    r'^(?:please )?(?:log|add|track|record|i (?:just )?(?:ate|had)|just (?:ate|had)|ate|had)\s+(.+)$',
  );

  /// "log 2 chapati for dinner", "I ate 3 eggs", "add 150 g chicken".
  static CoachReply? logFood(String q, CoachData d) {
    final m = _logRe.firstMatch(q);
    if (m == null) return null;
    var item = m.group(1)!;
    if (RegExp(r'\b(water|weight|workout|set|reps?)\b').hasMatch(item)) {
      return null;
    }
    final meal = _mealIn(item) ?? mealFor(d.now);
    item = item
        .replaceAll(
          RegExp(
            r'\s*\b(for|at|in|to|as)?\s*(my )?(breakfast|lunch|dinner|supper|snacks?)\b',
          ),
          '',
        )
        .replaceAll(RegExp(r'\b(today|now|just now)\b'), '')
        .trim();
    if (item.length < 2) return null;
    final amount = CoachAmount.parse(item);
    final food = findFood(amount?.rest ?? item, d);
    if (food == null) return null;
    final servings = amount?.servingsOf(food) ?? 1.0;
    final kcal = food.calories * servings;
    final protein = food.proteinG * servings;
    final left = d.kcalTarget - d.kcalEaten - kcal;
    final short = CoachFormat.short(food.name);
    return CoachReply(
      '${CoachFormat.d1(servings)} × ${food.servingLabel} to ${meal.label.toLowerCase()}: '
      '${n(kcal)} kcal, ${CoachFormat.d1(protein)} g protein.\n'
      '${left >= 0 ? 'After this you have ${n(left)} kcal left today.' : 'This takes you ${n(-left)} kcal over today\'s target.'}',
      title: 'Log $short',
      topic: CoachTopic.food,
      foodId: food.id,
      stats: [
        CoachStat('kcal', n(kcal)),
        CoachStat('Protein', '${CoachFormat.d1(protein)} g'),
        CoachStat('Carbs', '${n(food.carbsG * servings)} g'),
        CoachStat('Fat', '${n(food.fatG * servings)} g'),
      ],
      actions: [
        CoachAction(
          CoachActionKind.logFood,
          'Log to ${meal.label}',
          foodId: food.id,
          servings: servings,
          meal: meal,
        ),
        CoachAction(CoachActionKind.logFood, 'Change amount', foodId: food.id),
      ],
      followUps: const ['What should I eat next?', 'Today\'s summary'],
    );
  }

  static final _weightRe = RegExp(
    r'^(?:log |save |record |update )?(?:my )?(?:body ?)?(?:weight|i weigh)\s*(?:is|was|today|now|:|=)?\s*'
    r'(\d{2,3}(?:\.\d+)?)\s*(kg|kgs|kilos?|lbs?|pounds)?(?: today| now)?$',
  );

  /// "my weight is 74.2", "weight 74 kg", "I weigh 165 lbs".
  static CoachReply? logWeight(String q, CoachData d) {
    final m = _weightRe.firstMatch(q);
    if (m == null) return null;
    var kg = double.parse(m.group(1)!);
    final unit = m.group(2) ?? '';
    if (unit.startsWith('lb') || unit == 'pounds') kg *= 0.45359237;
    if (kg < 25 || kg > 300) return null;
    final last = d.weights.isEmpty ? null : d.weights.last.weightKg;
    final change = last == null ? null : kg - last;
    return CoachReply(
      'Save ${CoachFormat.d1(kg)} kg for today?'
      '${change == null ? '' : ' Last weigh-in was ${CoachFormat.d1(last!)} kg '
                '(${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)} kg).'}',
      title: 'Log weight',
      actions: [
        CoachAction(
          CoachActionKind.logWeight,
          'Save ${CoachFormat.d1(kg)} kg',
          weightKg: kg,
        ),
      ],
      followUps: const ['My weight trend', 'How long to my goal?'],
    );
  }

  // ------------------------------------------------------------------ foods

  /// A food reply for an amount: "calories in 2 chapati", "150g chicken".
  static CoachReply? foodAmount(String foodText, CoachData d) {
    final amount = CoachAmount.parse(foodText);
    if (amount == null) return null;
    final f = findFood(amount.rest, d);
    if (f == null) return null;
    final s = amount.servingsOf(f);
    final kcal = f.calories * s;
    final left = d.kcalTarget - d.kcalEaten;
    final said = amount.unit == null
        ? '${CoachFormat.d1(amount.value)} × ${CoachFormat.short(f.name)}'
        : '${CoachFormat.d1(amount.value)} ${amount.unit} ${CoachFormat.short(f.name)}';
    return CoachReply(
      '$said is ${CoachFormat.d1(s)} × ${f.servingLabel}: ${n(kcal)} kcal.\n'
      '${kcal <= left ? 'It fits: you have ${n(left)} kcal left today.' : 'That is more than the ${n(math.max(0, left))} kcal you have left today.'}',
      title: f.name,
      topic: CoachTopic.food,
      foodId: f.id,
      stats: [
        CoachStat('kcal', n(kcal)),
        CoachStat('Protein', '${CoachFormat.d1(f.proteinG * s)} g'),
        CoachStat('Carbs', '${n(f.carbsG * s)} g'),
        CoachStat('Fat', '${n(f.fatG * s)} g'),
      ],
      actions: [
        CoachAction(
          CoachActionKind.logFood,
          'Log $said',
          foodId: f.id,
          servings: s,
          meal: mealFor(d.now),
        ),
      ],
      followUps: ['Burn off $said', 'What should I eat?'],
    );
  }

  static final _compareRe = [
    RegExp(
      r'^(?:compare\s+)?(.+?)\s+(?:vs\.?|versus|or|and)\s+(.+?)(?:\s+which.*)?\??$',
    ),
  ];

  /// "puttu vs appam", "compare egg and paneer", "which is better, oats or
  /// rice", "which has more protein chicken or fish".
  static CoachReply? compareFoods(String q, CoachData d) {
    final asks =
        q.contains(' vs') ||
        q.contains('versus') ||
        q.startsWith('compare') ||
        RegExp(r'^(which|what) (is|has|one is|food is)').hasMatch(q) ||
        q.contains('better') ||
        q.contains('healthier');
    if (!asks) return null;
    var s = q
        .replaceAll(
          RegExp(
            r'^(which|what)\s+(one\s+)?(is|has|food is|gives)\s+(better|healthier|more protein|less calories|fewer calories|lower calories|more calories|best)\s*(for (weight loss|fat loss|muscle|me|gain|cutting|bulking))?\s*[,:]?\s*',
          ),
          '',
        )
        .replaceAll(RegExp(r'\s*[,]?\s*which (is|one is|has) .*$'), '')
        .replaceAll(RegExp(r'\s+(better|healthier)\??$'), '')
        .replaceAll(RegExp(r'^is\s+'), '')
        .replaceAll('?', '')
        .trim();
    for (final re in _compareRe) {
      final m = re.firstMatch(s);
      if (m == null) continue;
      final a = findFood(m.group(1)!, d);
      final b = findFood(m.group(2)!, d);
      if (a == null || b == null || a.id == b.id) return null;
      double ppk(FoodItem f) =>
          f.calories <= 0 ? 0 : f.proteinG * 100 / f.calories;
      final lighter = a.calories <= b.calories ? a : b;
      final leaner = ppk(a) >= ppk(b) ? a : b;
      final close =
          (ppk(a) - ppk(b)).abs() <
          math.max(1.0, math.max(ppk(a), ppk(b)) * 0.2);
      final FoodItem pick;
      final String why;
      switch (d.goal) {
        case GoalType.lose || GoalType.fatLoss:
          if (!close && leaner.calories <= lighter.calories * 1.3) {
            pick = leaner;
            why = 'more protein for its calories keeps you full on a cut';
          } else {
            pick = lighter;
            why = close
                ? 'protein is about the same, so fewer calories wins on a cut'
                : 'it saves ${n((a.calories - b.calories).abs())} kcal a serving';
          }
        case GoalType.gain:
          pick = a.proteinG + a.calories / 50 >= b.proteinG + b.calories / 50
              ? a
              : b;
          why = 'it gives more calories and protein to build with';
        case GoalType.weightGain:
          pick = a.calories >= b.calories ? a : b;
          why = 'more calories a serving makes gaining weight easier';
        case GoalType.maintain:
          pick = close ? lighter : leaner;
          why = close
              ? 'protein is about the same and it is lighter'
              : 'it gives more protein for its calories';
      }
      String line(FoodItem f) =>
          '• ${CoachFormat.short(f.name)} (${f.servingLabel}): ${n(f.calories)} kcal, '
          '${CoachFormat.d1(f.proteinG)} g protein, ${n(f.carbsG)} g carbs, ${n(f.fatG)} g fat';
      return CoachReply(
        [
          line(a),
          line(b),
          '',
          '${CoachFormat.short(lighter.name)} is lighter. '
              '${close ? 'Protein per 100 kcal is similar (${CoachFormat.d1(ppk(a))} vs ${CoachFormat.d1(ppk(b))} g).' : '${CoachFormat.short(leaner.name)} has more protein per 100 kcal (${CoachFormat.d1(ppk(leaner))} g).'} '
              'For your goal (${d.goal.label.toLowerCase()}) pick ${CoachFormat.short(pick.name)}: $why. '
              'Portion size matters more than the choice.',
        ].join('\n'),
        title: '${CoachFormat.short(a.name)} vs ${CoachFormat.short(b.name)}',
        topic: CoachTopic.food,
        foodId: pick.id,
        actions: [
          CoachAction(
            CoachActionKind.logFood,
            'Log ${CoachFormat.short(pick.name)}',
            foodId: pick.id,
          ),
        ],
        followUps: [
          'Calories in ${CoachFormat.short(a.name)}',
          'Calories in ${CoachFormat.short(b.name)}',
        ],
      );
    }
    return null;
  }

  /// "high protein foods", "veg protein", "snacks under 200 kcal", "foods
  /// with 20 g protein", "low carb kerala breakfast", "low calorie snacks".
  static CoachReply? findFoods(String q, CoachData d) {
    if (d.foods.isEmpty) return null;
    final listy = RegExp(
      r'\b(foods?|snacks?|options|items|things|sources?|ideas|meals?|breakfast|dishes)\b',
    ).hasMatch(q);
    final highProtein = RegExp(
      r'(high|rich|more|good|best|top)[ -](in )?protein|protein[ -](rich|foods?|sources?|snacks?)|sources? of protein',
    ).hasMatch(q);
    final minProteinM = RegExp(
      r'(?:over|above|at least|min(?:imum)?|with|more than)\s*(\d+)\s*g?\s*(?:of\s+)?protein',
    ).firstMatch(q);
    final maxKcalM = RegExp(
      r'(?:under|below|less than|within|upto|up to|max(?:imum)?)\s*(\d+)\s*(?:kcal|cal(?:ories?)?)?',
    ).firstMatch(q);
    final lowCal = RegExp(r'low[ -](cal|calorie|kcal)|light (snacks?|foods?)')
        .hasMatch(q);
    final lowCarb = RegExp(r'low[ -]carbs?|keto').hasMatch(q);
    final lowFat = RegExp(r'low[ -]fat').hasMatch(q);
    final fiber = RegExp(r'high[ -]fib(er|re)|fib(er|re)[ -]rich').hasMatch(q);
    final veg = RegExp(r'\b(veg|vegetarian|vegan|plant)\b').hasMatch(q);
    final vegan = q.contains('vegan') || q.contains('plant');
    final kerala = RegExp(r'\b(kerala|malayali|nadan)\b').hasMatch(q);
    final meal = _mealIn(q);
    final constrained =
        highProtein ||
        minProteinM != null ||
        maxKcalM != null ||
        lowCal ||
        lowCarb ||
        lowFat ||
        fiber;
    if (!constrained || (!listy && !highProtein && maxKcalM == null)) {
      return null;
    }
    final minProtein = minProteinM == null
        ? null
        : double.parse(minProteinM.group(1)!);
    final maxKcal = maxKcalM == null ? null : double.parse(maxKcalM.group(1)!);
    bool patternOk(FoodItem f) {
      final p = dietOf(f);
      // Without "veg" in the question, the person's own food type rules.
      if (!veg) return d.foodPattern.allows(p);
      return vegan
          ? p == DietPattern.vegan
          : (p == DietPattern.vegan || p == DietPattern.veg);
    }

    final snackRe = RegExp(
      r'pori|vada|bonda|unniyappam|achappam|kozhukatta|\bada\b|sundal|puffs?|cutlet|samosa|banana|pazham|'
      r'murukku|chips|\btea\b|coffee|juice|lassi|moru|buttermilk|nuts|peanut|cashew|almond|dates|makhana|'
      r'sprouts|chana|yogurt|curd|\bbar\b',
    );
    final breakfastRe = RegExp(
      r'puttu|appam|idiyappam|dosa|idli|upma|uppumavu|pathiri|oats|omelet|\beggs?\b|bread|toast|poha|muesli|'
      r'cornflakes|banana|kadala|vada|pongal|uttapam|chapati|paratha|porotta|parotta|smoothie|yogurt|curd|milk|'
      r'sandwich|pancake|cereal|granola|sprouts|paneer',
    );
    bool mealOk(FoodItem f) {
      final name = '${f.name} ${f.aliases.join(' ')}'.toLowerCase();
      return switch (meal) {
        MealSlot.snack =>
          f.calories <= 350 &&
              (const {
                    'Snacks',
                    'Fruits',
                    'Dairy & Eggs',
                  }.contains(f.category) ||
                  snackRe.hasMatch(name)),
        MealSlot.breakfast => breakfastRe.hasMatch(name),
        _ => true,
      };
    }

    final wantsPowder = RegExp(r'powder|shake|supplement|whey|casein')
        .hasMatch(q);
    // Foods logged this week come first among equals: they are what you eat.
    final usual = {
      for (final logs in d.recentLogs.values)
        for (final l in logs) l.foodId,
    };
    final list = d.foods.where((f) {
      // Under 30 kcal a serving is a condiment (lemon juice, mustard), not food.
      if (f.calories < 30 || f.category == 'Fats & Oils') return false;
      if (f.category == 'Beverages' && !q.contains('drink')) return false;
      if (minProtein != null && f.proteinG < minProtein) return false;
      if (maxKcal != null && f.calories > maxKcal) return false;
      if (highProtein &&
          (f.proteinG < 8 || f.proteinG * 100 / f.calories < 6)) {
        return false;
      }
      if (f.name.toLowerCase().contains('powder') && !wantsPowder) return false;
      if (lowCal && f.calories > 150) return false;
      if (lowCarb && f.carbsG > 10) return false;
      if (lowFat && f.fatG > 5) return false;
      if (fiber && f.fiberG < 4) return false;
      if (kerala && f.cuisine != 'kerala') return false;
      return mealOk(f) && patternOk(f);
    }).toList();
    double score(FoodItem f) {
      final boost = usual.contains(f.id) ? 1.25 : 1.0;
      if (lowCal) return -f.calories / boost;
      if (lowCarb) return (-f.carbsG + f.proteinG / 10) * (2 - boost);
      if (fiber) return f.fiberG * boost;
      // Everyday protein (eggs, chicken, soya, paneer, curd, whey, fish...)
      // comes before rarer foods.
      final everyday = EverydayProteins.labelFor(f.id) != null ? 1.6 : 1.0;
      return f.proteinG * 100 / f.calories * boost * everyday;
    }

    list.sort((a, b) => score(b).compareTo(score(a)));
    final names = <String>{};
    list.retainWhere((f) => names.add(CoachFormat.short(f.name).toLowerCase()));
    final what = [
      if (kerala) 'Kerala',
      if (vegan) 'vegan' else if (veg) 'vegetarian',
      if (highProtein || minProtein != null) 'high-protein',
      if (lowCal) 'low-calorie',
      if (lowCarb) 'low-carb',
      if (lowFat) 'low-fat',
      if (fiber) 'high-fibre',
      meal == MealSlot.snack
          ? 'snacks'
          : meal == MealSlot.breakfast
          ? 'breakfast foods'
          : 'foods',
      if (maxKcal != null) 'under ${n(maxKcal)} kcal',
      if (minProtein != null) 'with ${n(minProtein)} g+ protein',
    ].join(' ');
    if (list.isEmpty) {
      return CoachReply(
        'No $what in the food list. Try a wider range, like "high protein snacks".',
        title: 'Food finder',
        followUps: const ['High protein foods', 'Low calorie snacks'],
      );
    }
    final top = list.take(6).toList();
    return CoachReply(
      [
        for (final f in top)
          '• ${CoachFormat.short(f.name)}: ${n(f.calories)} kcal, '
              '${CoachFormat.d1(f.proteinG)} g protein (${f.servingLabel})',
      ].join('\n'),
      title: '${what[0].toUpperCase()}${what.substring(1)}',
      topic: CoachTopic.food,
      foodId: top.first.id,
      actions: [
        CoachAction(
          CoachActionKind.logFood,
          'Log ${CoachFormat.short(top.first.name)}',
          foodId: top.first.id,
        ),
      ],
      followUps: [
        'Calories in ${CoachFormat.short(top.first.name)}',
        if (top.length > 1)
          '${CoachFormat.short(top[0].name)} vs ${CoachFormat.short(top[1].name)}',
        'Plan my next meal',
      ],
    );
  }

  /// "plan my dinner", "meal for 500 kcal", "how do I hit my protein".
  static CoachReply? mealPlan(String q, CoachData d) {
    final asks = RegExp(
      r'(plan|build|make|create|design|give me)\s+(a |my |the )?(next )?(meal|dinner|lunch|breakfast|snack|plate|diet)|'
      r'meal (for|with|under|of)\s+\d+|hit my protein|reach my protein|complete my (protein|calories)|'
      r'remaining (calories|kcal|protein)|what can i eat (with|for|in) (the )?(remaining|rest)|fill my (calories|protein)',
    ).hasMatch(q);
    if (!asks || d.foods.isEmpty) return null;
    final given = RegExp(r'(\d{3,4})\s*(kcal|cal|calories)?').firstMatch(q);
    final budget = given != null
        ? double.parse(given.group(1)!)
        : math.max(0.0, d.kcalTarget - d.kcalEaten);
    if (budget < 120) {
      return const CoachReply(
        'You are at today\'s calories. If you are hungry, have something very light: '
        'cucumber, salad, buttermilk (moru) or black tea.',
        title: 'Meal idea',
      );
    }
    final proteinLeft = math.max(0.0, d.proteinTarget - d.proteinEaten);
    final meal = _mealIn(q) ?? mealFor(d.now);
    final preferKerala = d.suggestions.any((f) => f.cuisine == 'kerala');
    bool usable(FoodItem f) =>
        f.calories > 20 &&
        f.category != 'Fats & Oils' &&
        f.category != 'Beverages';
    final usual = {
      for (final logs in d.recentLogs.values)
        for (final l in logs) l.foodId,
    };
    double kb(FoodItem f) =>
        (preferKerala && f.cuisine == 'kerala' ? 1.15 : 1.0) *
        (usual.contains(f.id) ? 1.3 : 1.0);
    final mains =
        d.foods
            .where(
              (f) =>
                  usable(f) &&
                  f.proteinG >= 12 &&
                  f.calories <= budget * 0.65 &&
                  !f.name.toLowerCase().contains('powder'),
            )
            .toList()
          ..sort(
            (a, b) => (b.proteinG / b.calories * kb(b)).compareTo(
              a.proteinG / a.calories * kb(a),
            ),
          );
    final plate = <(FoodItem, double)>[];
    var kcal = 0.0;
    var protein = 0.0;
    if (mains.isNotEmpty) {
      final m = mains.first;
      // A second serving when protein is far off and it still fits.
      final s =
          proteinLeft > m.proteinG * 1.8 && m.calories * 2 <= budget * 0.65
          ? 2.0
          : 1.0;
      plate.add((m, s));
      kcal += m.calories * s;
      protein += m.proteinG * s;
    }
    final carbRoom = budget - kcal;
    final sides =
        d.foods
            .where(
              (f) =>
                  usable(f) &&
                  (f.category == 'Grains & Legumes' ||
                      f.category == 'Kerala') &&
                  f.carbsG >= 15 &&
                  f.calories <= carbRoom * 0.8 &&
                  !plate.any((p) => p.$1.id == f.id),
            )
            .toList()
          ..sort(
            (a, b) => ((b.proteinG + b.fiberG) / b.calories * kb(b)).compareTo(
              (a.proteinG + a.fiberG) / a.calories * kb(a),
            ),
          );
    if (sides.isNotEmpty && carbRoom > 150) {
      plate.add((sides.first, 1));
      kcal += sides.first.calories;
      protein += sides.first.proteinG;
    }
    final veg =
        d.foods
            .where(
              (f) => f.category == 'Vegetables' && f.calories <= budget - kcal,
            )
            .toList()
          ..sort((a, b) => b.fiberG.compareTo(a.fiberG));
    if (veg.isNotEmpty) {
      plate.add((veg.first, 1));
      kcal += veg.first.calories;
      protein += veg.first.proteinG;
    }
    if (plate.isEmpty) return null;
    return CoachReply(
      [
        for (final (f, s) in plate)
          '• ${s == 1 ? '' : '${CoachFormat.d1(s)} × '}${CoachFormat.short(f.name)} '
              '(${f.servingLabel}): ${n(f.calories * s)} kcal, ${CoachFormat.d1(f.proteinG * s)} g protein',
        '',
        'Total ${n(kcal)} kcal and ${n(protein)} g protein of your ${n(budget)} kcal'
            '${given == null && proteinLeft > 0 ? ' and ${n(proteinLeft)} g protein left' : ''}.',
      ].join('\n'),
      title: '${meal.label} idea',
      topic: CoachTopic.suggest,
      foodId: plate.first.$1.id,
      stats: [
        CoachStat('kcal', n(kcal)),
        CoachStat('Protein', '${n(protein)} g'),
        CoachStat('Left after', n(math.max(0, budget - kcal))),
      ],
      actions: [
        for (final (f, s) in plate.take(2))
          CoachAction(
            CoachActionKind.logFood,
            'Log ${CoachFormat.short(f.name)}',
            foodId: f.id,
            servings: s,
            meal: meal,
          ),
      ],
      followUps: const ['High protein foods', 'Today\'s summary'],
    );
  }

  // ----------------------------------------------------------- food history

  static String? _dayKey(String q, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (RegExp(r'\b(yesterday|last night)\b').hasMatch(q)) {
      return FitStorage.dateKey(today.subtract(const Duration(days: 1)));
    }
    final ago = RegExp(r'(\d|two|three|four|five|six) days? ago').firstMatch(q);
    if (ago != null) {
      final k =
          int.tryParse(ago.group(1)!) ??
          const {'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6}[ago
              .group(1)!]!;
      return FitStorage.dateKey(today.subtract(Duration(days: k)));
    }
    const days = [
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday',
    ];
    for (var i = 0; i < 7; i++) {
      if (q.contains(days[i])) {
        var back = (today.weekday - (i + 1)) % 7;
        if (back == 0 && !q.contains('today')) back = 7;
        return FitStorage.dateKey(today.subtract(Duration(days: back)));
      }
    }
    return FitStorage.dateKey(today);
  }

  static String _dayName(String key, DateTime now) {
    final today = FitStorage.dateKey(now);
    final y = FitStorage.dateKey(DateTime(now.year, now.month, now.day - 1));
    if (key == today) return 'today';
    if (key == y) return 'yesterday';
    final p = key.split('-').map(int.parse).toList();
    const names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return 'on ${names[DateTime(p[0], p[1], p[2]).weekday - 1]}';
  }

  /// "what did I eat yesterday", "my breakfast", "food log on monday",
  /// "how many eggs did I eat this week", "calories on tuesday".
  static CoachReply? foodHistory(String q, CoachData d) {
    final count = RegExp(
      r'how (many|much) (.+?) (did|have) i (eat|eaten|had|have|ate)(?: (today|yesterday|this week|in the last 7 days|last 7 days))?',
    ).firstMatch(q);
    if (count != null) {
      final what = count.group(2)!.replaceAll(RegExp(r'^(of )?'), '').trim();
      if (RegExp(r'^(calories|kcal|protein|carbs|fat|food)$').hasMatch(what)) {
        // "how much protein did I eat yesterday" -> the day list below.
      } else {
        final week =
            (count.group(5) ?? 'this week').contains('week') ||
            (count.group(5)?.contains('7') ?? false);
        final keys = week ? d.recentLogs.keys.toList() : [_dayKey(q, d.now)!];
        final word = what.replaceAll(RegExp(r's$'), '');
        var servings = 0.0;
        var times = 0;
        var kcal = 0.0;
        for (final k in keys) {
          for (final l in d.recentLogs[k] ?? const <FoodLogEntry>[]) {
            if (!l.foodName.toLowerCase().contains(word)) continue;
            final per = CoachAmount.piecesPerServing(l.servingLabel);
            servings += per == null ? l.servings : l.servings * per;
            times++;
            kcal += l.calories;
          }
        }
        final period = week
            ? 'in the last 7 days'
            : _dayName(keys.first, d.now);
        return CoachReply(
          times == 0
              ? 'No $what logged $period.'
              : 'About ${CoachFormat.d1(servings)} $what $period, logged $times '
                    'time${times == 1 ? '' : 's'}: ${n(kcal)} kcal in total.',
          title: 'Food history',
          followUps: const ['What did I eat yesterday?', 'This week'],
        );
      }
    }
    final asks = RegExp(
      r'what (did|have) i (eat|eaten|had|ate)|what i (ate|had)|my (food|meals?|breakfast|lunch|dinner|snacks?)\b(?! idea| plan)|'
      r'food (log|diary|history)|meals? (log|history)|show (my )?(meals|food|log)|'
      r'(calories|kcal|protein) (on|for) (monday|tuesday|wednesday|thursday|friday|saturday|sunday)|(ate|eaten|had|eat) (yesterday|on )|'
      r'how (much|many) (calories|kcal|protein|carbs|fat) did i (eat|have|get)',
    ).hasMatch(q);
    if (!asks) return null;
    final key = _dayKey(q, d.now)!;
    final meal = _mealIn(q);
    final logs =
        (d.recentLogs[key] ?? const <FoodLogEntry>[])
            .where((l) => meal == null || l.mealSlot == meal)
            .toList()
          ..sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
    final day = _dayName(key, d.now);
    final scope = meal == null ? '' : ' for ${meal.label.toLowerCase()}';
    if (logs.isEmpty) {
      return CoachReply(
        'Nothing logged$scope $day.',
        title: 'Food log',
        actions: const [CoachAction(CoachActionKind.openFood, 'Log food')],
      );
    }
    // Each meal with its total, then every food with the time it was
    // logged and its calories, protein, carbs, fat and fibre.
    final foodsById = {for (final f in d.foods) f.id: f};
    final lines = <String>[];
    for (final slot in MealSlot.values) {
      final items = logs.where((l) => l.mealSlot == slot).toList();
      if (items.isEmpty) continue;
      final sum = items.fold<double>(0, (a, l) => a + l.calories);
      if (lines.isNotEmpty) lines.add('');
      lines.add('${slot.label}: ${n(sum)} kcal');
      for (final l in items) {
        final amount = (l.servings - 1).abs() < 0.05
            ? ''
            : ' ×${CoachFormat.d1(l.servings)}';
        lines.add(
          '• ${CoachRecords.time(l.loggedAt)}  ${CoachFormat.short(l.foodName)}$amount: '
          '${n(l.calories)} kcal, P ${CoachFormat.d1(l.proteinG)} g, C ${n(l.carbsG)} g, '
          'F ${n(l.fatG)} g, fibre ${CoachFormat.d1(CoachRecords.fibreOf(l, foodsById))} g',
        );
      }
    }
    final fibreTotal = logs.fold<double>(
      0,
      (a, l) => a + CoachRecords.fibreOf(l, foodsById),
    );
    final kcal = logs.fold<double>(0, (a, l) => a + l.calories);
    final protein = logs.fold<double>(0, (a, l) => a + l.proteinG);
    final carbs = logs.fold<double>(0, (a, l) => a + l.carbsG);
    final fat = logs.fold<double>(0, (a, l) => a + l.fatG);
    return CoachReply(
      lines.join('\n'),
      title: 'What you ate$scope $day',
      stats: [
        CoachStat('kcal', n(kcal)),
        CoachStat('Protein', '${n(protein)} g'),
        CoachStat('Carbs', '${n(carbs)} g'),
        CoachStat('Fat', '${n(fat)} g'),
        CoachStat('Fibre', '${CoachFormat.d1(fibreTotal)} g'),
      ],
      followUps: [
        if (day == 'today')
          'What did I eat yesterday?'
        else
          'What did I eat today?',
        'This week',
      ],
    );
  }

  // ------------------------------------------------------------ calculators

  /// "1rm 80 x 5", "one rep max 100 kg for 3 reps", "max for 60kg 8 reps".
  static CoachReply? oneRepMax(String q) {
    if (!RegExp(r'\b(1 ?rm|one ?rep ?max|rep max|max lift|my max)\b')
        .hasMatch(q)) {
      return null;
    }
    final m = RegExp(
      r'(\d+(?:\.\d+)?)\s*(?:kg|kgs)?\s*(?:x|×|\*|for|by)\s*(\d+)\s*(?:reps?)?',
    ).firstMatch(q);
    if (m == null) {
      return const CoachReply(
        'Tell me a weight and reps, like "1RM 80 kg x 5", and I will estimate your one-rep max.',
        title: 'One-rep max',
      );
    }
    final w = double.parse(m.group(1)!);
    final r = int.parse(m.group(2)!);
    if (w <= 0 || r <= 0 || r > 20) {
      return const CoachReply(
        'Use 1 to 20 reps for a fair estimate (fewer reps is more accurate).',
        title: 'One-rep max',
      );
    }
    final epley = r == 1 ? w : w * (1 + r / 30);
    final brzycki = r == 1 ? w : w * 36 / (37 - r);
    final orm = (epley + brzycki) / 2;
    String at(double p) => CoachFormat.d1((orm * p / 2.5).round() * 2.5);
    return CoachReply(
      '${CoachFormat.d1(w)} kg × $r reps puts your one-rep max near ${CoachFormat.d1(orm)} kg.\n'
      '• Strength (3 to 5 reps): ${at(0.85)} kg\n'
      '• Muscle (8 to 12 reps): ${at(0.72)} kg\n'
      '• Endurance (15+ reps): ${at(0.6)} kg\n'
      'An estimate: test a true max only with a spotter and a good warm-up.',
      title: 'One-rep max',
      stats: [
        CoachStat('1RM', '${CoachFormat.d1(orm)} kg'),
        CoachStat('85%', '${at(0.85)} kg'),
        CoachStat('70%', '${at(0.7)} kg'),
      ],
      followUps: const ['My best lifts', 'What should I train today?'],
    );
  }

  static const _mets = <String, (String, double)>{
    'brisk walk': ('brisk walking', 4.3),
    'walk': ('walking', 3.5),
    'jog': ('jogging', 7.0),
    'run': ('running', 9.0),
    'sprint': ('sprinting', 12.0),
    'cycl': ('cycling', 7.5),
    'bike': ('cycling', 7.5),
    'swim': ('swimming', 7.0),
    'skip': ('skipping rope', 11.0),
    'jump rope': ('skipping rope', 11.0),
    'football': ('football', 7.0),
    'soccer': ('football', 7.0),
    'cricket': ('cricket', 4.8),
    'badminton': ('badminton', 5.5),
    'tennis': ('tennis', 7.3),
    'basketball': ('basketball', 6.5),
    'volleyball': ('volleyball', 4.0),
    'yoga': ('yoga', 2.5),
    'hiit': ('HIIT', 8.0),
    'weight': ('weight training', 5.0),
    'lifting': ('weight training', 5.0),
    'gym': ('weight training', 5.0),
    'strength': ('weight training', 5.0),
    'danc': ('dancing', 5.0),
    'zumba': ('zumba', 6.5),
    'stair': ('climbing stairs', 8.0),
    'trek': ('hiking', 6.0),
    'hik': ('hiking', 6.0),
    'clean': ('house cleaning', 3.3),
    'garden': ('gardening', 3.8),
    'plank': ('core work', 3.8),
    'stretch': ('stretching', 2.3),
  };

  static double _weight(CoachData d) => d.weightKg ?? 70;

  static (String, double)? _activity(String q) {
    for (final e in _mets.entries) {
      if (q.contains(e.key)) return e.value;
    }
    return null;
  }

  static double? _minutes(String q) {
    final h = RegExp(r'(\d+(?:\.\d+)?)\s*(?:hours?|hrs?|h)\b').firstMatch(q);
    final m = RegExp(r'(\d+)\s*(?:minutes?|mins?|m)\b').firstMatch(q);
    var total = 0.0;
    if (h != null) total += double.parse(h.group(1)!) * 60;
    if (m != null) total += double.parse(m.group(1)!);
    if (total == 0 && RegExp(r'\b(an|one|1) hour\b').hasMatch(q)) total = 60;
    if (total == 0 && q.contains('half an hour')) total = 30;
    return total == 0 ? null : total;
  }

  /// "calories burned in 30 min running", "how long to walk off a porotta",
  /// "steps to burn 300 kcal", "calories in 10000 steps".
  static CoachReply? burn(String q, CoachData d) {
    final w = _weight(d);
    // Steps.
    final stepsBurn = RegExp(r'(\d[\d,]*)\s*steps').firstMatch(q);
    if (stepsBurn != null && RegExp(r'calorie|kcal|burn').hasMatch(q)) {
      final steps = int.parse(stepsBurn.group(1)!.replaceAll(',', ''));
      final kcal = steps * 0.04 * w / 70;
      return CoachReply(
        '${n(steps)} steps burn about ${n(kcal)} kcal for you (${n(w)} kg), '
        'roughly ${CoachFormat.d1(steps / 1300)} km of walking.',
        title: 'Steps and calories',
        stats: [
          CoachStat('kcal', n(kcal)),
          CoachStat('km', CoachFormat.d1(steps / 1300)),
        ],
        followUps: const ['Steps today', 'Calories burned in 30 min running'],
      );
    }
    final stepsFor =
        RegExp(r'steps? (?:to|do i need to|needed to|for) burn (\d+)')
            .firstMatch(q) ??
        RegExp(r'how many steps .*?(\d{2,4})\s*(?:kcal|cal)').firstMatch(q);
    if (stepsFor != null) {
      final kcal = double.parse(stepsFor.group(1)!);
      final steps = kcal / (0.04 * w / 70);
      return CoachReply(
        'About ${n((steps / 100).round() * 100)} steps burn ${n(kcal)} kcal for you, '
        'around ${n(steps / 110)} minutes of brisk walking.',
        title: 'Steps to burn ${n(kcal)} kcal',
        followUps: const ['Steps today'],
      );
    }
    // Burning off a food.
    final off =
        RegExp(r'(?:burn|walk|run|work) off (.+)$').firstMatch(q) ??
        RegExp(
          r'how (?:long|much|many minutes?) .*?(?:to burn|to walk off|to run off)\s+(.+)$',
        ).firstMatch(q);
    if (off != null) {
      final text = off.group(1)!.replaceAll('?', '').trim();
      final kcalAsked = RegExp(r'^(\d+)\s*(kcal|cal|calories)')
          .firstMatch(text);
      double kcal;
      String label;
      if (kcalAsked != null) {
        kcal = double.parse(kcalAsked.group(1)!);
        label = '${n(kcal)} kcal';
      } else {
        final amount = CoachAmount.parse(text);
        final f = findFood(amount?.rest ?? text, d);
        if (f == null) return null;
        final s = amount?.servingsOf(f) ?? 1;
        kcal = f.calories * s;
        label =
            '${amount == null ? '' : '${CoachFormat.d1(amount.value)} '}${CoachFormat.short(f.name)} (${n(kcal)} kcal)';
      }
      int mins(double met) => (kcal / (met * w / 60)).round();
      return CoachReply(
        'To burn off $label at ${n(w)} kg:\n'
        '• Walking: ${mins(3.5)} min\n'
        '• Brisk walking: ${mins(4.3)} min\n'
        '• Cycling: ${mins(7.5)} min\n'
        '• Running: ${mins(9)} min\n'
        'Easier: a smaller portion saves the same calories.',
        title: 'Burn it off',
        stats: [
          CoachStat('Walk', '${mins(3.5)} min'),
          CoachStat('Run', '${mins(9)} min'),
        ],
        followUps: const ['Steps today', 'Low calorie snacks'],
      );
    }
    // An activity for a time, or time for calories.
    final act = _activity(q);
    final burnWords = RegExp(r'burn|calorie|kcal').hasMatch(q);
    if (act == null || !burnWords) return null;
    final target = RegExp(r'(?:burn|lose)\s+(\d{2,4})\s*(?:kcal|cal|calories)?')
        .firstMatch(q);
    if (target != null &&
        RegExp(r'how long|how many minutes|how much time').hasMatch(q)) {
      final kcal = double.parse(target.group(1)!);
      final mins = kcal / (act.$2 * w / 60);
      return CoachReply(
        'About ${n(mins)} minutes of ${act.$1} burns ${n(kcal)} kcal at ${n(w)} kg.',
        title: 'Time to burn ${n(kcal)} kcal',
        followUps: const ['Calories burned in 30 min walking'],
      );
    }
    final mins = _minutes(q) ?? 30;
    final kcal = act.$2 * w * mins / 60;
    return CoachReply(
      '${n(mins)} min of ${act.$1} burns about ${n(kcal)} kcal at ${n(w)} kg '
      '(MET ${CoachFormat.d1(act.$2)}). Harder effort burns more; a watch with heart rate is closer.',
      title: 'Calories burned',
      stats: [
        CoachStat('kcal', n(kcal)),
        CoachStat('Minutes', n(mins)),
        CoachStat('Per hour', n(act.$2 * w)),
      ],
      followUps: const ['Burn off a porotta', 'Steps to burn 300 kcal'],
    );
  }

  /// "75 kg in lbs", "165 lb to kg", "5 ft 7 in cm", "170 cm in feet",
  /// "5 km in miles".
  static CoachReply? convert(String q) {
    if (!RegExp(r'\b(in|to|into)\b').hasMatch(q) && !q.startsWith('convert')) {
      return null;
    }
    final s = q.replaceFirst(RegExp(r'^convert\s+'), '');
    final kg = RegExp(
      r'^(\d+(?:\.\d+)?)\s*(kg|kgs|kilos?)\s+(?:in|to|into)\s+(lbs?|pounds)',
    ).firstMatch(s);
    if (kg != null) {
      final v = double.parse(kg.group(1)!);
      return CoachReply(
        '${CoachFormat.d1(v)} kg = ${CoachFormat.d1(v / 0.45359237)} lb.',
        title: 'Convert',
      );
    }
    final lb = RegExp(
      r'^(\d+(?:\.\d+)?)\s*(lbs?|pounds)\s+(?:in|to|into)\s+(kg|kgs|kilos?)',
    ).firstMatch(s);
    if (lb != null) {
      final v = double.parse(lb.group(1)!);
      return CoachReply(
        '${CoachFormat.d1(v)} lb = ${CoachFormat.d1(v * 0.45359237)} kg.',
        title: 'Convert',
      );
    }
    final ft = RegExp(
      r"^(\d)\s*(?:ft|feet|foot|')\s*(\d{1,2})?\s*(?:in|inch|inches|\x22)?\s+(?:in|to|into)\s+(cm|centimet)",
    ).firstMatch(s);
    if (ft != null) {
      final cm =
          int.parse(ft.group(1)!) * 30.48 +
          int.parse(ft.group(2) ?? '0') * 2.54;
      return CoachReply(
        '${ft.group(1)} ft ${ft.group(2) ?? 0} in = ${n(cm)} cm.',
        title: 'Convert',
      );
    }
    final cm = RegExp(
      r'^(\d+(?:\.\d+)?)\s*(cm|centimet\w*)\s+(?:in|to|into)\s+(ft|feet|inches|foot)',
    ).firstMatch(s);
    if (cm != null) {
      final inches = double.parse(cm.group(1)!) / 2.54;
      return CoachReply(
        '${cm.group(1)} cm = ${inches ~/ 12} ft ${n(inches % 12)} in.',
        title: 'Convert',
      );
    }
    final km = RegExp(
      r'^(\d+(?:\.\d+)?)\s*(km|kms|kilomet\w*)\s+(?:in|to|into)\s+(miles?|mi)',
    ).firstMatch(s);
    if (km != null) {
      final v = double.parse(km.group(1)!);
      return CoachReply(
        '${CoachFormat.d1(v)} km = ${CoachFormat.d1(v * 0.621371)} miles.',
        title: 'Convert',
      );
    }
    final mi = RegExp(
      r'^(\d+(?:\.\d+)?)\s*(miles?|mi)\s+(?:in|to|into)\s+(km|kilomet\w*)',
    ).firstMatch(s);
    if (mi != null) {
      final v = double.parse(mi.group(1)!);
      return CoachReply(
        '${CoachFormat.d1(v)} miles = ${CoachFormat.d1(v / 0.621371)} km.',
        title: 'Convert',
      );
    }
    return null;
  }

  /// "bmi for 80 kg 175 cm", "bmi 80 175".
  static CoachReply? bmiFor(String q) {
    final m = RegExp(
      r'\bbmi\b.*?(\d{2,3}(?:\.\d+)?)\s*(?:kg|kgs)?.*?(\d{3}(?:\.\d+)?)\s*(?:cm)?',
    ).firstMatch(q);
    if (m == null) return null;
    var w = double.parse(m.group(1)!);
    var h = double.parse(m.group(2)!);
    if (w > h) (w, h) = (h, w);
    if (w < 25 || w > 300 || h < 100 || h > 250) return null;
    final bmi = w / math.pow(h / 100, 2);
    final band = bmi < 18.5
        ? 'underweight'
        : bmi < 23
        ? 'healthy for South Asians'
        : bmi < 27.5
        ? 'above the healthy range for South Asians'
        : 'in the obese range for South Asians';
    final low = 18.5 * math.pow(h / 100, 2);
    final high = 22.9 * math.pow(h / 100, 2);
    return CoachReply(
      'BMI ${bmi.toStringAsFixed(1)} at ${CoachFormat.d1(w)} kg and ${n(h)} cm: $band. '
      'The healthy range at that height is ${n(low)} to ${n(high)} kg (Asian cut-offs).',
      title: 'BMI',
      stats: [
        CoachStat('BMI', bmi.toStringAsFixed(1)),
        CoachStat('Healthy', '${n(low)}–${n(high)} kg'),
      ],
      followUps: const ['My BMI and calories'],
    );
  }

  // -------------------------------------------------------------- exercises

  static const _muscles = <String, (MuscleGroup?, String?)>{
    'bicep': (MuscleGroup.arms, r'curl'),
    'tricep': (
      MuscleGroup.arms,
      r'tricep|push ?down|skull|dip|kickback|close[- ]grip|extension',
    ),
    'forearm': (null, r'wrist|forearm|farmer|reverse curl'),
    'arm': (MuscleGroup.arms, null),
    'chest': (MuscleGroup.chest, null),
    'pec': (MuscleGroup.chest, null),
    'back': (MuscleGroup.back, null),
    'lat': (MuscleGroup.back, r'pull|row|lat'),
    'trap': (null, r'shrug|upright row|farmer'),
    'shoulder': (MuscleGroup.shoulders, null),
    'delt': (MuscleGroup.shoulders, null),
    'glute': (
      null,
      r'glute|hip thrust|bridge|kickback|lunge|squat|step[- ]up|deadlift',
    ),
    'butt': (null, r'glute|hip thrust|bridge|lunge|squat'),
    'hamstring': (
      null,
      r'hamstring|leg curl|romanian|stiff|good morning|deadlift|nordic',
    ),
    'quad': (null, r'squat|leg press|leg extension|lunge|step[- ]up|split'),
    'calf': (null, r'calf|calves'),
    'calves': (null, r'calf|calves'),
    'leg': (MuscleGroup.legs, null),
    'abs': (MuscleGroup.core, null),
    'ab ': (MuscleGroup.core, null),
    'core': (MuscleGroup.core, null),
    'oblique': (MuscleGroup.core, r'oblique|twist|side|russian|wood'),
    'stomach': (MuscleGroup.core, null),
    'belly': (MuscleGroup.core, null),
    'full body': (MuscleGroup.fullBody, null),
    'whole body': (MuscleGroup.fullBody, null),
  };

  /// The signature moves for a muscle, listed before other matches.
  static const _primary = <String, String>{
    'glute': r'hip thrust|glute bridge|glute',
    'butt': r'hip thrust|glute bridge|glute',
    'hamstring': r'leg curl|romanian',
    'quad': r'squat|leg press|leg extension',
    'calf': r'calf',
    'calves': r'calf',
    'trap': r'shrug',
    'lat': r'pulldown|pullup|chin|row',
    'forearm': r'wrist|farmer',
  };

  static const _equipment = <String, String>{
    'dumbbell': 'dumbbell',
    'db ': 'dumbbell',
    'barbell': 'barbell',
    'kettlebell': 'kettlebell',
    'cable': 'cable',
    'machine': 'machine',
    'band': 'bands',
    'ez bar': 'ez',
    'medicine ball': 'medicine ball',
  };

  static bool _bodyweight(String q) => RegExp(
    r'\b(home|no equipment|without equipment|bodyweight|body weight|no gym|calisthenics)\b',
  ).hasMatch(q);

  static List<Exercise> _matching(
    List<Exercise> all, {
    MuscleGroup? group,
    String? namePattern,
    String? equipment,
    bool bodyweight = false,
  }) {
    final re = namePattern == null ? null : RegExp(namePattern);
    return all.where((e) {
      final name = e.name.toLowerCase();
      final eq = e.equipment.toLowerCase();
      if (group != null && e.muscleGroup != group) return false;
      if (re != null && !re.hasMatch(name)) return false;
      if (equipment != null && !eq.contains(equipment)) return false;
      if (bodyweight &&
          !(eq.contains('body') ||
              eq == 'none' ||
              e.category == WorkoutCategory.home)) {
        return false;
      }
      return e.category != WorkoutCategory.warmup &&
          e.category != WorkoutCategory.cooldown;
    }).toList();
  }

  static int _levelRank(Exercise e, String q) {
    final wantsEasy = q.contains('beginner') || q.contains('easy');
    final wantsHard = q.contains('advanced') || q.contains('hard');
    final r = e.difficulty.index;
    if (wantsEasy) return r;
    if (wantsHard) return -r;
    return (r - 1).abs();
  }

  /// "biceps exercises", "chest workout with dumbbells", "home leg
  /// exercises", "best exercise for glutes", "back exercises for beginners".
  static CoachReply? exerciseFinder(String q, CoachData d) {
    if (d.exercises.isEmpty) return null;
    final asks =
        RegExp(
          r'\b(exercises?|workouts?|moves|training|routine|what to do|best way to train)\b',
        ).hasMatch(q) ||
        RegExp(r'^(train|build|grow|strengthen|tone)\b').hasMatch(q);
    if (!asks) return null;
    if (RegExp(r'how (to|do i)|what should i train|today|rain|monsoon|mazha')
        .hasMatch(q)) {
      return null;
    }
    (MuscleGroup?, String?)? muscle;
    var muscleWord = '';
    for (final e in _muscles.entries) {
      if (' $q '.contains(e.key)) {
        muscle = e.value;
        muscleWord = e.key.trim();
        break;
      }
    }
    String? equipment;
    for (final e in _equipment.entries) {
      if ('$q '.contains(e.key)) {
        equipment = e.value;
        break;
      }
    }
    final bodyweight = _bodyweight(q);
    if (muscle == null && equipment == null && !bodyweight) return null;
    var list = _matching(
      d.exercises,
      group: muscle?.$1,
      namePattern: muscle?.$2,
      equipment: equipment,
      bodyweight: bodyweight,
    );
    if (list.isEmpty && equipment != null) {
      list = _matching(d.exercises, group: muscle?.$1, namePattern: muscle?.$2);
    }
    if (list.isEmpty) return null;
    // Well-known lifts first; a level asked for comes before the rest.
    final level = RegExp(r'beginner|easy|advanced|hard').hasMatch(q);
    final primary = _primary[muscleWord] == null
        ? null
        : RegExp(_primary[muscleWord]!);
    list.sort((a, b) {
      if (level) {
        final l = _levelRank(a, q).compareTo(_levelRank(b, q));
        if (l != 0) return l;
      }
      return (familiarity(a) -
              (primary?.hasMatch(a.name.toLowerCase()) ?? false ? 300 : 0))
          .compareTo(
            familiarity(b) -
                (primary?.hasMatch(b.name.toLowerCase()) ?? false ? 300 : 0),
          );
    });
    final seen = <String>{};
    final top = <Exercise>[];
    for (final e in list) {
      final key = e.name
          .toLowerCase()
          .replaceAll(
            RegExp(r'\b(dumbbell|barbell|cable|machine|seated|standing)\b'),
            '',
          )
          .trim();
      if (seen.add(key)) top.add(e);
      if (top.length == 5) break;
    }
    final kit = equipment == null
        ? null
        : equipment == 'ez'
        ? 'EZ bar'
        : '${equipment[0].toUpperCase()}${equipment.substring(1)}';
    final label = muscleWord.isEmpty && !bodyweight && kit != null
        ? kit
        : [
            if (bodyweight) 'Home',
            if (muscleWord.isNotEmpty)
              '${muscleWord[0].toUpperCase()}${muscleWord.substring(1)}${muscleWord.endsWith('s') ? '' : (muscleWord == 'core' || muscleWord == 'back' || muscleWord == 'chest' || muscleWord.contains('body') ? '' : 's')}',
            if (kit != null) 'with ${kit.toLowerCase()}',
          ].join(' ');
    return CoachReply(
      [
        for (final e in top)
          '• ${e.name} (${e.equipment}): ${e.defaultSets} × ${e.defaultReps}',
        '',
        'Pick 2 or 3, 3 sets each, twice a week. Add weight or reps when the last set feels easy.',
      ].join('\n'),
      title: '$label exercises'.trim(),
      topic: CoachTopic.exercise,
      exerciseId: top.first.id,
      actions: const [
        CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
      ],
      followUps: [
        'How to do ${top.first.name}',
        if (top.length > 1) 'Alternative to ${top[1].name}',
      ],
    );
  }

  /// "alternative to bench press", "substitute for squats at home",
  /// "instead of lat pulldown".
  static CoachReply? alternatives(String q, CoachData d) {
    final m = RegExp(
      r'(?:alternatives?|substitutes?|replacements?|swap|instead)\s+(?:to|for|of)?\s*(?:an? |the )?(.+?)(?:\s+(?:at home|without .*|with .*))?\??$',
    ).firstMatch(q);
    if (m == null || d.exercises.isEmpty) return null;
    final ex = findExercise(m.group(1)!.trim(), d);
    if (ex == null) return null;
    final bodyweight = _bodyweight(q);
    String? equipment;
    for (final e in _equipment.entries) {
      if (q.contains(e.key)) equipment = e.value;
    }
    // Same muscle, and the same movement when the name says it.
    final move = RegExp(
      r'press|row|curl|squat|deadlift|pull|fly|raise|lunge|extension|dip|crunch|push',
    ).firstMatch(ex.name.toLowerCase())?.group(0);
    var list = _matching(
      d.exercises,
      group: ex.muscleGroup,
      equipment: equipment,
      bodyweight: bodyweight,
    ).where((e) => e.id != ex.id).toList();
    if (move != null) {
      final same = list
          .where((e) => e.name.toLowerCase().contains(move))
          .toList();
      if (same.length >= 3) list = same;
    }
    list.sort((a, b) {
      final differentKit = (a.equipment == ex.equipment ? 1 : 0).compareTo(
        b.equipment == ex.equipment ? 1 : 0,
      );
      if (differentKit != 0) return differentKit;
      return familiarity(a).compareTo(familiarity(b));
    });
    if (list.isEmpty) return null;
    final top = list.take(5).toList();
    return CoachReply(
      [
        for (final e in top) '• ${e.name} (${e.equipment})',
        '',
        'Same muscle (${ex.muscleGroup.label.toLowerCase()}), different kit. Keep the same sets and reps.',
      ].join('\n'),
      title: 'Instead of ${ex.name}',
      topic: CoachTopic.exercise,
      exerciseId: top.first.id,
      actions: const [
        CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
      ],
      followUps: ['How to do ${top.first.name}'],
    );
  }

  /// "last time I did bench press", "my squat progress", "best deadlift".
  static CoachReply? exerciseHistory(String q, CoachData d) {
    final m =
        RegExp(
          r'(?:last time i (?:did|trained|lifted)|my (?:best|max|pr|progress (?:on|in|for))|(?:best|heaviest|max) (?:on |in |for )?(?:my )?)\s*(.+?)\??$',
        ).firstMatch(q) ??
        RegExp(r'^(?:my\s+)?(.+?)\s+(?:progress|history|pr|best)\??$')
            .firstMatch(q);
    if (m == null || d.exercises.isEmpty) return null;
    final name = m
        .group(1)!
        .replaceAll(RegExp(r'\b(lift|lifts|exercise)\b'), '')
        .trim();
    if (name.length < 3 ||
        RegExp(r'^(weight|workout|steps|sleep|day|week)').hasMatch(name)) {
      return null;
    }
    final ex = findExercise(name, d);
    if (ex == null) return null;
    final sessions = d.sessions
        .where(
          (s) => s.setLogs.any((l) => l.exerciseId == ex.id && l.completed),
        )
        .toList();
    if (sessions.isEmpty) {
      return CoachReply(
        'No sets of ${ex.name} logged yet. Add it to a routine and log the kg and reps.',
        title: ex.name,
        exerciseId: ex.id,
        topic: CoachTopic.exercise,
        actions: const [
          CoachAction(CoachActionKind.openWorkouts, 'Open workouts'),
        ],
      );
    }
    double est(WorkoutSetLog l) => (l.weightKg ?? 0) * (1 + l.reps / 30);
    WorkoutSetLog? best;
    for (final s in sessions) {
      for (final l in s.setLogs) {
        if (l.exerciseId != ex.id || !l.completed) continue;
        if (best == null || est(l) > est(best)) best = l;
      }
    }
    final last = sessions.last;
    final lastSets = last.setLogs
        .where((l) => l.exerciseId == ex.id && l.completed)
        .toList();
    final firstBest = sessions.first.setLogs
        .where((l) => l.exerciseId == ex.id && l.completed)
        .map(est)
        .fold<double>(0, math.max);
    final lastBest = lastSets.map(est).fold<double>(0, math.max);
    // Calendar days, so last night's session is "yesterday".
    DateTime day(DateTime t) => DateTime(t.year, t.month, t.day);
    final days = day(d.now).difference(day(last.startedAt)).inDays;
    final when = days == 0
        ? 'today'
        : days == 1
        ? 'yesterday'
        : '$days days ago';
    String set(WorkoutSetLog l) => l.weightKg == null || l.weightKg == 0
        ? '${l.reps} reps'
        : '${CoachFormat.d1(l.weightKg!)} kg × ${l.reps}';
    final change = sessions.length > 1 && firstBest > 0
        ? (lastBest - firstBest) / firstBest * 100
        : null;
    return CoachReply(
      [
        'Last done $when: ${_grouped(lastSets.map(set).toList())}.',
        if (best != null)
          'Best set: ${set(best)}${best.weightKg != null && best.weightKg! > 0 ? ' (about ${CoachFormat.d1(est(best))} kg one-rep max)' : ''}.',
        if (change != null)
          'Across ${sessions.length} sessions your estimated max is ${change >= 0 ? 'up' : 'down'} ${change.abs().toStringAsFixed(0)}%.',
      ].join('\n'),
      title: ex.name,
      topic: CoachTopic.exercise,
      exerciseId: ex.id,
      stats: [
        CoachStat('Sessions', '${sessions.length}'),
        if (best != null) CoachStat('Best', set(best)),
      ],
      followUps: ['How to do ${ex.name}', 'My best lifts'],
    );
  }

  /// Repeated sets once: "4 sets of 60 kg × 8, 62.5 kg × 6".
  static String _grouped(List<String> sets) {
    final out = <String>[];
    var i = 0;
    while (i < sets.length) {
      var j = i;
      while (j < sets.length && sets[j] == sets[i]) {
        j++;
      }
      final count = j - i;
      out.add(count == 1 ? sets[i] : '$count sets of ${sets[i]}');
      i = j;
    }
    return out.join(', ');
  }

  // ----------------------------------------------------------------- weight

  /// "weight trend", "how much weight have I lost", "am I losing weight".
  static CoachReply? weightTrend(String q, CoachData d) {
    final asks = RegExp(
      r'weight (trend|progress|history|change|graph|chart)|how much (weight )?(have i|did i) (lost|lose|gained|gain)|'
      r'am i (losing|gaining)|(lost|gained) (any )?weight|weight (going|this month|this week)',
    ).hasMatch(q);
    if (!asks) return null;
    final w = d.weights;
    if (w.length < 2) {
      return const CoachReply(
        'I need at least two weigh-ins to see a trend. Weigh yourself in the morning, '
        'after the toilet, 2 or 3 times a week.',
        title: 'Weight trend',
        actions: [CoachAction(CoachActionKind.openProgress, 'Open progress')],
      );
    }
    final first = w.first;
    final last = w.last;
    final days = math.max(
      1,
      last.recordedAt.difference(first.recordedAt).inDays,
    );
    final change = last.weightKg - first.weightKg;
    final perWeek = change / days * 7;
    // Last 4 weeks, when there is enough data.
    final monthAgo = last.recordedAt.subtract(const Duration(days: 28));
    final recent = w.where((e) => !e.recordedAt.isBefore(monthAgo)).toList();
    final recentChange = recent.length >= 2
        ? recent.last.weightKg - recent.first.weightKg
        : null;
    final goal = d.goalWeightKg;
    final toGo = goal == null ? null : goal - last.weightKg;
    final eta =
        toGo != null &&
            perWeek != 0 &&
            toGo.sign == perWeek.sign &&
            toGo.abs() > 0.3
        ? (toGo / perWeek).abs().ceil()
        : null;
    String signed(double v) =>
        '${v >= 0 ? '+' : '−'}${v.abs().toStringAsFixed(1)}';
    return CoachReply(
      [
        '${signed(change)} kg in $days days (${CoachFormat.d1(first.weightKg)} → ${CoachFormat.d1(last.weightKg)} kg), '
            'about ${signed(perWeek)} kg a week.',
        if (recentChange != null && recent.length < w.length)
          'Last 4 weeks: ${signed(recentChange)} kg.',
        if (toGo != null && toGo.abs() > 0.3)
          eta != null
              ? 'At this pace you reach ${CoachFormat.d1(goal!)} kg in about $eta weeks.'
              : 'You are moving away from your ${CoachFormat.d1(goal!)} kg goal; check your calories.',
        if (perWeek.abs() > 1.2) 'That is fast: over 1 kg a week usually costs muscle. Eat a little more.',
      ].join('\n'),
      title: 'Weight trend',
      stats: [
        CoachStat('Change', '${signed(change)} kg'),
        CoachStat('Per week', '${signed(perWeek)} kg'),
        if (eta != null) CoachStat('Weeks to goal', '$eta'),
      ],
      actions: const [
        CoachAction(CoachActionKind.openProgress, 'Open progress'),
      ],
      followUps: const ['How long to my goal?', 'My BMI and calories'],
    );
  }

  // ------------------------------------------------------------- fallbacks

  /// Questions close to [q], for "did you mean". Uses word overlap with
  /// the starter questions and the knowledge base's titles.
  static List<String> closest(
    String q,
    List<String> candidates, {
    int take = 3,
  }) {
    final words = q
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length > 2)
        .toSet();
    if (words.isEmpty) return const [];
    final scored = <(String, double)>[];
    for (final c in candidates) {
      final cw = c
          .toLowerCase()
          .split(RegExp(r'[^a-z0-9]+'))
          .where((w) => w.length > 2)
          .toSet();
      var s = 0.0;
      for (final w in words) {
        for (final x in cw) {
          if (w == x) {
            s += 1;
          } else if (w.length >= 5 &&
              x.length >= 5 &&
              CoachLanguage.distance(w, x) <= 1) {
            s += 0.7;
          } else if (x.startsWith(w) || w.startsWith(x)) {
            s += 0.4;
          }
        }
      }
      if (s > 0) scored.add((c, s));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(take).map((e) => e.$1).toList();
  }
}
