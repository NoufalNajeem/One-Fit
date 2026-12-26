import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_motion.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/features/recomp/recomp_screen.dart';
import 'package:fit_one/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'support/onboarding_helper.dart';

Future<void> _pumpRecomp(WidgetTester tester) async {
  // Tall viewport so lazily built list children and the sheet's buttons exist.
  tester.view.physicalSize = const Size(420, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(body: RecompScreen()),
      ),
    ),
  );
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
}

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(RecompScreen)));

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  setUp(() async {
    await FitStorage.resetForTests();
  });

  testWidgets('empty state asks for a waist and shows no fake numbers', (
    tester,
  ) async {
    await _pumpRecomp(tester);
    expect(
      find.text('Add your waist to see your starting point'),
      findsOneWidget,
    );
    expect(find.text('Add measurements'), findsOneWidget);
    expect(find.text('Skinny-fat to muscular'), findsOneWidget);
    // No goal chosen yet: no targets, training or check-in cards.
    expect(find.text('Your daily targets'), findsNothing);
    expect(find.text('No measurements yet.', findRichText: true), findsNothing);
  });

  testWidgets('choosing a goal updates the shared calorie and protein plan', (
    tester,
  ) async {
    await _pumpRecomp(tester);
    final container = _container(tester);
    final before = container.read(nutritionPlanProvider);

    await tester.tap(find.text('Skinny-fat to muscular'));
    await _settle(tester);

    final profile = container.read(userProfileProvider);
    expect(profile.bodyGoal, BodyGoal.recomp);
    expect(profile.goalType, GoalType.maintain);

    final after = container.read(nutritionPlanProvider);
    expect(after.proteinGrams, greaterThan(before.proteinGrams));
    expect(after.targetCalories, closeTo(after.tdee, 0.5));

    expect(find.text('Your daily targets'), findsOneWidget);
    expect(find.text('Your training plan'), findsOneWidget);
    expect(find.textContaining('Plan updated:'), findsOneWidget);
  });

  testWidgets('tapping the chosen goal again clears it', (tester) async {
    await _pumpRecomp(tester);
    final container = _container(tester);
    await tester.tap(find.text('Lose fat, keep muscle'));
    await _settle(tester);
    expect(container.read(userProfileProvider).bodyGoal, BodyGoal.cut);
    expect(container.read(userProfileProvider).goalType, GoalType.fatLoss);

    await tester.tap(find.text('Lose fat, keep muscle'));
    await _settle(tester);
    expect(container.read(userProfileProvider).bodyGoal, isNull);
    expect(container.read(userProfileProvider).goalType, GoalType.maintain);
    expect(find.text('Your daily targets'), findsNothing);
    expect(find.textContaining('Goal cleared'), findsOneWidget);
  });

  testWidgets('cut goal lowers calories below maintenance', (tester) async {
    await _pumpRecomp(tester);
    final container = _container(tester);
    await tester.tap(find.text('Lose fat, keep muscle'));
    await _settle(tester);
    final plan = container.read(nutritionPlanProvider);
    expect(plan.targetCalories, lessThan(plan.tdee));
    expect(container.read(userProfileProvider).goalType, GoalType.fatLoss);
  });

  testWidgets('measurement sheet validates, saves and updates the assessment', (
    tester,
  ) async {
    await _pumpRecomp(tester);
    final container = _container(tester);

    await tester.tap(find.text('Add measurements'));
    await tester.pumpAndSettle();
    expect(find.text('Log measurements'), findsOneWidget);

    // Empty waist is rejected.
    await tester.tap(find.text('Save measurements'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your waist'), findsOneWidget);
    expect(container.read(bodyMeasurementsProvider), isEmpty);

    // Out-of-range waist is rejected.
    await tester.enterText(
      find.widgetWithText(TextField, 'Waist (required)'),
      '300',
    );
    await tester.tap(find.text('Save measurements'));
    await tester.pumpAndSettle();
    expect(find.text('Enter 40-200 cm'), findsOneWidget);

    // Valid waist saves.
    await tester.enterText(
      find.widgetWithText(TextField, 'Waist (required)'),
      '95',
    );
    await tester.tap(find.text('Save measurements'));
    await _settle(tester);

    final saved = container.read(bodyMeasurementsProvider);
    expect(saved, hasLength(1));
    expect(saved.single.waistCm, 95);
    expect(
      find.text('Add your waist to see your starting point'),
      findsNothing,
    );
    expect(find.text('Update measurements'), findsOneWidget);
    expect(find.text('Waist to height'), findsOneWidget);
  });

  testWidgets('under-18 users cannot pick a fat-loss or bulk goal', (
    tester,
  ) async {
    final year = DateTime.now().year;
    await FitStorage.saveProfile(
      UserProfile.initial().copyWith(birthYear: year - 16),
    );
    await _pumpRecomp(tester);
    expect(find.textContaining('are for 18 and over'), findsOneWidget);

    final container = _container(tester);
    await tester.tap(find.text('Lose fat, keep muscle'), warnIfMissed: false);
    await _settle(tester);
    expect(container.read(userProfileProvider).bodyGoal, isNull);
  });

  testWidgets('Recomp tab is reachable from the app shell without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: ProviderScope(child: FitOneApp()),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pump(Motion.long);
    await tester.tap(find.text('Get started'));
    await tester.pump(Motion.medium);
    await pickBirthDate(tester);
    await tester.tap(find.text('Next'));
    await tester.pump(Motion.medium);
    await tester.tap(find.text('Skip'));
    await _settle(tester);

    // Four tabs only: Progress and Recomp now live inside Profile.
    final bar = find.byType(NavigationBar);
    for (final label in ['Today', 'Nutrition', 'Workouts', 'Profile']) {
      expect(
        find.descendant(of: bar, matching: find.text(label)),
        findsOneWidget,
      );
    }
    for (final gone in ['Progress', 'Recomp']) {
      expect(find.descendant(of: bar, matching: find.text(gone)), findsNothing);
    }

    // The quick-add button is a regular-size circle, not a huge square.
    final fab = tester.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    expect(fab.shape, isA<CircleBorder>());
    expect(
      tester.getSize(find.byType(FloatingActionButton)).width,
      lessThanOrEqualTo(60),
    );

    // Recomp is a tab inside Profile, below the app bar (never under the
    // status bar).
    await tester.tap(find.descendant(of: bar, matching: find.text('Profile')));
    await _settle(tester);
    await tester.tap(find.text('Recomp'));
    await _settle(tester);
    expect(find.text('Your starting point'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Your starting point')).dy,
      greaterThan(tester.getBottomLeft(find.text('Profile').first).dy),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Skinny-fat to muscular'));
    await _settle(tester);
    await tester.scrollUntilVisible(
      find.text('Eating for recomp, Kerala style'),
      300,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
    expect(tester.takeException(), isNull);

    // Progress is a tab inside Profile too.
    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('Progress'));
    await _settle(tester);
    expect(find.text('Your progress'), findsOneWidget);
    expect(find.text('Log weight'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
