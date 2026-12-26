import 'dart:math' as math;

import '../models/fitness_models.dart';

enum FoodMatchTier {
  exact(0),
  prefix(1),
  contains(2),
  fuzzy(3);

  const FoodMatchTier(this.rank);
  final int rank;
}

class FoodMatchResult {
  const FoodMatchResult({
    required this.food,
    required this.tier,
    this.distance = 0,
    this.matchedAlias,
  });

  final FoodItem food;
  final FoodMatchTier tier;
  final int distance;
  final String? matchedAlias;
}

/// Normalizes Manglish and English spellings to a canonical phonetic form:
/// 1) lowercase & strip spaces/punctuation
/// 2) map digraphs & doubled vowels (`ee->i`, `oo->u`, `aa->a`, `th->t`, `dh->d`, `ph->f`, `w->v`, `zh->l`, `z->l`)
/// 3) collapse doubled letters (`pazhamppori` == `pazhampori`, `putt` == `puttu` prefixes)
String normalizeManglish(String input) {
  var s = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (s.isEmpty) return '';

  s = s
      .replaceAll('ee', 'i')
      .replaceAll('oo', 'u')
      .replaceAll('aa', 'a')
      .replaceAll('th', 't')
      .replaceAll('dh', 'd')
      .replaceAll('ph', 'f')
      .replaceAll('zh', 'l')
      .replaceAll('z', 'l')
      .replaceAll('w', 'v');

  // Collapse remaining consecutive identical letters.
  s = s.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m.group(1)!);
  return s;
}

int levenshteinDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;

  var prev = List<int>.generate(b.length + 1, (i) => i);
  var curr = List<int>.filled(b.length + 1, 0);

  for (var i = 0; i < a.length; i++) {
    curr[0] = i + 1;
    final ca = a.codeUnitAt(i);
    for (var j = 0; j < b.length; j++) {
      final cost = ca == b.codeUnitAt(j) ? 0 : 1;
      curr[j + 1] = math.min(
        math.min(curr[j] + 1, prev[j + 1] + 1),
        prev[j] + cost,
      );
    }
    final tmp = prev;
    prev = curr;
    curr = tmp;
  }
  return prev[b.length];
}

int maxFuzzyDistanceForLength(int normalizedLen) {
  if (normalizedLen >= 7) return 2;
  if (normalizedLen >= 4) return 1;
  return 0;
}

FoodMatchResult? matchFood(FoodItem food, String query) {
  final rawQ = query.trim().toLowerCase();
  final normQ = normalizeManglish(query);
  if (rawQ.isEmpty) {
    return FoodMatchResult(food: food, tier: FoodMatchTier.exact);
  }
  if (normQ.isEmpty) return null;

  final normName = normalizeManglish(food.name);
  final nameTokens = food.name
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((t) => t.isNotEmpty)
      .map(normalizeManglish)
      .where((t) => t.isNotEmpty)
      .toList();

  // 1) Exact match (canonical name or alias)
  if (normName == normQ || nameTokens.contains(normQ)) {
    return FoodMatchResult(food: food, tier: FoodMatchTier.exact);
  }
  for (final alias in food.aliases) {
    final normAlias = normalizeManglish(alias);
    if (normAlias == normQ) {
      return FoodMatchResult(
        food: food,
        tier: FoodMatchTier.exact,
        matchedAlias: alias,
      );
    }
  }

  // 2) Prefix match (name or alias)
  if (normName.startsWith(normQ) ||
      nameTokens.any((t) => t.startsWith(normQ))) {
    return FoodMatchResult(food: food, tier: FoodMatchTier.prefix);
  }
  for (final alias in food.aliases) {
    final normAlias = normalizeManglish(alias);
    final aliasTokens = alias
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .map(normalizeManglish)
        .where((t) => t.isNotEmpty);
    if (normAlias.startsWith(normQ) ||
        aliasTokens.any((t) => t.startsWith(normQ))) {
      return FoodMatchResult(
        food: food,
        tier: FoodMatchTier.prefix,
        matchedAlias: alias,
      );
    }
  }

  // 3) Substring contains match
  if (normName.contains(normQ) || food.name.toLowerCase().contains(rawQ)) {
    return FoodMatchResult(food: food, tier: FoodMatchTier.contains);
  }
  for (final alias in food.aliases) {
    final normAlias = normalizeManglish(alias);
    if (normAlias.contains(normQ) || alias.toLowerCase().contains(rawQ)) {
      return FoodMatchResult(
        food: food,
        tier: FoodMatchTier.contains,
        matchedAlias: alias,
      );
    }
  }
  if (food.note.toLowerCase().contains(rawQ)) {
    return FoodMatchResult(food: food, tier: FoodMatchTier.contains);
  }

  // 4) Fuzzy Levenshtein match (<= 1 for 4..6 chars, <= 2 for 7+ chars)
  final maxDist = maxFuzzyDistanceForLength(normQ.length);
  if (maxDist > 0) {
    var bestDist = maxDist + 1;
    String? bestAlias;

    void checkCandidate(String candidate, String? aliasLabel) {
      if ((candidate.length - normQ.length).abs() > maxDist) return;
      final d = levenshteinDistance(normQ, candidate);
      if (d <= maxDist && d < bestDist) {
        bestDist = d;
        bestAlias = aliasLabel;
      }
    }

    checkCandidate(normName, null);
    for (final t in nameTokens) {
      checkCandidate(t, null);
    }
    for (final alias in food.aliases) {
      final normAlias = normalizeManglish(alias);
      checkCandidate(normAlias, alias);
      for (final tok in alias.split(RegExp(r'[^a-z0-9]+'))) {
        final nt = normalizeManglish(tok);
        if (nt.isNotEmpty) checkCandidate(nt, alias);
      }
    }

    if (bestDist <= maxDist) {
      return FoodMatchResult(
        food: food,
        tier: FoodMatchTier.fuzzy,
        distance: bestDist,
        matchedAlias: bestAlias,
      );
    }
  }

  return null;
}

