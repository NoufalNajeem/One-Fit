import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/services/online_food_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/features/nutrition/barcode_scanner_screen.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Map<String, dynamic> _offProduct({
  String name = 'Marie Gold Biscuits',
  String brands = 'Britannia, Other',
  Map<String, dynamic>? nutriments,
  Object? servingQuantity,
  String? servingSize,
}) => {
  'code': '8901063010116',
  'product_name': name,
  'brands': brands,
  'serving_size': ?servingSize,
  'serving_quantity': ?servingQuantity,
  'nutriments':
      nutriments ??
      {
        'energy-kcal_100g': 450,
        'proteins_100g': 8,
        'carbohydrates_100g': 76,
        'fat_100g': 12,
        'fiber_100g': 2.5,
      },
};

class _FakeSource implements OnlineFoodSource {
  _FakeSource(this.lookup);
  OnlineLookup lookup;
  String? lastQuery;

  @override
  String get name => 'fake';

  @override
  Future<OnlineLookup> lookupBarcode(String barcode) async => lookup;

  @override
  Future<OnlineLookup> search(String query) async {
    lastQuery = query;
    return lookup;
  }
}

OnlineFoodResult _result(String name, {double kcal = 300}) => OnlineFoodResult(
  food: FoodItem(
    id: 'off_$name',
    name: name,
    category: 'Packaged',
    servingLabel: '100 g',
    servingGrams: 100,
    calories: kcal,
    proteinG: 5,
    carbsG: 50,
    fatG: 8,
    note: 'Open Food Facts',
    isCustom: true,
    approximate: true,
  ),
  source: 'Open Food Facts',
);

