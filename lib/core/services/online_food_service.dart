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
      note: 'Open Food Facts${code != null ? ' barcode $code' : ''}. '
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
        final nid = (raw['nutrientId'] as num?)?.toInt() ??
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
      note: 'USDA FoodData Central ${item['dataType'] ?? ''} #$fdcId, '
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
  static const _headers = {'User-Agent': 'FitOne-Android/1.0'};

  Future<OnlineLookup> _get(
    Uri uri,
    List<OnlineFoodResult> Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final res =
          await _client.get(uri, headers: _headers).timeout(timeout);
      if (res.statusCode == 404) return const OnlineLookup(OnlineStatus.notFound);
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
      final r = OnlineFoodParsers.parseOpenFoodFacts({...product, 'code': code});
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

/// USDA FoodData Central. Needs a free API key from api.data.gov, passed at
/// build time: `--dart-define=USDA_API_KEY=...`. Without a key this source is
/// not used.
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
    final uri = Uri.https('api.nal.usda.gov', '/fdc/v1/foods/search', {
      'api_key': apiKey,
      'query': q,
      'pageSize': '15',
      'dataType': 'Foundation,SR Legacy',
    });
    try {
      final res = await _client.get(uri).timeout(timeout);
      if (res.statusCode != 200) return const OnlineLookup(OnlineStatus.error);
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final foods = body is Map ? body['foods'] : null;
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
    final merged = [for (final l in lookups) ...l.results];
    if (merged.isNotEmpty) return OnlineLookup(OnlineStatus.found, merged);
    if (lookups.any((l) => l.status == OnlineStatus.offline)) {
      return const OnlineLookup(OnlineStatus.offline);
    }
    if (lookups.every((l) => l.status == OnlineStatus.error)) {
      return const OnlineLookup(OnlineStatus.error);
    }
    return const OnlineLookup(OnlineStatus.notFound);
  }
}
