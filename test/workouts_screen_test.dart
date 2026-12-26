import 'helpers/name_helpers.dart';

import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/catalog_providers.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/features/workouts/workouts_screen.dart';
import 'package:fit_one/core/widgets/muscle_filter_chips.dart';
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
    library = (jsonDecode(
      File('assets/data/exercises.json').readAsStringSync(),
    ) as List).whereType<Map>().map(Exercise.fromMap).toList();
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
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
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: const WorkoutsScreen(),
          ),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    for (var i = 0; i < 60 && find.text('Plan').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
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

  testWidgets(
    'Plan has Start empty workout, the round Start button and three plain tabs',
    (tester) async {
      await pump(tester);
      expect(find.text('Start empty workout'), findsOneWidget);
      expect(find.text('Plan'), findsOneWidget);
      expect(find.text('Exercises'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      // The small round Start button sits at the bottom right.
      expect(find.byTooltip('Start workout'), findsOneWidget);
      final fab = tester.getRect(find.byType(FloatingActionButton));
      expect(fab.width, 56);
      expect(fab.center.dx, greaterThan(300));
      expect(find.byType(SegmentedButton<dynamic>), findsNothing);
      final start = tester.getRect(find.text('Start empty workout'));
      expect(start.top, lessThan(200));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'library chips switch between gym, home, cardio, warm-up, stretch',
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
    },
  );

  testWidgets('Advanced shows exercises, and picking it again clears it', (
    tester,
  ) async {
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

  testWidgets('no match shows a clear empty state that can be reset', (
    tester,
  ) async {
    await pump(tester);
    await openExercises(tester);
    await tester.enterText(find.byType(TextField).first, 'zzzqqq');
    await tester.pumpAndSettle();
    expect(find.text('No exercises match'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('No exercises match'), findsNothing);
  });

  testWidgets('category chips start at the left edge and all six are visible', (
    tester,
  ) async {
    await pump(tester);
    await openExercises(tester);
    final first = tester.getRect(
      find.widgetWithText(ChoiceChip, 'Strength training'),
    );
    expect(first.left, lessThan(30));
    for (final label in [
      'Strength training',
      'Gym',
      'Home',
      'Cardio',
      'Warm-up',
      'Stretch',
    ]) {
      final r = tester.getRect(find.widgetWithText(ChoiceChip, label));
      expect(r.right, lessThanOrEqualTo(390), reason: label);
      expect(r.left, greaterThanOrEqualTo(0), reason: label);
    }
  });

  testWidgets(
    'Plan tab shows today and the week without overflow on a small phone',
    (tester) async {
      await pump(tester, size: const Size(320, 640));
      // Nothing planned yet: one clear next step instead of seven rest days.
      expect(find.text('Set up your week'), findsOneWidget);
      expect(find.text('Choose a split'), findsOneWidget);
      expect(find.text('Build my own'), findsOneWidget);
      expect(find.textContaining('Today:'), findsNothing);
      expect(find.text('Start empty workout'), findsOneWidget);
      expect(find.text('Starter splits'), findsOneWidget);
      expect(find.text('New routine'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('This week'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      expect(find.text('This week'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('This week shows only today until expanded', (tester) async {
    // Tall enough that the lazy list builds all seven days at once.
    await pump(tester, size: const Size(390, 3000));
    final collapsed = find.byType(CircleAvatar).evaluate().length;
    expect(find.byTooltip('Show all 7 days'), findsOneWidget);
    expect(find.text('Today'), findsWidgets);
    await tester.tap(find.byTooltip('Show all 7 days'));
    await tester.pumpAndSettle();
    expect(find.byType(CircleAvatar).evaluate().length, collapsed + 6);
    await tester.tap(find.byTooltip('Show only today'));
    await tester.pumpAndSettle();
    expect(find.byType(CircleAvatar).evaluate().length, collapsed);
  });

  testWidgets('New routine has a search box and body-part chips', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('New routine'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add exercises').first);
    await tester.pumpAndSettle();
    expect(find.byType(MuscleFilterChips), findsOneWidget);
    expect(find.text('All parts'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(MuscleFilterChips),
        matching: find.text('Legs'),
      ),
    );
    await tester.pumpAndSettle();
    // Each result card shows "muscle · equipment · level".
    final subtitles = tester
        .widgetList<Text>(find.textContaining(' · '))
        .map((t) => t.data!)
        .toList();
    expect(subtitles, isNotEmpty);
    for (final sub in subtitles) {
      expect(sub, startsWith('Legs · '));
    }

    await tester.enterText(
      find.widgetWithText(TextField, 'Search exercise, muscle or equipment'),
      'zzzz',
    );
    await tester.pumpAndSettle();
    expect(find.text('No exercise found'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Strength training lists strength exercises by body part', (
    tester,
  ) async {
    await pump(tester, size: const Size(390, 2400));
    await openExercises(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Strength training'));
    await tester.pumpAndSettle();
    // Section headers per body part, chest first.
    expect(find.text('Chest'), findsWidgets);
    final headers = tester
        .widgetList<Semantics>(
          find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.header == true,
          ),
        )
        .length;
    expect(headers, greaterThan(1));
    // No jumps or sprints in the strength list.
    expect(find.textContaining('Jump'), findsNothing);
    // Picking a body part shows just that part, without section headers.
    await tester.tap(find.textContaining('Legs').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a saved routine can be edited and keeps its id', (tester) async {
    await pump(tester, size: const Size(390, 2400));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(WorkoutsScreen)),
    );
    final ids = library
        .where((e) => e.category == WorkoutCategory.gym)
        .take(2)
        .map((e) => e.id)
        .toList();
    await tester.runAsync(
      () => c
          .read(routinesProvider.notifier)
          .saveRoutine(
            WorkoutRoutine(
              id: 'r1',
              name: 'Pull/Monday',
              exerciseIds: ids,
              weekdays: const [1],
              preferredHour: 18,
              preferredMinute: 0,
              createdAt: DateTime(2026, 12, 1),
              completedCount: 3,
            ),
          ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit routine'));
    await tester.pumpAndSettle();
    expect(find.text('Edit routine'), findsOneWidget);
    await setName(tester, 'Routine name', 'Pull day');
    await tester.runAsync(() async {
      await tester.tap(find.text('Save changes'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    final r = c.read(routinesProvider).firstWhere((r) => r.id == 'r1');
    expect(r.name, 'Pull day');
    expect(r.exerciseIds, ids);
    expect(r.completedCount, 3);
  });
}
