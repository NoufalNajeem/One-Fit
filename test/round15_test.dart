import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/services/online_food_service.dart';
import 'package:fit_one/core/utils/food_search.dart';
import 'package:fit_one/core/utils/goal_weight.dart';
import 'package:fit_one/core/utils/theme_schedule.dart';
import 'package:fit_one/core/utils/workout_analytics.dart';
import 'package:fit_one/core/widgets/name_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

OnlineFoodResult _result(String name, double kcal) => OnlineFoodResult(
  source: 'test',
  food: FoodItem(
    id: 't_$name',
    name: name,
    category: 'Online',
    servingLabel: '100 g',
    servingGrams: 100,
    calories: kcal,
    proteinG: 1,
    carbsG: 1,
    fatG: 1,
    fiberG: 0,
    note: '',
  ),
);

class _FakeSource implements OnlineFoodSource {
  _FakeSource(this.answers);
  final Map<String, List<OnlineFoodResult>> answers;
  final asked = <String>[];

  @override
  String get name => 'fake';

  @override
  Future<OnlineLookup> lookupBarcode(String barcode) async =>
      const OnlineLookup(OnlineStatus.notFound);

  @override
  Future<OnlineLookup> search(String query) async {
    asked.add(query);
    final r = answers[query] ?? const [];
    return r.isEmpty
        ? const OnlineLookup(OnlineStatus.notFound)
        : OnlineLookup(OnlineStatus.found, r);
  }
}

