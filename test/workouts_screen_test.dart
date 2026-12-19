import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/features/workouts/workouts_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:convert';
import 'dart:io';

void main() {
  late List<Exercise> library;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
    library = (jsonDecode(File('assets/data/exercises.json').readAsStringSync())
            as List)
        .whereType<Map>()
        .map(Exercise.fromMap)
        .toList();
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  Future<void> pump(WidgetTester tester, {Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ProviderScope(
          overrides: [
            bundledExercisesProvider.overrideWith((ref) async => library),
          ],
          child: MaterialApp(theme: AppTheme.dark(), home: const WorkoutsScreen()),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    for (var i = 0; i < 60 && find.text('Plan').evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> openExercises(WidgetTester tester) async {
    await tester.tap(find.text('Exercises'));
    await tester.pumpAndSettle();
  }

  String countText(WidgetTester tester) {
    final f = find.textContaining(RegExp(r'^\d+ exercises?$'));
    return (tester.widget<Text>(f.first)).data!;
  }

  testWidgets('header has one clear Start workout button and three plain tabs',
      (tester) async {
    await pump(tester);
    expect(find.text('Start workout'), findsOneWidget);
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Exercises'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    // The old crowded controls are gone.
    expect(find.byType(SegmentedButton<dynamic>), findsNothing);
    expect(find.text('Start session'), findsNothing);

    // The button sits in the app bar, right of the title, and nothing overlaps it.
    final button = tester.getRect(find.widgetWithText(FilledButton, 'Start workout'));
    final title = tester.getRect(find.text('Workouts'));
    expect(button.left, greaterThan(title.right));
    expect(button.right, lessThanOrEqualTo(390));
    expect(tester.takeException(), isNull);
  });

  testWidgets('library chips switch between gym, home, cardio, warm-up, stretch',
      (tester) async {
    await pump(tester);
    await openExercises(tester);

    for (final label in ['Gym', 'Home', 'Cardio', 'Warm-up', 'Stretch']) {
      expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
    }
    final gymCount = countText(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Cardio'));
    await tester.pumpAndSettle();
    expect(find.textContaining('20 min'), findsWidgets);
    // Cardio has no muscle filter row.
    expect(find.textContaining(RegExp(r'^Chest \d+$')), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Stretch'));
    await tester.pumpAndSettle();
    expect(find.textContaining('hold'), findsWidgets);
    expect(countText(tester), isNot(gymCount));

    await tester.tap(find.widgetWithText(ChoiceChip, 'Warm-up'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Warm-Up'), findsWidgets);
  });

  testWidgets('Advanced shows exercises, and picking it again clears it',
      (tester) async {
    await pump(tester);
    await openExercises(tester);
    final before = countText(tester);
    expect(find.text('Any level'), findsOneWidget);

    await tester.tap(find.text('Any level'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Advanced ('));
    await tester.pumpAndSettle();

    expect(find.text('Advanced'), findsOneWidget);
    final advanced = countText(tester);
    expect(advanced, isNot('0 exercises'));
    expect(advanced, isNot(before));
    expect(find.text('No exercises match'), findsNothing);

    // Tap the same level again: cleared.
    await tester.tap(find.text('Advanced'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Advanced ('));
    await tester.pumpAndSettle();
    expect(find.text('Any level'), findsOneWidget);
    expect(countText(tester), before);
  });

  testWidgets('muscle chips toggle on and off with counts', (tester) async {
    await pump(tester);
    await openExercises(tester);
    final all = countText(tester);

    final chest = find.textContaining(RegExp(r'^Chest \d+$'));
    expect(chest, findsOneWidget);
    await tester.tap(chest);
    await tester.pumpAndSettle();
    final filtered = countText(tester);
    expect(filtered, isNot(all));

    await tester.tap(chest);
    await tester.pumpAndSettle();
    expect(countText(tester), all);
  });

  testWidgets('no match shows a clear empty state that can be reset',
      (tester) async {
    await pump(tester);
    await openExercises(tester);
    await tester.enterText(find.byType(TextField).first, 'zzzqqq');
    await tester.pumpAndSettle();
    expect(find.text('No exercises match'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('No exercises match'), findsNothing);
  });

  testWidgets('category chips start at the left edge and all five are visible',
      (tester) async {
    await pump(tester);
    await openExercises(tester);
    final gym = tester.getRect(find.widgetWithText(ChoiceChip, 'Gym'));
    expect(gym.left, lessThan(30));
    for (final label in ['Gym', 'Home', 'Cardio', 'Warm-up', 'Stretch']) {
      final r = tester.getRect(find.widgetWithText(ChoiceChip, label));
      expect(r.right, lessThanOrEqualTo(390), reason: label);
      expect(r.left, greaterThanOrEqualTo(0), reason: label);
    }
  });

  testWidgets('Plan tab shows today and the week without overflow on a small phone',
      (tester) async {
    await pump(tester, size: const Size(320, 640));
    // Nothing planned yet: one clear next step instead of seven rest days.
    expect(find.text('Set up your week'), findsOneWidget);
    expect(find.text('Choose a split'), findsOneWidget);
    expect(find.text('Build my own'), findsOneWidget);
    expect(find.textContaining('Today:'), findsNothing);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('Starter splits'), findsOneWidget);
    expect(find.text('New routine'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
