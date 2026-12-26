import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/health_calculators.dart';
import 'package:fit_one/core/utils/profile_edit.dart';
import 'package:fit_one/features/nutrition/nutrition_screen.dart';
import 'package:fit_one/features/onboarding/onboarding_screen.dart';
import 'package:fit_one/features/shell/app_shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'support/onboarding_helper.dart';

/// Round 43: every screen opens cleanly for every goal, and the calculator
/// shows each goal's own protein.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await FitStorage.init(inMemoryForTests: true);
  });

  UserProfile person(GoalType goal) => UserProfile.initial().copyWith(
    name: 'Test',
    sex: BiologicalSex.male,
    birthYear: 2000,
    weightKg: goal == GoalType.weightGain ? 52 : 74.5,
    heightCm: 170,
    goalType: goal,
    goalPace: GoalPace.moderate,
    // A stale Recomp cut, like the phone that showed the bug.
    bodyGoal: BodyGoal.cut,
    activityLevel: ActivityLevel.moderate,
    onboardingComplete: true,
  );

  Future<void> settle(WidgetTester tester, [int n = 5]) async {
    for (var i = 0; i < n; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  Future<ProviderContainer> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(400, 900),
          disableAnimations: true,
        ),
        child: ProviderScope(
          child: MaterialApp(theme: AppTheme.light(), home: home),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await settle(tester, 8);
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  Finder nav(String s) =>
      find.descendant(of: find.byType(NavigationBar), matching: find.text(s));

  for (final goal in GoalType.values) {
    testWidgets('every tab opens cleanly: ${goal.short}', (tester) async {
      await tester.runAsync(() async {
        await FitStorage.resetForTests();
        await FitStorage.saveProfile(person(goal));
        await FitStorage.savePermissionsPrompted();
        await FitStorage.saveCycleAutoOnDone();
      });
      await pump(tester, const AppShell());
      expect(tester.takeException(), isNull, reason: 'Today');
      final tabs = {
        'Nutrition': ['Daily log', 'Food search', 'Your diet', 'Calculator'],
        'Workouts': ['Plan', 'Exercises', 'History'],
        'Profile': ['Progress', 'Recomp', 'Settings', 'Guide'],
      };
      for (final e in tabs.entries) {
        await tester.tap(nav(e.key));
        await settle(tester);
        expect(tester.takeException(), isNull, reason: e.key);
        for (final sub in e.value) {
          final f = find.widgetWithText(Tab, sub);
          await tester.tap(
            f.evaluate().isEmpty ? find.text(sub).first : f.first,
          );
          await settle(tester);
          expect(tester.takeException(), isNull, reason: '${e.key} > $sub');
        }
      }
      await tester.tap(nav('Today'));
      await settle(tester);
      expect(tester.takeException(), isNull, reason: 'back to Today');
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    });
  }

  testWidgets('calculator: protein and its line change with each goal', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await FitStorage.resetForTests();
      await FitStorage.saveProfile(person(GoalType.fatLoss));
    });
    final c = await pump(tester, const Scaffold(body: NutritionScreen()));
    await tester.tap(find.text('Calculator'));
    await settle(tester);
    final seen = <String, String>{};
    final nf = NumberFormat.decimalPattern();
    for (final goal in GoalType.values) {
      await tester.tap(find.widgetWithText(ChoiceChip, goal.short));
      await settle(tester, 3);
      // What the screen should show: the plan for that goal, with the
      // Recomp goal following it.
      final saved = c.read(userProfileProvider);
      final want = HealthCalculators.buildNutritionPlan(
        ProfileEdit.normalise(
          saved,
          saved.copyWith(
            goalType: goal,
            goalPace: GoalPace.fitFor(goal, saved.goalPace),
          ),
        ),
      );
      expect(
        find.text('${want.proteinGrams.round()} g'),
        findsWidgets,
        reason: goal.name,
      );
      expect(
        find.text(want.proteinPlan.reason),
        findsOneWidget,
        reason: goal.name,
      );
      expect(
        find.text(nf.format(want.targetCalories.round())),
        findsOneWidget,
        reason: goal.name,
      );
      seen[goal.name] = want.proteinPlan.reason;
    }
    // Five goals, five different protein lines.
    expect(seen.values.toSet().length, 5);
    expect(seen['lose'], isNot(contains('Fat loss while keeping muscle')));
  });

  testWidgets('setup: an underweight person cannot pick a losing goal', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await FitStorage.resetForTests();
      await FitStorage.saveProfile(
        UserProfile.initial().copyWith(
          weightKg: 45,
          heightCm: 165,
          sex: BiologicalSex.female,
        ),
      );
    });
    await pump(tester, const OnboardingScreen());
    await tester.tap(find.text('Get started'));
    await settle(tester);
    await pickBirthDate(tester);
    await tester.tap(find.text('Next'));
    await settle(tester);
    await tester.tap(find.text('Lose weight'));
    await settle(tester);
    expect(find.textContaining('not advised'), findsOneWidget);
    final next = tester.widget<FilledButton>(
      find.ancestor(of: find.text('Next'), matching: find.byType(FilledButton)),
    );
    expect(next.onPressed, isNull);
    await tester.tap(find.text('Gain weight'));
    await settle(tester);
    expect(find.textContaining('not advised'), findsNothing);
  });
}
