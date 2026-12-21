import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/fitness_models.dart';

/// Outcome of an online lookup. Offline and error are kept apart from
/// "nothing found" so the UI can say the right thing.
enum OnlineStatus { found, notFound, offline, error }

class OnlineFoodResult {
  const OnlineFoodResult({
    required this.food,
    required this.source,
    this.brand,
    this.barcode,
    this.perServingAvailable = false,
  });

  /// Nutrition already converted to a [FoodItem] (marked custom + approximate).
  final FoodItem food;

  /// "Open Food Facts" or "USDA FoodData Central".
  final String source;
  final String? brand;
  final String? barcode;
  final bool perServingAvailable;
}

class OnlineLookup {
  const OnlineLookup(this.status, [this.results = const []]);

  final OnlineStatus status;
  final List<OnlineFoodResult> results;

  OnlineFoodResult? get first => results.isEmpty ? null : results.first;
}

abstract class OnlineFoodSource {
  String get name;

  /// Barcode lookup. Returns [OnlineStatus.notFound] for unknown codes.
  Future<OnlineLookup> lookupBarcode(String barcode);

  Future<OnlineLookup> search(String query);
}

double? _num(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim().replaceAll(',', '.'));
  return null;
}

double _round1(double v) => (v * 10).roundToDouble() / 10;

