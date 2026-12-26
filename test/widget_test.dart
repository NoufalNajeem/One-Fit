import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_motion.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/theme/app_tokens.dart';
import 'package:fit_one/features/progress/progress_screen.dart';
import 'package:fit_one/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'support/contrast.dart';
import 'support/onboarding_helper.dart';

Future<void> _pumpApp(
  WidgetTester tester, {
  bool disableAnimations = false,
  double textScale = 1.0,
}) async {
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        disableAnimations: disableAnimations,
        textScaler: TextScaler.linear(textScale),
      ),
      child: const ProviderScope(child: FitOneApp()),
    ),
  );
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pump(Motion.long);
}

Future<void> _skipOnboarding(WidgetTester tester) async {
  expect(
    find.text('Track steps, food and water in one place.'),
    findsOneWidget,
  );
  await tester.tap(find.text('Get started'));
  await tester.pump(Motion.medium);
  await pickBirthDate(tester);
  await tester.tap(find.text('Next'));
  await tester.pump(Motion.medium);
  await tester.tap(find.text('Skip'));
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

  testWidgets('Empty states render with zero fake numbers', (tester) async {
    await FitStorage.resetForTests();

    // Verify ProgressScreen empty states directly before any logs exist
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: const ProgressScreen(),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();

    expect(find.text('No weigh-ins recorded in this range.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('No step activity recorded yet.'),
      200,
    );
    expect(find.text('No step activity recorded yet.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('No meals logged in this range.'),
      200,
    );
    expect(find.text('No meals logged in this range.'), findsOneWidget);

    // Full app flow: onboarding -> Today -> Water -> Nutrition -> Workouts -> Profile
    await _pumpApp(tester, disableAnimations: true);
    await _skipOnboarding(tester);

    // Today screen shows real 0s and an honest contextual empty state (lunch prompt 12-15h or no workout scheduled)
    expect(find.text('0'), findsWidgets);
    // The contextual card sits below the calories card; scroll to it.
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -800),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final hasWorkoutEmpty = find
        .text('No workout scheduled')
        .evaluate()
        .isNotEmpty;
    final hasMealEmpty = find
        .text('No meals logged yet today')
        .evaluate()
        .isNotEmpty;
    expect(hasWorkoutEmpty || hasMealEmpty, isTrue);
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, 1200),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(
      find.byTooltip('Quick add 250 ml water'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byTooltip('Quick add 250 ml water'));
    await tester.pump(const Duration(milliseconds: 300));

    // Log 250 ml water via quick-add button
    await tester.tap(find.byTooltip('Quick add 250 ml water'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('250', skipOffstage: false), findsOneWidget);
    expect(find.text('Water logged (250 ml)'), findsOneWidget);

    // Switch to Nutrition tab -> verify empty log + Kerala-first popular & 270+ bundled foods
    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('No meals logged yet today.'),
      200,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first,
    );
    expect(find.text('No meals logged yet today.'), findsOneWidget);

    await tester.tap(find.text('Food search'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Puttu'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'Chicken breast');
    await tester.pumpAndSettle();
    expect(find.textContaining('Chicken breast'), findsWidgets);

    // Switch to Workouts tab -> verify bundled free-exercise-db exercises
    await tester.tap(find.text('Workouts'));
    await tester.pumpAndSettle();
    expect(find.text('Start empty workout'), findsOneWidget);
    await tester.tap(find.text('Exercises'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Barbell Bench Press - Medium Grip'), findsOneWidget);

    // Switch to Profile tab -> verify disclaimer & export button
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    // Profile tabs are Progress, Recomp, Settings (last): open Settings.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    final settingsList = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Export data (JSON)'),
      200,
      scrollable: settingsList,
    );
    expect(find.text('Export data (JSON)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining(
        'Fit One gives general wellness guidance, not medical advice.',
      ),
      200,
      scrollable: settingsList,
    );
    expect(
      find.textContaining(
        'Fit One gives general wellness guidance, not medical advice.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'Wide viewport (>600dp) uses NavigationRail and 320dp 2.0x text has no overflow',
    (tester) async {
      await FitStorage.resetForTests();
      tester.view.physicalSize = const Size(840, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _pumpApp(tester, disableAnimations: true);
      await _skipOnboarding(tester);

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      tester.view.physicalSize = const Size(320, 640);
      await _pumpApp(tester, disableAnimations: true, textScale: 2.0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('All primary screens meet accessibility guidelines', (
    tester,
  ) async {
    await FitStorage.resetForTests();
    final handle = tester.ensureSemantics();
    await _pumpApp(tester, disableAnimations: true);

    // Onboarding Welcome
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(
      tester,
      meetsGuideline(const TextContrastExceptOnOrange()),
    );

    await _skipOnboarding(tester);

    // Today
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(
      tester,
      meetsGuideline(const TextContrastExceptOnOrange()),
    );

    // Bottom tabs, plus the sub-tabs inside Workouts and Profile.
    const steps = <(String tab, String? inner)>[
      ('Nutrition', null),
      ('Workouts', null),
      ('Workouts', 'Exercises'),
      ('Workouts', 'History'),
      ('Profile', null),
      ('Profile', 'Progress'),
      ('Profile', 'Recomp'),
    ];
    for (final (tab, inner) in steps) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      if (inner != null) {
        await tester.tap(find.text(inner).first);
        await tester.pumpAndSettle();
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(
        tester,
        meetsGuideline(const TextContrastExceptOnOrange()),
      );
    }

    handle.dispose();
  });

  test('AppTheme light and dark expose FitTokens extension', () {
    expect(AppTheme.dark().extension<FitTokens>(), FitTokens.dark);
    expect(AppTheme.light().extension<FitTokens>(), FitTokens.light);
  });
}