void main() {
  group('ThemeSchedule', () {
    const night = ThemeSchedule(
      enabled: true,
      darkFromHour: 19,
      lightFromHour: 6,
    );

    test('dark window crosses midnight', () {
      expect(night.isDarkAt(DateTime(2026, 1, 1, 18, 59)), isFalse);
      expect(night.isDarkAt(DateTime(2026, 1, 1, 19)), isTrue);
      expect(night.isDarkAt(DateTime(2026, 1, 1, 23, 59)), isTrue);
      expect(night.isDarkAt(DateTime(2026, 1, 2, 0, 30)), isTrue);
      expect(night.isDarkAt(DateTime(2026, 1, 2, 5, 59)), isTrue);
      expect(night.isDarkAt(DateTime(2026, 1, 2, 6)), isFalse);
    });

    test('dark window inside one day, and equal hours means never dark', () {
      const day = ThemeSchedule(
        enabled: true,
        darkFromHour: 1,
        lightFromHour: 5,
      );
      expect(day.isDarkAt(DateTime(2026, 1, 1, 3)), isTrue);
      expect(day.isDarkAt(DateTime(2026, 1, 1, 12)), isFalse);
      const same = ThemeSchedule(
        enabled: true,
        darkFromHour: 8,
        lightFromHour: 8,
      );
      expect(same.isDarkAt(DateTime(2026, 1, 1, 8)), isFalse);
    });

    test('nextChange is the next switch hour, rolling over to tomorrow', () {
      expect(
        night.nextChange(DateTime(2026, 1, 1, 10)),
        DateTime(2026, 1, 1, 19),
      );
      expect(
        night.nextChange(DateTime(2026, 1, 1, 20)),
        DateTime(2026, 1, 2, 6),
      );
      expect(
        night.nextChange(DateTime(2026, 1, 1, 6)),
        DateTime(2026, 1, 1, 19),
      );
      expect(
        night.nextChange(DateTime(2026, 12, 31, 22)),
        DateTime(2027, 1, 1, 6),
      );
    });

    test('equality and copyWith', () {
      expect(night, const ThemeSchedule(enabled: true));
      expect(night.copyWith(enabled: false), isNot(night));
      expect(night.copyWith(darkFromHour: 21).darkFromHour, 21);
    });
  });

  group('Weight ring on Today', () {
    test(
      'losing weight: full at the start, shrinking to empty at the goal',
      () {
        double fill(double now) =>
            GoalWeight.ringFill(startKg: 80, currentKg: now, goalKg: 70);
        expect(fill(80), 1);
        expect(fill(75), closeTo(0.5, 1e-9));
        expect(fill(70), 0);
        expect(
          fill(68),
          0,
          reason: 'past the goal stays empty, never negative',
        );
        expect(fill(83), 1, reason: 'gaining while cutting does not overfill');
      },
    );

    test('gaining weight: empty at the start, growing to full at the goal', () {
      double fill(double now) =>
          GoalWeight.ringFill(startKg: 60, currentKg: now, goalKg: 70);
      expect(fill(60), 0);
      expect(fill(65), closeTo(0.5, 1e-9));
      expect(fill(70), 1);
      expect(fill(72), 1);
      expect(fill(58), 0);
    });

    test('no goal, or goal equal to start, keeps the ring full', () {
      expect(GoalWeight.ringFill(startKg: 70, currentKg: 71, goalKg: null), 1);
      expect(GoalWeight.ringFill(startKg: 70, currentKg: 71, goalKg: 70), 1);
    });
  });

  group('Online food search', () {
    test('query variants add English words and simpler spellings', () {
      expect(onlineQueryVariants('chicken mandhi').first, 'chicken mandhi');
      expect(onlineQueryVariants('chicken mandhi'), contains('chicken mandi'));
      expect(onlineQueryVariants('avil milk'), contains('poha milk'));
      expect(
        onlineQueryVariants('kozhi biriyani'),
        contains('chicken biryani'),
      );
      expect(onlineQueryVariants('a'), isEmpty);
      expect(onlineQueryVariants('  Rice   ').first, 'rice');
      expect(onlineQueryVariants('chicken mandhi', max: 2), hasLength(2));
    });

    test('mergeLookups drops repeats and keeps order', () {
      final merged = mergeLookups([
        OnlineLookup(OnlineStatus.found, [
          _result('Poha', 350),
          _result('Rice', 130),
        ]),
        OnlineLookup(OnlineStatus.found, [
          _result('poha', 350.2),
          _result('Oats', 380),
        ]),
        const OnlineLookup(OnlineStatus.notFound),
      ]);
      expect(merged.status, OnlineStatus.found);
      expect(merged.results.map((r) => r.food.name), ['Poha', 'Rice', 'Oats']);
      expect(
        mergeLookups(
          [
            _result('a', 1),
            _result('b', 2),
            _result('c', 3),
          ].map((r) => OnlineLookup(OnlineStatus.found, [r])).toList(),
          limit: 2,
        ).results,
        hasLength(2),
      );
    });

    test('mergeLookups reports offline before error before not found', () {
      expect(
        mergeLookups(const [
          OnlineLookup(OnlineStatus.error),
          OnlineLookup(OnlineStatus.offline),
        ]).status,
        OnlineStatus.offline,
      );
      expect(
        mergeLookups(const [OnlineLookup(OnlineStatus.error)]).status,
        OnlineStatus.error,
      );
      expect(
        mergeLookups(const [
          OnlineLookup(OnlineStatus.error),
          OnlineLookup(OnlineStatus.notFound),
        ]).status,
        OnlineStatus.notFound,
      );
    });

    test('the variant source finds a dish under its other spelling', () async {
      final fake = _FakeSource({
        'chicken mandi': [_result('Chicken Mandi', 177)],
      });
      final r = await VariantFoodSource(fake).search('chicken mandhi');
      expect(r.status, OnlineStatus.found);
      expect(r.first!.food.name, 'Chicken Mandi');
      expect(fake.asked, containsAll(['chicken mandhi', 'chicken mandi']));
    });

    test('text-search hits (brands as a list) become foods', () {
      final hit = OpenFoodFactsTextSource.normaliseHit({
        'code': '123456789012',
        'product_name': 'Chicken Mandi',
        'brands': ['xx:Alhatab'],
        'nutriments': {
          'energy-kcal_100g': 177.0,
          'proteins_100g': 9.3,
          'carbohydrates_100g': 19.6,
          'fat_100g': 7.3,
        },
      });
      final r = OnlineFoodParsers.parseOpenFoodFacts(hit)!;
      expect(r.food.name, 'Chicken Mandi (Alhatab)');
      expect(r.food.calories, 177);
      // A hit with no usable name is skipped instead of crashing.
      expect(
        OnlineFoodParsers.parseOpenFoodFacts(
          OpenFoodFactsTextSource.normaliseHit({
            'product_name': {'en': 'x'},
            'nutriments': {'energy-kcal_100g': 10},
          }),
        ),
        isNull,
      );
    });
  });

  group('Local food list covers Kerala restaurant and Gulf-style dishes', () {
    final foods = [
      for (final m in jsonDecode(
        File('assets/data/foods.json').readAsStringSync(),
      ) as List)
        FoodItem.fromMap(Map<String, dynamic>.from(m as Map)),
    ];

    void finds(String query, String expectedName) {
      final hits = searchFoods(foods: foods, query: query);
      expect(
        hits.take(5).map((h) => h.food.name),
        contains(contains(expectedName)),
        reason: '"$query" should find $expectedName',
      );
    }

    test('typed the way people say them', () {
      finds('avil milk', 'Avil Milk');
      finds('chicken mandhi', 'Chicken Mandi');
      finds('mandi', 'Mandi');
      finds('kuzhimandi', 'Kuzhimandi');
      finds('alfaham', 'Alfaham');
      finds('shawarma', 'Shawarma');
      finds('sharjah shake', 'Sharjah Shake');
      finds('kothu parotta', 'Kothu Parotta');
      finds('falooda', 'Falooda');
      finds('kozhi pidi', 'Kozhi Pidi');
    });

    test('every food has a unique id and sane numbers', () {
      final ids = <String>{};
      for (final f in foods) {
        expect(ids.add(f.id), isTrue, reason: 'duplicate id ${f.id}');
        expect(f.calories, greaterThan(0), reason: f.name);
        expect(f.servingGrams, greaterThan(0), reason: f.name);
        if (!f.note.startsWith('Typical restaurant or home portion')) continue;
        // Calories should roughly match the macros (4/4/9 kcal per gram).
        final fromMacros = f.proteinG * 4 + f.carbsG * 4 + f.fatG * 9;
        expect(
          (f.calories - fromMacros).abs(),
          lessThan(f.calories * 0.15 + 10),
          reason: '${f.name}: ${f.calories} kcal vs $fromMacros from macros',
        );
      }
    });
  });

  group('Sessions start with one set', () {
    test('startingSets caps the sets per exercise, null keeps the plan', () {
      const planned = [
        PlannedExercise(exerciseId: 'a', targetSets: 4),
        PlannedExercise(exerciseId: 'b', targetSets: 3),
      ];
      List<WorkoutSetLog> build(int? n) =>
          WorkoutAnalytics.buildInitialSetLogsForSession(
            routineId: 'r',
            plannedExercises: planned,
            exerciseById: const {},
            historySessions: const [],
            startingSets: n,
          );
      expect(build(null), hasLength(7));
      final one = build(1);
      expect(one, hasLength(2));
      expect(one.map((s) => s.exerciseId), ['a', 'b']);
      expect(build(5), hasLength(7), reason: 'never more than planned');
    });
  });

  group('Name pop-up', () {
    Future<TextEditingController> open(WidgetTester tester) async {
      final c = TextEditingController(text: 'Chest day');
      String? changed;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NameField(
              controller: c,
              label: 'Workout name',
              onChanged: (v) => changed = v,
            ),
          ),
        ),
      );
      addTearDown(() => expect(changed == null || changed!.isNotEmpty, isTrue));
      return c;
    }

    testWidgets('tapping opens a pop-up, Done saves, no caret is left behind', (
      tester,
    ) async {
      final c = await open(tester);
      expect(
        find.byType(TextField),
        findsNothing,
        reason: 'field itself is not editable',
      );
      await tester.tap(find.byType(NameField));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  Leg day ');
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(c.text, 'Leg day');
      expect(find.text('Leg day'), findsOneWidget);
    });

    testWidgets('Cancel and the keyboard Done key behave', (tester) async {
      final c = await open(tester);
      await tester.tap(find.byType(NameField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ignored');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(c.text, 'Chest day');

      await tester.tap(find.byType(NameField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Pull day');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(c.text, 'Pull day');
    });
  });
}