/// Parsing is separate from networking so it can be tested with plain JSON.
abstract final class OnlineFoodParsers {
  /// Open Food Facts product JSON (the `product` object) to a food, or null
  /// if it has no usable name or calorie value.
  ///
  /// Uses per-serving values when the product lists a serving size and
  /// per-serving energy, otherwise values per 100 g.
  static OnlineFoodResult? parseOpenFoodFacts(Map<dynamic, dynamic> product) {
    final name = (product['product_name'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;
    final code = (product['code'] as String?)?.trim();
    final brand = (product['brands'] as String?)?.split(',').first.trim();

    final n = product['nutriments'];
    if (n is! Map) return null;

    double? kcal100 = _num(n['energy-kcal_100g']);
    kcal100 ??= () {
      final kj = _num(n['energy_100g']);
      return kj == null ? null : kj / 4.184;
    }();
    if (kcal100 == null || kcal100 < 0 || kcal100 > 900) return null;

    final protein100 = _num(n['proteins_100g']) ?? 0;
    final carbs100 = _num(n['carbohydrates_100g']) ?? 0;
    final fat100 = _num(n['fat_100g']) ?? 0;
    final fiber100 = _num(n['fiber_100g']) ?? 0;
    if (protein100 < 0 || carbs100 < 0 || fat100 < 0) return null;
    // Macros per 100 g cannot exceed 100 g; such data is bad.
    if (protein100 + carbs100 + fat100 > 105) return null;

    final servingGrams = _num(product['serving_quantity']);
    final servingText = (product['serving_size'] as String?)?.trim();
    final kcalServing = _num(n['energy-kcal_serving']);

    var usePerServing = false;
    if (servingGrams != null &&
        servingGrams > 0 &&
        servingGrams <= 1000 &&
        kcalServing != null &&
        kcalServing >= 0) {
      usePerServing = true;
    }

    final double grams = usePerServing ? servingGrams! : 100;
    final factor = grams / 100;
    final label = usePerServing
        ? (servingText != null && servingText.isNotEmpty
              ? servingText
              : '${servingGrams!.round()} g')
        : '100 g';

    final food = FoodItem(
      id: code != null && code.isNotEmpty
          ? 'off_$code'
          : 'off_${name.toLowerCase().hashCode}',
      name: brand != null && brand.isNotEmpty ? '$name ($brand)' : name,
      category: 'Packaged',
      servingLabel: label,
      servingGrams: grams,
      calories: _round1(kcal100 * factor),
      proteinG: _round1(protein100 * factor),
      carbsG: _round1(carbs100 * factor),
      fatG: _round1(fat100 * factor),
      fiberG: _round1(fiber100 * factor),
      note:
          'Open Food Facts${code != null ? ' barcode $code' : ''}. '
          'Community data, not checked by Fit One.',
      isCustom: true,
      approximate: true,
      cuisine: 'general',
    );
    return OnlineFoodResult(
      food: food,
      source: 'Open Food Facts',
      brand: brand,
      barcode: code,
      perServingAvailable: usePerServing,
    );
  }

  /// USDA FoodData Central search hit to a food (values per 100 g), or null.
  static OnlineFoodResult? parseUsda(Map<dynamic, dynamic> item) {
    final description = (item['description'] as String?)?.trim();
    if (description == null || description.isEmpty) return null;
    final fdcId = item['fdcId'];
    final nutrients = item['foodNutrients'];
    if (nutrients is! List) return null;

    double? value(int id) {
      for (final raw in nutrients) {
        if (raw is! Map) continue;
        final nid =
            (raw['nutrientId'] as num?)?.toInt() ??
            ((raw['nutrient'] as Map?)?['id'] as num?)?.toInt();
        if (nid == id) return _num(raw['value'] ?? raw['amount']);
      }
      return null;
    }

    final kcal = value(1008) ?? value(2047) ?? value(2048);
    if (kcal == null || kcal < 0 || kcal > 900) return null;
    final protein = value(1003) ?? 0;
    final carbs = value(1005) ?? 0;
    final fat = value(1004) ?? 0;
    final fiber = value(1079) ?? 0;
    if (protein + carbs + fat > 105) return null;

    final brand = (item['brandOwner'] as String?)?.trim();
    final title = _titleCase(description);
    final food = FoodItem(
      id: 'usda_$fdcId',
      name: brand != null && brand.isNotEmpty ? '$title ($brand)' : title,
      category: 'Online',
      servingLabel: '100 g',
      servingGrams: 100,
      calories: _round1(kcal),
      proteinG: _round1(protein),
      carbsG: _round1(carbs),
      fatG: _round1(fat),
      fiberG: _round1(fiber),
      note:
          'USDA FoodData Central ${item['dataType'] ?? ''} #$fdcId, '
          'values per 100 g.',
      isCustom: true,
      approximate: true,
    );
    return OnlineFoodResult(food: food, source: 'USDA FoodData Central');
  }

  static String _titleCase(String s) {
    if (s != s.toUpperCase()) return s;
    return s
        .toLowerCase()
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }
}

class OpenFoodFactsSource implements OnlineFoodSource {
  OpenFoodFactsSource({
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  @override
  String get name => 'Open Food Facts';

  static const _fields =
      'code,product_name,brands,serving_size,serving_quantity,nutriments';
  // Open Food Facts asks apps to identify themselves. Generic name only.
  static const headers = {'User-Agent': 'FitOne-Android/1.0'};

  Future<OnlineLookup> _get(
    Uri uri,
    List<OnlineFoodResult> Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final res = await _client.get(uri, headers: headers).timeout(timeout);
      if (res.statusCode == 404) {
        return const OnlineLookup(OnlineStatus.notFound);
      }
      if (res.statusCode != 200) return const OnlineLookup(OnlineStatus.error);
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map<String, dynamic>) {
        return const OnlineLookup(OnlineStatus.error);
      }
      final results = parse(body);
      return results.isEmpty
          ? const OnlineLookup(OnlineStatus.notFound)
          : OnlineLookup(OnlineStatus.found, results);
    } on SocketException {
      return const OnlineLookup(OnlineStatus.offline);
    } on http.ClientException {
      return const OnlineLookup(OnlineStatus.offline);
    } on TimeoutException {
      return const OnlineLookup(OnlineStatus.offline);
    } catch (_) {
      return const OnlineLookup(OnlineStatus.error);
    }
  }

  @override
  Future<OnlineLookup> lookupBarcode(String barcode) {
    final code = barcode.trim();
    if (!RegExp(r'^\d{6,14}$').hasMatch(code)) {
      return Future.value(const OnlineLookup(OnlineStatus.notFound));
    }
    final uri = Uri.https(
      'world.openfoodfacts.org',
      '/api/v2/product/$code.json',
      {'fields': _fields},
    );
    return _get(uri, (body) {
      if (body['status'] != 1) return const [];
      final product = body['product'];
      if (product is! Map) return const [];
      final r = OnlineFoodParsers.parseOpenFoodFacts({
        ...product,
        'code': code,
      });
      return r == null ? const [] : [r];
    });
  }

  @override
  Future<OnlineLookup> search(String query) {
    final q = query.trim();
    if (q.length < 2) {
      return Future.value(const OnlineLookup(OnlineStatus.notFound));
    }
    final uri = Uri.https('world.openfoodfacts.org', '/cgi/search.pl', {
      'search_terms': q,
      'search_simple': '1',
      'action': 'process',
      'json': '1',
      'page_size': '15',
      'fields': _fields,
    });
    return _get(uri, (body) {
      final products = body['products'];
      if (products is! List) return const [];
      return products
          .whereType<Map>()
          .map(OnlineFoodParsers.parseOpenFoodFacts)
          .whereType<OnlineFoodResult>()
          .toList();
    });
  }
}

/// Open Food Facts "Search-a-licious": a full-text index over the same data.
/// It copes with word order and partial words much better than the classic
/// search, so dishes like "chicken mandi" or "shawarma" show up.
class OpenFoodFactsTextSource implements OnlineFoodSource {
  OpenFoodFactsTextSource({
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  @override
  String get name => 'Open Food Facts (text search)';

  @override
  Future<OnlineLookup> lookupBarcode(String barcode) =>
      Future.value(const OnlineLookup(OnlineStatus.notFound));

  /// Hits list brands as `["xx:Brand"]`; the parser wants one plain string.
  static Map<dynamic, dynamic> normaliseHit(Map<dynamic, dynamic> hit) {
    final brands = hit['brands'];
    String? brand;
    if (brands is List && brands.isNotEmpty) {
      brand = brands.first.toString();
    } else if (brands is String) {
      brand = brands.split(',').first;
    }
    if (brand != null) brand = brand.replaceFirst(RegExp(r'^[a-z]{2}:'), '');
    final productName = hit['product_name'];
    return {
      ...hit,
      'brands': brand,
      'product_name': productName is String ? productName : null,
    };
  }

  @override
  Future<OnlineLookup> search(String query) async {
    final q = query.trim();
    if (q.length < 2) return const OnlineLookup(OnlineStatus.notFound);
    final uri = Uri.https('search.openfoodfacts.org', '/search', {
      'q': q,
      'page_size': '15',
      'fields':
          'code,product_name,brands,serving_size,serving_quantity,nutriments',
    });
    try {
      final res = await _client
          .get(uri, headers: OpenFoodFactsSource.headers)
          .timeout(timeout);
      if (res.statusCode != 200) return const OnlineLookup(OnlineStatus.error);
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final hits = body is Map ? body['hits'] : null;
      if (hits is! List) return const OnlineLookup(OnlineStatus.error);
      final results = hits
          .whereType<Map>()
          .map(normaliseHit)
          .map(OnlineFoodParsers.parseOpenFoodFacts)
          .whereType<OnlineFoodResult>()
          .toList();
      return results.isEmpty
          ? const OnlineLookup(OnlineStatus.notFound)
          : OnlineLookup(OnlineStatus.found, results);
    } on SocketException {
      return const OnlineLookup(OnlineStatus.offline);
    } on http.ClientException {
      return const OnlineLookup(OnlineStatus.offline);
    } on TimeoutException {
      return const OnlineLookup(OnlineStatus.offline);
    } catch (_) {
      return const OnlineLookup(OnlineStatus.error);
    }
  }
}

/// USDA FoodData Central. Needs a free API key from api.data.gov, typed in
/// Settings or passed at build time (`--dart-define=USDA_API_KEY=...`).
/// Without a key this source is not used.
class UsdaFoodSource implements OnlineFoodSource {
  UsdaFoodSource({
    required this.apiKey,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  final String apiKey;
  final http.Client _client;
  final Duration timeout;

  static const String configuredKey = String.fromEnvironment('USDA_API_KEY');

  @override
  String get name => 'USDA FoodData Central';

  /// USDA has no barcode lookup for generic foods.
  @override
  Future<OnlineLookup> lookupBarcode(String barcode) =>
      Future.value(const OnlineLookup(OnlineStatus.notFound));

  @override
  Future<OnlineLookup> search(String query) async {
    final q = query.trim();
    if (q.length < 2) return const OnlineLookup(OnlineStatus.notFound);
    // The key goes in a header (api.data.gov's X-Api-Key), not the URL, so
    // it never shows up in URLs, proxies or server logs. HTTPS encrypts it.
    final uri = Uri.https('api.nal.usda.gov', '/fdc/v1/foods/search');
    // POST takes the data types as a JSON list ("Survey (FNDDS)" has mixed
    // dishes such as biryani, lassi and noodles).
    final body = jsonEncode({
      'query': q,
      'pageSize': 15,
      'dataType': ['Foundation', 'SR Legacy', 'Survey (FNDDS)'],
    });
    try {
      final res = await _client
          .post(
            uri,
            headers: {'Content-Type': 'application/json', 'X-Api-Key': apiKey},
            body: body,
          )
          .timeout(timeout);
      if (res.statusCode != 200) return const OnlineLookup(OnlineStatus.error);
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      final foods = decoded is Map ? decoded['foods'] : null;
      if (foods is! List) return const OnlineLookup(OnlineStatus.error);
      final results = foods
          .whereType<Map>()
          .map(OnlineFoodParsers.parseUsda)
          .whereType<OnlineFoodResult>()
          .toList();
      return results.isEmpty
          ? const OnlineLookup(OnlineStatus.notFound)
          : OnlineLookup(OnlineStatus.found, results);
    } on SocketException {
      return const OnlineLookup(OnlineStatus.offline);
    } on http.ClientException {
      return const OnlineLookup(OnlineStatus.offline);
    } on TimeoutException {
      return const OnlineLookup(OnlineStatus.offline);
    } catch (_) {
      return const OnlineLookup(OnlineStatus.error);
    }
  }
}

/// Combines several sources: barcode goes to the first source that knows it,
/// text search merges results (packaged foods and generic foods).
class CompositeOnlineFoodSource implements OnlineFoodSource {
  CompositeOnlineFoodSource(this.sources);

  final List<OnlineFoodSource> sources;

  @override
  String get name => sources.map((s) => s.name).join(' + ');

  @override
  Future<OnlineLookup> lookupBarcode(String barcode) async {
    var worst = OnlineStatus.notFound;
    for (final s in sources) {
      final r = await s.lookupBarcode(barcode);
      if (r.status == OnlineStatus.found) return r;
      if (r.status == OnlineStatus.offline) worst = OnlineStatus.offline;
      if (r.status == OnlineStatus.error && worst != OnlineStatus.offline) {
        worst = OnlineStatus.error;
      }
    }
    return OnlineLookup(worst);
  }

  @override
  Future<OnlineLookup> search(String query) async {
    final lookups = await Future.wait(sources.map((s) => s.search(query)));
    return mergeLookups(lookups);
  }
}

/// Joins lookups in order, drops repeats (same name and calories) and keeps
/// the best [limit]. Offline wins over error, which wins over "not found".
OnlineLookup mergeLookups(List<OnlineLookup> lookups, {int limit = 30}) {
  final seen = <String>{};
  final merged = <OnlineFoodResult>[];
  for (final l in lookups) {
    for (final r in l.results) {
      final key =
          '${r.food.name.toLowerCase().trim()}|${r.food.calories.round()}';
      if (seen.add(key)) merged.add(r);
    }
  }
  if (merged.length > limit) merged.removeRange(limit, merged.length);
  if (merged.isNotEmpty) return OnlineLookup(OnlineStatus.found, merged);
  if (lookups.any((l) => l.status == OnlineStatus.offline)) {
    return const OnlineLookup(OnlineStatus.offline);
  }
  if (lookups.isNotEmpty &&
      lookups.every((l) => l.status == OnlineStatus.error)) {
    return const OnlineLookup(OnlineStatus.error);
  }
  return const OnlineLookup(OnlineStatus.notFound);
}

/// Malayalam / Manglish words and their English names, so "avil milk" also
/// searches "poha milk" and "kozhi biryani" also searches "chicken biryani".
const Map<String, String> _englishWords = {
  'avil': 'poha',
  'aval': 'poha',
  'kozhi': 'chicken',
  'koli': 'chicken',
  'meen': 'fish',
  'mutta': 'egg',
  'muttai': 'egg',
  'erachi': 'meat',
  'pothu': 'beef',
  'aadu': 'mutton',
  'pandi': 'pork',
  'chemmeen': 'prawn',
  'konchu': 'prawn',
  'njandu': 'crab',
  'koonthal': 'squid',
  'pazham': 'banana',
  'chor': 'rice',
  'choru': 'rice',
  'ari': 'rice',
  'kappa': 'tapioca',
  'paal': 'milk',
  'pal': 'milk',
  'thairu': 'curd',
  'tairu': 'curd',
  'moru': 'buttermilk',
  'chaya': 'tea',
  'kappi': 'coffee',
  'payasam': 'kheer',
  'parippu': 'dal',
  'cherupayar': 'green gram',
  'kadala': 'chickpea',
  'thenga': 'coconut',
  'nei': 'ghee',
  'kuzhi': 'pit',
  'mandhi': 'mandi',
  'shavarma': 'shawarma',
  'biriyani': 'biryani',
};

/// Spellings of [query] worth trying online, most literal first (at most
/// [max]). Online databases are spelled in English and by label, so
/// "chicken mandhi" is also tried as "chicken mandi".
List<String> onlineQueryVariants(String query, {int max = 3}) {
  final q = query.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (q.length < 2) return const [];
  final out = <String>[q];
  void add(String v) {
    final t = v.trim();
    if (t.length >= 2 && !out.contains(t)) out.add(t);
  }

  String simplify(String v) => v
      .replaceAll('dh', 'd')
      .replaceAll('th', 't')
      .replaceAll('bh', 'b')
      .replaceAll('kh', 'k')
      .replaceAll('gh', 'g')
      .replaceAll('ph', 'f')
      .replaceAll('ee', 'i')
      .replaceAll('oo', 'u')
      .replaceAll('aa', 'a')
      .replaceAllMapped(RegExp(r'([a-z])\1+'), (m) => m.group(1)!);

  final words = q.split(' ');
  final english = [for (final w in words) _englishWords[w] ?? w].join(' ');
  add(english);
  add(simplify(q));
  add(simplify(english));
  return out.length > max ? out.sublist(0, max) : out;
}

/// Runs the search once per spelling from [onlineQueryVariants] and merges.
/// Barcodes pass straight through.
class VariantFoodSource implements OnlineFoodSource {
  VariantFoodSource(this.inner);

  final OnlineFoodSource inner;

  @override
  String get name => inner.name;

  @override
  Future<OnlineLookup> lookupBarcode(String barcode) =>
      inner.lookupBarcode(barcode);

  @override
  Future<OnlineLookup> search(String query) async {
    final variants = onlineQueryVariants(query);
    if (variants.isEmpty) return const OnlineLookup(OnlineStatus.notFound);
    final lookups = await Future.wait(variants.map(inner.search));
    return mergeLookups(lookups);
  }
}
