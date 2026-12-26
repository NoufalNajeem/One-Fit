import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/services/progress_photo_service.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_motion.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/widgets/value_adjuster.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:fit_one/features/profile/profile_screen.dart';
import 'package:fit_one/features/progress/progress_screen.dart';
import 'package:fit_one/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'support/onboarding_helper.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

class _FakeSource implements PhotoSource {
  _FakeSource(this.path);
  final String path;
  @override
  Future<String?> pick(PhotoOrigin origin) async => path;
}

UserProfile _profile({
  GoalType goal = GoalType.lose,
  double weight = 74,
  double? goalKg = 70,
  int adj = 0,
}) => UserProfile(
  name: 'Noufal Najeem',
  birthYear: DateTime.now().year - 28,
  sex: BiologicalSex.male,
  heightCm: 172,
  weightKg: weight,
  activityLevel: ActivityLevel.moderate,
  goalType: goal,
  goalWeightKg: goalKg,
  calorieAdjustmentKcal: adj,
  onboardingComplete: true,
);

Future<void> _seedWeights(List<(int daysAgo, double kg)> points) async {
  final now = DateTime.now();
  for (final (d, kg) in points) {
    final at = now.subtract(Duration(days: d));
    await FitStorage.upsertWeightEntry(
      WeightEntry(
        dateKey: FitStorage.dateKey(at),
        weightKg: kg,
        recordedAt: at,
      ),
    );
  }
}

Future<void> _settle(WidgetTester tester, {int ms = 80}) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
  await tester.pumpAndSettle();
}