/// Filters and ranks [foods] using Manglish normalization, aliases, and fuzzy typos.
List<FoodMatchResult> searchFoods({
  required List<FoodItem> foods,
  required String query,
  String selectedCategory = 'All',
  CuisinePreference cuisinePreference = CuisinePreference.kerala,
}) {
  final filteredByCat = selectedCategory == 'All'
      ? foods
      : foods.where((f) => f.category == selectedCategory).toList();

  final trimmed = query.trim();
  if (trimmed.isEmpty) {
    return filteredByCat
        .map((f) => FoodMatchResult(food: f, tier: FoodMatchTier.exact))
        .toList();
  }

  final results = <FoodMatchResult>[];
  for (final food in filteredByCat) {
    final m = matchFood(food, trimmed);
    if (m != null) results.add(m);
  }

  results.sort((a, b) {
    final tierCmp = a.tier.rank.compareTo(b.tier.rank);
    if (tierCmp != 0) return tierCmp;

    final distCmp = a.distance.compareTo(b.distance);
    if (distCmp != 0) return distCmp;

    // Prefer canonical name match over alias match inside the same tier & distance.
    final aViaAlias = a.matchedAlias != null ? 1 : 0;
    final bViaAlias = b.matchedAlias != null ? 1 : 0;
    if (aViaAlias != bViaAlias) return aViaAlias.compareTo(bViaAlias);

    if (cuisinePreference == CuisinePreference.kerala) {
      final aK = (a.food.cuisine == 'kerala' || a.food.category == 'Kerala')
          ? 0
          : 1;
      final bK = (b.food.cuisine == 'kerala' || b.food.category == 'Kerala')
          ? 0
          : 1;
      if (aK != bK) return aK.compareTo(bK);
    }
    return a.food.name.compareTo(b.food.name);
  });

  return results;
}

/// The recent and frequent foods that match [query], for the Recent row
/// while typing: recent first, no repeats, at most [max]. Pure, so tested.
List<FoodItem> recentMatching(
  String query,
  List<FoodItem> recent,
  List<FoodItem> frequent,
  CuisinePreference cuisinePreference, {
  int max = 8,
}) {
  if (query.trim().isEmpty) return const [];
  final seen = <String>{};
  final pool = [
    for (final f in [...recent, ...frequent])
      if (seen.add(f.id)) f,
  ];
  final hits = {
    for (final r in searchFoods(
      foods: pool,
      query: query,
      cuisinePreference: cuisinePreference,
    ))
      r.food.id,
  };
  return pool.where((f) => hits.contains(f.id)).take(max).toList();
}