void main() {
  group('Open Food Facts parser', () {
    test('uses per-100g values with brand in the name', () {
      final r = OnlineFoodParsers.parseOpenFoodFacts(_offProduct())!;
      expect(r.food.name, 'Marie Gold Biscuits (Britannia)');
      expect(r.food.id, 'off_8901063010116');
      expect(r.food.servingLabel, '100 g');
      expect(r.food.calories, 450);
      expect(r.food.proteinG, 8);
      expect(r.food.carbsG, 76);
      expect(r.food.isCustom, isTrue);
      expect(r.food.approximate, isTrue);
      expect(r.food.note, contains('not checked'));
      expect(r.perServingAvailable, isFalse);
    });

    test('uses per-serving values when the pack lists them', () {
      final r = OnlineFoodParsers.parseOpenFoodFacts(
        _offProduct(
          servingQuantity: '30',
          servingSize: '30 g (4 biscuits)',
          nutriments: {
            'energy-kcal_100g': 450,
            'energy-kcal_serving': 135,
            'proteins_100g': 10,
            'carbohydrates_100g': 70,
            'fat_100g': 15,
          },
        ),
      )!;
      expect(r.perServingAvailable, isTrue);
      expect(r.food.servingLabel, '30 g (4 biscuits)');
      expect(r.food.servingGrams, 30);
      expect(r.food.calories, closeTo(135, 0.1));
      expect(r.food.proteinG, closeTo(3, 0.1));
    });

    test('falls back to kJ and accepts numbers given as strings', () {
      final r = OnlineFoodParsers.parseOpenFoodFacts(
        _offProduct(
          nutriments: {
            'energy_100g': 1884, // kJ -> ~450 kcal
            'proteins_100g': '8,5',
            'carbohydrates_100g': '76',
            'fat_100g': '12',
          },
        ),
      )!;
      expect(r.food.calories, closeTo(450, 1));
      expect(r.food.proteinG, 8.5);
    });

    test('rejects missing name, missing energy and impossible macros', () {
      expect(
        OnlineFoodParsers.parseOpenFoodFacts(_offProduct(name: '  ')),
        isNull,
      );
      expect(
        OnlineFoodParsers.parseOpenFoodFacts(
          _offProduct(nutriments: {'proteins_100g': 5}),
        ),
        isNull,
      );
      expect(
        OnlineFoodParsers.parseOpenFoodFacts(
          _offProduct(
            nutriments: {
              'energy-kcal_100g': 300,
              'proteins_100g': 60,
              'carbohydrates_100g': 60,
              'fat_100g': 60,
            },
          ),
        ),
        isNull,
      );
      expect(
        OnlineFoodParsers.parseOpenFoodFacts(
          _offProduct(nutriments: {'energy-kcal_100g': 5000}),
        ),
        isNull,
      );
    });
  });

  group('USDA parser', () {
    final item = {
      'fdcId': 171077,
      'description': 'CHICKEN, BROILERS OR FRYERS, BREAST, MEAT ONLY, COOKED',
      'dataType': 'SR Legacy',
      'foodNutrients': [
        {'nutrientId': 1008, 'value': 165},
        {'nutrientId': 1003, 'value': 31.0},
        {'nutrientId': 1005, 'value': 0},
        {'nutrientId': 1004, 'value': 3.6},
      ],
    };

    test('reads per-100g nutrients and tidies the shouting title', () {
      final r = OnlineFoodParsers.parseUsda(item)!;
      expect(r.food.id, 'usda_171077');
      expect(r.food.name, startsWith('Chicken, Broilers'));
      expect(r.food.calories, 165);
      expect(r.food.proteinG, 31);
      expect(r.food.servingLabel, '100 g');
      expect(r.source, 'USDA FoodData Central');
    });

    test('rejects entries without energy', () {
      expect(
        OnlineFoodParsers.parseUsda({
          'fdcId': 1,
          'description': 'x',
          'foodNutrients': [
            {'nutrientId': 1003, 'value': 3},
          ],
        }),
        isNull,
      );
    });
  });

  group('network layer', () {
    OpenFoodFactsSource source(http.Client c) => OpenFoodFactsSource(
      client: c,
      timeout: const Duration(milliseconds: 200),
    );

    test('barcode found', () async {
      Uri? seen;
      final s = source(
        MockClient((req) async {
          seen = req.url;
          expect(req.headers['User-Agent'], 'FitOne-Android/1.0');
          return http.Response(
            jsonEncode({'status': 1, 'product': _offProduct()}),
            200,
          );
        }),
      );
      final r = await s.lookupBarcode('8901063010116');
      expect(r.status, OnlineStatus.found);
      expect(r.first!.food.calories, 450);
      expect(seen!.path, '/api/v2/product/8901063010116.json');
    });

    test('unknown barcode is notFound (status 0 or HTTP 404)', () async {
      expect(
        (await source(
          MockClient(
            (_) async => http.Response(jsonEncode({'status': 0}), 200),
          ),
        ).lookupBarcode('8901063010116')).status,
        OnlineStatus.notFound,
      );
      expect(
        (await source(MockClient((_) async => http.Response('{}', 404)))
                .lookupBarcode('8901063010116'))
            .status,
        OnlineStatus.notFound,
      );
    });

    test('invalid barcodes never hit the network', () async {
      var calls = 0;
      final s = source(
        MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      expect((await s.lookupBarcode('abc')).status, OnlineStatus.notFound);
      expect((await s.lookupBarcode('123')).status, OnlineStatus.notFound);
      expect((await s.search('a')).status, OnlineStatus.notFound);
      expect(calls, 0);
    });

    test('offline, timeout and server errors are told apart', () async {
      expect(
        (await source(
          MockClient((_) async => throw const SocketException('no route')),
        ).lookupBarcode('8901063010116')).status,
        OnlineStatus.offline,
      );
      expect(
        (await source(
          MockClient((_) async => throw http.ClientException('failed')),
        ).search('biscuit')).status,
        OnlineStatus.offline,
      );
      expect(
        (await source(MockClient((_) => Completer<http.Response>().future))
                .search('biscuit'))
            .status,
        OnlineStatus.offline,
      );
      expect(
        (await source(MockClient((_) async => http.Response('boom', 500)))
                .search('biscuit'))
            .status,
        OnlineStatus.error,
      );
      expect(
        (await source(MockClient((_) async => http.Response('not json', 200)))
                .search('biscuit'))
            .status,
        OnlineStatus.error,
      );
    });

    test('search keeps only usable products', () async {
      final s = source(
        MockClient(
          (_) async => http.Response(
            jsonEncode({
              'products': [
                _offProduct(),
                _offProduct(name: ''),
                _offProduct(nutriments: {'proteins_100g': 1}),
              ],
            }),
            200,
          ),
        ),
      );
      final r = await s.search('marie');
      expect(r.status, OnlineStatus.found);
      expect(r.results, hasLength(1));
    });

    test(
      'composite merges searches and reports offline only if nothing found',
      () async {
        final good = _FakeSource(
          OnlineLookup(OnlineStatus.found, [_result('A')]),
        );
        final off = _FakeSource(const OnlineLookup(OnlineStatus.offline));
        final both = CompositeOnlineFoodSource([off, good]);
        expect((await both.search('x')).results, hasLength(1));

        final onlyOff = CompositeOnlineFoodSource([off]);
        expect((await onlyOff.search('x')).status, OnlineStatus.offline);
        expect(
          (await onlyOff.lookupBarcode('8901063010116')).status,
          OnlineStatus.offline,
        );
      },
    );
  });

  group('screens', () {
    late List<FoodItem> bundledFoods;

    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      // The real catalog, read straight from disk. rootBundle caches futures
      // across tests, which stalls later loads.
      bundledFoods = (jsonDecode(
        File('assets/data/foods.json').readAsStringSync(),
      ) as List).whereType<Map>().map(FoodItem.fromMap).toList();
      GoogleFonts.config.allowRuntimeFetching = false;
      await FitStorage.init(inMemoryForTests: true);
    });

    setUp(() async {
      await FitStorage.resetForTests();
    });

    Future<ProviderContainer> pumpNutrition(
      WidgetTester tester,
      OnlineFoodSource source,
    ) async {
      tester.view.physicalSize = const Size(420, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ProviderScope(
            overrides: [
              onlineFoodSourceProvider.overrideWithValue(source),
              bundledFoodsProvider.overrideWith((ref) async => bundledFoods),
            ],
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: const Scaffold(body: NutritionScreen()),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food search'));
      await tester.pumpAndSettle();
      // The bundled catalog loads asynchronously; wait for the search box.
      for (
        var i = 0;
        i < 100 && find.byType(TextField).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(NutritionScreen)),
      );
    }

    testWidgets('no local match offers online search; picking saves the food', (
      tester,
    ) async {
      final fake = _FakeSource(
        OnlineLookup(OnlineStatus.found, [
          _result('Zzyzx Protein Bar', kcal: 210),
        ]),
      );
      final container = await pumpNutrition(tester, fake);

      await tester.enterText(find.byType(TextField).first, 'zzyzx');
      await tester.pumpAndSettle();
      expect(find.text('No matching foods found.'), findsOneWidget);
      expect(find.text("Search online for 'zzyzx'"), findsOneWidget);

      await tester.tap(find.text("Search online for 'zzyzx'"));
      await tester.pumpAndSettle();
      expect(fake.lastQuery, 'zzyzx');
      expect(find.text('Online results'), findsOneWidget);
      expect(find.text('Zzyzx Protein Bar'), findsOneWidget);
      expect(find.textContaining('unverified'), findsOneWidget);

      await tester.tap(find.text('Zzyzx Protein Bar'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      final saved = container.read(customFoodsProvider);
      expect(saved.map((f) => f.id), contains('off_Zzyzx Protein Bar'));
      expect(
        FitStorage.loadCustomFoods().map((f) => f.id),
        contains('off_Zzyzx Protein Bar'),
      );
      // The normal log sheet opens for the saved food.
      expect(find.text('Log food'), findsOneWidget);
    });

    testWidgets('saving the same online food twice keeps a single copy', (
      tester,
    ) async {
      final container = await pumpNutrition(
        tester,
        _FakeSource(const OnlineLookup(OnlineStatus.notFound)),
      );
      final notifier = container.read(customFoodsProvider.notifier);
      final food = _result('Dup Bar').food;
      await tester.runAsync(() async {
        await notifier.saveOnlineFood(food);
        await notifier.saveOnlineFood(food);
      });
      expect(
        container.read(customFoodsProvider).where((f) => f.id == food.id),
        hasLength(1),
      );
    });

    testWidgets('offline shows a clear message with a retry', (tester) async {
      final fake = _FakeSource(const OnlineLookup(OnlineStatus.offline));
      await pumpNutrition(tester, fake);
      await tester.enterText(find.byType(TextField).first, 'zzyzx');
      await tester.pumpAndSettle();
      await tester.tap(find.text("Search online for 'zzyzx'"));
      await tester.pumpAndSettle();
      expect(find.textContaining('You are offline'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      fake.lookup = OnlineLookup(OnlineStatus.found, [
        _result('Back Online Bar'),
      ]);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Back Online Bar'), findsOneWidget);
    });

    testWidgets('tapping the active food category again returns to All', (
      tester,
    ) async {
      await pumpNutrition(
        tester,
        _FakeSource(const OnlineLookup(OnlineStatus.notFound)),
      );
      bool selected(String label) => tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
          .selected;

      expect(selected('All'), isTrue);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Protein'));
      await tester.pumpAndSettle();
      expect(selected('Protein'), isTrue);
      expect(selected('All'), isFalse);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Protein'));
      await tester.pumpAndSettle();
      expect(selected('Protein'), isFalse);
      expect(selected('All'), isTrue);
    });

    testWidgets('logging past the target warns first and never blocks', (
      tester,
    ) async {
      final container = await pumpNutrition(
        tester,
        _FakeSource(const OnlineLookup(OnlineStatus.notFound)),
      );
      final big = bundledFoods.firstWhere(
        (f) => f.name.startsWith('Chicken breast'),
      );
      final plan = container.read(nutritionPlanProvider);
      // Log enough that the plan is already exceeded.
      final servings = (plan.targetCalories / big.calories).ceil() + 1;
      await tester.runAsync(
        () => container
            .read(foodLogProvider.notifier)
            .logFood(
              food: big,
              mealSlot: MealSlot.lunch,
              servings: servings.toDouble(),
            ),
      );
      await tester.pump();

      await tester.enterText(find.byType(TextField).first, 'chicken breast');
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Chicken breast').first);
      await tester.pumpAndSettle();

      expect(find.textContaining('This puts you'), findsOneWidget);
      expect(find.textContaining('over today'), findsOneWidget);
      expect(
        find.text('You can still log it.', findRichText: true),
        findsNothing,
      );
      expect(find.textContaining('You can still log it'), findsOneWidget);

      final before = container.read(foodLogProvider).length;
      await tester.tap(find.text('Log food'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(container.read(foodLogProvider).length, before + 1);
      expect(find.textContaining('Food logged. You are'), findsOneWidget);
    });

    testWidgets('daily log marks macros that pass the target', (tester) async {
      final container = await pumpNutrition(
        tester,
        _FakeSource(const OnlineLookup(OnlineStatus.notFound)),
      );
      final oily = bundledFoods.firstWhere((f) => f.fatG >= 10);
      await tester.runAsync(
        () => container
            .read(foodLogProvider.notifier)
            .logFood(food: oily, mealSlot: MealSlot.lunch, servings: 12),
      );
      await tester.tap(find.text('Daily log'));
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'^\d+ over$')), findsWidgets);
      expect(find.textContaining('kcal over'), findsOneWidget);
    });

    testWidgets('results list ends with a "search online" option', (
      tester,
    ) async {
      await pumpNutrition(
        tester,
        _FakeSource(const OnlineLookup(OnlineStatus.notFound)),
      );
      await tester.enterText(find.byType(TextField).first, 'puttu');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Not here? Search online'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Not here? Search online'), findsOneWidget);
    });

    testWidgets('scanner accepts a typed barcode and rejects bad input', (
      tester,
    ) async {
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    result = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) =>
                            const BarcodeScannerScreen(cameraEnabled: false),
                      ),
                    ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() => GoogleFonts.pendingFonts());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '123');
      await tester.tap(find.text('Look up'));
      await tester.pumpAndSettle();
      expect(find.textContaining('8 to 13 digits'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '8901063010116');
      await tester.tap(find.text('Look up'));
      await tester.pumpAndSettle();
      expect(result, '8901063010116');
    });
  });
}
