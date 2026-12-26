import 'package:fit_one/core/models/fitness_models.dart';
import 'package:fit_one/core/providers/fit_providers.dart';
import 'package:fit_one/core/storage/fit_storage.dart';
import 'package:fit_one/core/theme/app_theme.dart';
import 'package:fit_one/core/utils/coach_engine.dart';
import 'package:fit_one/core/utils/coach_hello.dart';
import 'package:fit_one/core/utils/coach_places.dart';
import 'package:fit_one/core/utils/coach_skills.dart';
import 'package:fit_one/core/utils/energy_balance.dart';
import 'package:fit_one/features/shell/app_shell.dart';
import 'package:fit_one/features/today/daily_summary.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'support/kai_fixture.dart';

/// Round 45: one rule for meal times, log times that follow the meal, the
/// calorie balance in the Guide and from Kai, and Kai opening any page.
void main() {
  group('meal times', () {
    test('one rule for every hour', () {
      final want = <int, MealSlot>{
        for (var h = 0; h < 4; h++) h: MealSlot.snack,
        for (var h = 4; h < 11; h++) h: MealSlot.breakfast,
        for (var h = 11; h < 16; h++) h: MealSlot.lunch,
        for (var h = 16; h < 19; h++) h: MealSlot.snack,
        for (var h = 19; h < 24; h++) h: MealSlot.dinner,
      };
      for (final e in want.entries) {
        expect(MealSlot.forHour(e.key), e.value, reason: '${e.key}:00');
        // Kai uses the same rule.
        expect(
          CoachSkills.mealFor(DateTime(2026, 12, 25, e.key)),
          e.value,
          reason: 'Kai ${e.key}:00',
        );
      }
      // The Today bubble too ("Log your lunch").
      final tip = CoachHello.tips(
        name: 'A',
        hour: 17,
        kcalLeft: 900,
        proteinLeft: 40,
        anyFoodLogged: false,
        waterMl: 0,
        waterGoalMl: 2000,
        steps: 0,
        stepGoal: 8000,
      ).map((t) => t.text).join('|');
      expect(tip, contains('Log your snack'));
      expect(MealSlot.breakfast.window, '4 AM to 11 AM');
    });

    test('the saved time follows the meal', () {
      final now = DateTime(2026, 12, 25, 15, 20);
      final today = DateTime(2026, 12, 25);
      // The meal of the moment: now.
      expect(MealSlot.logTime(MealSlot.lunch, today, now), now);
      // A meal already past today: its usual time.
      expect(
        MealSlot.logTime(MealSlot.breakfast, today, now),
        DateTime(2026, 12, 25, 8, 20),
      );
      // A meal still to come today: now (planning ahead).
      expect(MealSlot.logTime(MealSlot.dinner, today, now), now);
      // Another day: the usual time on that day.
      expect(
        MealSlot.logTime(MealSlot.dinner, DateTime(2026, 12, 23), now),
        DateTime(2026, 12, 23, 20, 20),
      );
      // A late-night snack after midnight stays at its real time.
      final late = DateTime(2026, 12, 26, 0, 40);
      expect(
        MealSlot.logTime(MealSlot.snack, DateTime(2026, 12, 26), late),
        late,
      );
    });
  });

  group('Kai finds pages', () {
    final d = KaiFixture().data();

    CoachPlace? opened(CoachReply r) => r.actions
        .where((a) => a.kind == CoachActionKind.openPlace)
        .map((a) => a.place)
        .firstOrNull;

    test('every page has words and a description', () {
      for (final p in CoachPlace.values) {
        expect(CoachPlaces.describe(p), isNotEmpty, reason: p.name);
      }
    });

    test('questions open the right page', () {
      final cases = <String, CoachPlace>{
        'open settings': CoachPlace.settings,
        'where is the calculator': CoachPlace.calculator,
        'take me to the guide': CoachPlace.guide,
        'where can i find my workout history': CoachPlace.workoutHistory,
        'open daily summary': CoachPlace.dailySummary,
        'where do i change dark mode': CoachPlace.settings,
        'open my diet plan': CoachPlace.yourDiet,
        'go to recomp': CoachPlace.recomp,
        'how do i change my goal': CoachPlace.calculator,
        'show me the guide': CoachPlace.guide,
        'where is the app tour': CoachPlace.tour,
        'how do i edit profile': CoachPlace.editProfile,
      };
      for (final e in cases.entries) {
        final r = CoachEngine.answer(e.key, d);
        expect(opened(r), e.value, reason: e.key);
      }
    });

    test('"show me chest exercises" still lists exercises', () {
      final r = CoachEngine.answer('show me chest exercises', d);
      expect(opened(r), isNull);
    });

    test('how-to answers carry a button to their page', () {
      final r = CoachEngine.answer('how do i log food', d);
      expect(r.title, 'Logging food');
      expect(opened(r), CoachPlace.foodSearch);
    });
  });

  group('Kai: deficit or surplus', () {
    final base = KaiFixture().data();
    final profile = UserProfile.initial().copyWith(
      weightKg: 74.5,
      heightCm: 170,
      birthYear: 2000,
      sex: BiologicalSex.male,
    );
    EnergyDay day(int i, double eaten, {DateTime? now}) => EnergyBalance.day(
      day: DateTime(2026, 12, 21 + i),
      profile: profile,
      steps: 7000,
      foods: [
        FoodLogEntry(
          id: 'f$i',
          foodId: 'x',
          foodName: 'Meal',
          servingLabel: '1',
          mealSlot: MealSlot.lunch,
          servings: 1,
          calories: eaten,
          proteinG: 30,
          carbsG: 60,
          fatG: 10,
          loggedAt: DateTime(2026, 12, 21 + i, 13),
        ),
      ],
      sessions: const [],
      now: now,
    );

    CoachData withBalance() {
      final week = EnergyPeriod(
        start: DateTime(2026, 12, 21),
        end: DateTime(2026, 12, 27),
        days: [for (var i = 0; i < 4; i++) day(i, 1700)],
      );
      return CoachData(
        name: base.name,
        now: DateTime(2026, 12, 24, 15),
        goal: GoalType.fatLoss,
        kcalTarget: base.kcalTarget,
        proteinTarget: base.proteinTarget,
        carbsTarget: base.carbsTarget,
        fatTarget: base.fatTarget,
        kcalEaten: 1700,
        proteinEaten: 30,
        carbsEaten: 60,
        fatEaten: 10,
        foodLogs: const [],
        waterMl: 0,
        waterGoalMl: 2000,
        steps: 7000,
        stepGoal: 8000,
        stepSource: 'phone',
        activeMinutes: 30,
        burnedKcal: 300,
        energyToday: day(3, 1700, now: DateTime(2026, 12, 24, 15)),
        energyWeek: week,
        energyMonth: week,
        plannedDaily: -500,
      );
    }

    test('numbers for today and the week, with buttons to the pages', () {
      final r = CoachEngine.answer('am i in a deficit?', withBalance());
      expect(r.title, 'Calorie balance');
      expect(r.text, contains('Today so far'));
      expect(r.text, contains('This week'));
      expect(r.text, contains('-500 kcal a day'));
      final places = r.actions.map((a) => a.place).toSet();
      expect(
        places,
        containsAll([
          CoachPlace.dailySummary,
          CoachPlace.balanceWeek,
          CoachPlace.balanceMonth,
        ]),
      );
      final m = CoachEngine.answer('my surplus this month', withBalance());
      expect(m.text, contains('This month'));
    });

    test('without food logged it explains and points to the page', () {
      final r = CoachEngine.answer('calorie deficit', base);
      expect(r.text, contains('Log what you eat'));
      expect(r.actions.single.place, CoachPlace.dailySummary);
    });
  });

  group('pages open where Kai points', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      GoogleFonts.config.allowRuntimeFetching = false;
      await FitStorage.init(inMemoryForTests: true);
    });

    Future<void> settle(WidgetTester tester, [int n = 6]) async {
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
      await settle(tester);
      return ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
    }

    testWidgets('a sub-tab request opens Calculator, then Guide', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await FitStorage.resetForTests();
        await FitStorage.saveProfile(
          UserProfile.initial().copyWith(name: 'A', onboardingComplete: true),
        );
        await FitStorage.savePermissionsPrompted();
        await FitStorage.saveCycleAutoOnDone();
      });
      final c = await pump(tester, const AppShell());
      c.read(pageRequestProvider.notifier).request(AppTab.nutrition, 3);
      c.read(navTabProvider.notifier).select(AppTab.nutrition);
      await settle(tester);
      expect(find.text('Your daily target'), findsOneWidget);
      c.read(pageRequestProvider.notifier).request(AppTab.profile, 3);
      c.read(navTabProvider.notifier).select(AppTab.profile);
      await settle(tester);
      expect(find.text('Take the app tour'), findsOneWidget);
      expect(find.text('Calorie balance: deficit and surplus'), findsOneWidget);
      expect(c.read(pageRequestProvider), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    });

    testWidgets('Daily summary opens on Week or Month when asked', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await FitStorage.resetForTests();
        await FitStorage.saveProfile(
          UserProfile.initial().copyWith(name: 'A', onboardingComplete: true),
        );
      });
      await pump(
        tester,
        const DailySummaryScreen(initialView: SummaryView.month),
      );
      expect(find.text('This month'), findsOneWidget);
    });
  });
}