Future<void> _waitUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  late Directory tmp;
  late List<FoodItem> foods;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    foods = (jsonDecode(
      File('assets/data/foods.json').readAsStringSync(),
    ) as List).whereType<Map>().map(FoodItem.fromMap).toList();
  });

  setUp(() async {
    await FitStorage.resetForTests();
    tmp = Directory.systemTemp.createTempSync('fit_one_r9_');
  });
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  void phone(WidgetTester tester, {Size size = const Size(390, 900)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  List<Override> overrides() {
    final png = File('${tmp.path}/pick.png')..writeAsBytesSync(_png);
    return [
      photoSourceProvider.overrideWithValue(_FakeSource(png.path)),
      photoStoreProvider.overrideWithValue(
        ProgressPhotoStore(
          baseDir: () async => Directory('${tmp.path}/photos'),
        ),
      ),
      avatarStoreProvider.overrideWithValue(
        ProgressPhotoStore(
          baseDir: () async => Directory('${tmp.path}/avatar'),
        ),
      ),
      bundledFoodsProvider.overrideWith((ref) async => foods),
    ];
  }

  Future<ProviderContainer> pumpWidget(WidgetTester tester, Widget home) async {
    phone(tester);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ProviderScope(
          overrides: overrides(),
          child: MaterialApp(theme: AppTheme.dark(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  testWidgets('type-or-tap control: tap +/-, type a value, stays in range', (
    tester,
  ) async {
    var value = 70.0;
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ValueAdjuster(
              label: 'Weight',
              value: value,
              min: 30,
              max: 100,
              step: 0.5,
              valueText: '${value.toStringAsFixed(1)} kg',
              inputText: value.toStringAsFixed(1),
              inputSuffix: 'kg',
              parseInput: (t) => double.tryParse(t),
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Increase Weight'));
    await tester.pump();
    expect(value, 70.5);
    await tester.tap(find.byTooltip('Decrease Weight'));
    await tester.pump();
    await tester.tap(find.byTooltip('Decrease Weight'));
    await tester.pump();
    expect(value, 69.5);

    await tester.tap(find.text('69.5 kg'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '82.4');
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(value, 82.4);

    // Out-of-range typing is clamped, junk is rejected.
    await tester.tap(find.text('82.4 kg'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '500');
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(value, 100);

    await tester.tap(find.text('100.0 kg'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '.');
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a number'), findsOneWidget);
    expect(value, 100);
    // Plus does nothing at the top of the range.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Increase Weight'), warnIfMissed: false);
    await tester.pump();
    expect(value, 100);
  });

  testWidgets('first-time setup: typed weight, goal weight and a saved plan', (
    tester,
  ) async {
    phone(tester, size: const Size(390, 1100));
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ProviderScope(overrides: overrides(), child: const FitOneApp()),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump(Motion.long);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(FitOneApp)),
    );

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await pickBirthDate(tester);

    // About you: type the weight instead of dragging the slider.
    await tester.tap(find.text('70.0 kg'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '82',
    );
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(find.text('82.0 kg'), findsOneWidget);
    await tester.tap(find.byTooltip('Increase Weight'));
    await tester.pump();
    expect(find.text('82.5 kg'), findsOneWidget);
    await tester.tap(find.byTooltip('Decrease Weight'));
    await tester.pump();

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Goal step: maintenance has no goal weight, losing weight suggests one.
    expect(find.text('Goal weight'), findsNothing);
    await tester.tap(find.text('Lose weight'));
    await tester.pumpAndSettle();
    expect(find.text('Goal weight'), findsOneWidget);
    expect(find.text('77.0 kg'), findsOneWidget); // 5 kg below 82
    expect(find.textContaining('About 11 weeks'), findsOneWidget);
    await tester.tap(find.byTooltip('Decrease Goal weight'));
    await tester.pump();
    expect(find.text('76.5 kg'), findsOneWidget);

    await tester.tap(find.text('Next')); // activity
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next')); // permissions
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next')); // summary
    await tester.pumpAndSettle();
    expect(find.text('Goal weight'), findsOneWidget);
    expect(find.textContaining('76.5 kg'), findsWidgets);

    await tester.tap(find.text('Start'));
    await _waitUntil(
      tester,
      () => container.read(userProfileProvider).onboardingComplete,
    );
    final saved = container.read(userProfileProvider);
    expect(saved.weightKg, 82);
    expect(saved.goalType, GoalType.lose);
    expect(saved.goalWeightKg, 76.5);
    expect(FitStorage.loadProfile().goalWeightKg, 76.5);
  });

  testWidgets(
    'Progress shows goal progress and offers maintenance once reached',
    (tester) async {
      await FitStorage.saveProfile(_profile(weight: 74, goalKg: 70));
      await _seedWeights([(40, 80), (20, 77), (0, 74)]);
      final container = await pumpWidget(
        tester,
        const ProgressScreen(embedded: true),
      );

      expect(find.text('Goal weight'), findsOneWidget);
      expect(find.textContaining('74.0 kg now, goal 70.0 kg'), findsOneWidget);
      expect(find.textContaining('4.0 kg to go'), findsOneWidget);
      expect(find.text('Maintain this weight'), findsNothing);

      await container
          .read(weightEntriesProvider.notifier)
          .logWeight(weightKg: 69.8);
      await tester.pumpAndSettle();
      expect(find.textContaining('You reached 70.0 kg'), findsOneWidget);
      await tester.tap(find.text('Maintain this weight'));
      await _settle(tester);

      final p = container.read(userProfileProvider);
      expect(p.goalType, GoalType.maintain);
      expect(p.goalWeightKg, isNull);
      expect(p.calorieAdjustmentKcal, 0);
      expect(find.text('Goal weight'), findsNothing);
    },
  );

  testWidgets('weekly check-in can lower today\'s calorie target in one tap', (
    tester,
  ) async {
    await FitStorage.saveProfile(_profile(weight: 80, goalKg: 74));
    // Four flat weeks on a fat-loss goal: stalled, so eat a little less.
    await _seedWeights([(27, 80), (20, 80.1), (13, 79.9), (6, 80), (0, 80)]);
    final container = await pumpWidget(
      tester,
      const ProgressScreen(embedded: true),
    );

    expect(
      find.textContaining('Weekly check-in: Progress has stalled'),
      findsOneWidget,
    );
    final before = container.read(nutritionPlanProvider).targetCalories;

    await tester.tap(find.text('Eat 150 kcal less a day'));
    await _settle(tester);

    expect(container.read(userProfileProvider).calorieAdjustmentKcal, -150);
    final after = container.read(nutritionPlanProvider);
    expect(after.targetCalories, closeTo(before - 150, 0.5));
    expect(find.textContaining('Daily target is now'), findsOneWidget);
    expect(find.textContaining('weekly tweak of -150 kcal'), findsOneWidget);
  });

  testWidgets('profile: picture, four tabs, and the creator credit', (
    tester,
  ) async {
    await FitStorage.saveProfile(_profile());
    final container = await pumpWidget(tester, const ProfileScreen());

    for (final t in ['Settings', 'Progress', 'Recomp', 'Guide']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('Noufal Najeem'), findsWidgets);
    final tabTexts = tester
        .widgetList<Tab>(find.byType(Tab))
        .map((t) => t.text)
        .toList();
    expect(tabTexts, ['Progress', 'Recomp', 'Settings', 'Guide']);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    // Credit and version at the bottom of Settings.
    final settingsList = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Created by Noufal Najeem'),
      300,
      scrollable: settingsList,
    );
    expect(find.text('Created by Noufal Najeem'), findsOneWidget);
    expect(find.textContaining('Fit One v1.0.'), findsOneWidget);
    expect(find.textContaining('free-exercise-db'), findsOneWidget);

    // Add a profile picture from the gallery.
    await tester.scrollUntilVisible(
      find.byType(ProfileScreen),
      -300,
      scrollable: settingsList,
    );
    await tester.tap(find.bySemanticsLabel('Profile picture. Tap to change.'));
    await tester.pumpAndSettle();
    expect(find.text('Take a photo'), findsOneWidget);
    expect(find.text('Remove photo'), findsNothing);
    await tester.tap(find.text('Choose from gallery'));
    await _waitUntil(
      tester,
      () => container.read(userProfileProvider).avatarFileName != null,
    );

    final name = container.read(userProfileProvider).avatarFileName!;
    final file = File('${tmp.path}/avatar/$name');
    expect(file.existsSync(), isTrue);
    expect(FitStorage.loadProfile().avatarFileName, name);

    // Changing it keeps only one file; removing deletes it.
    await tester.tap(find.bySemanticsLabel('Profile picture. Tap to change.'));
    await tester.pumpAndSettle();
    expect(find.text('Remove photo'), findsOneWidget);
    await tester.tap(find.text('Remove photo'));
    await _waitUntil(
      tester,
      () =>
          container.read(userProfileProvider).avatarFileName == null &&
          !file.existsSync(),
    );
    expect(file.existsSync(), isFalse);
  });

  testWidgets('food sheet: adjust the number of items or type the weight', (
    tester,
  ) async {
    final container = await pumpWidget(
      tester,
      const Scaffold(body: NutritionScreen()),
    );
    await tester.tap(find.text('Food search'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 60 && find.byType(TextField).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
    await tester.enterText(find.byType(TextField).first, 'eggs whole');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Eggs, whole').first);
    await tester.pumpAndSettle();

    expect(find.text('How much?'), findsOneWidget);
    expect(find.text('2'), findsWidgets); // 2 eggs by default
    expect(find.text('Amount (eggs)'), findsOneWidget);
    expect(find.textContaining('1 serving = 2 large eggs'), findsOneWidget);

    await tester.tap(find.byTooltip('More eggs'));
    await tester.pumpAndSettle();
    expect(find.text('3'), findsWidgets);
    expect(find.textContaining('1.5 servings'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.widgetWithText(TextField, '150'))
          .controller!
          .text,
      '150',
    );

    // Type a weight: 200 g is 4 eggs.
    await tester.enterText(find.widgetWithText(TextField, '150'), '200');
    await tester.pumpAndSettle();
    expect(find.text('4'), findsWidgets);
    expect(find.textContaining('2 servings'), findsOneWidget);

    await tester.tap(find.text('Log food'));
    await _settle(tester, ms: 120);
    final logged = container.read(foodLogProvider);
    expect(logged, hasLength(1));
    expect(logged.single.servings, closeTo(2.0, 0.001));
    expect(
      logged.single.calories,
      closeTo(
        foods.firstWhere((f) => f.name.startsWith('Eggs, whole')).calories * 2,
        1,
      ),
    );
  });
}
